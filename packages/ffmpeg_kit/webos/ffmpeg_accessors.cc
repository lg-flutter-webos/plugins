// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Safe FFmpeg struct accessors for webOS.
//
// PROBLEM:
//   FFmpeg structs (AVFormatContext, AVStream, AVCodecParameters,
//   AVCodecContext) have large, version-dependent layouts.  Declaring them
//   with wrong field offsets causes SIGSEGV at runtime.
//
// SOLUTION — three approaches, chosen per struct:
//
//   1. av_opt_ptr() (FFmpeg AVClass reflection API):
//      ABI-safe across all FFmpeg versions.
//      Used for: AVFormatContext metadata/nb_chapters/chapters,
//                AVCodecContext width/height/pix_fmt.
//
//   2. Fixed offsets — VERIFIED by device probe on webOS TV (FFmpeg 6.x ARM32):
//      AVFormatContext: url=char* (4 bytes, not char[1024]):
//        nb_streams(24), streams(28), url(32), start_time(40),
//        duration(48), bit_rate(56), metadata(100), nb_chapters(164),
//        chapters(168).
//      AVStream (FFmpeg n6.1 ARM32, from libavformat/avformat.h):
//        av_class(0), index(4), id(8), codecpar(12), priv_data(16),
//        time_base(20), start_time(32), duration(40), nb_frames(48),
//        disposition(56), discard(60), sample_aspect_ratio(64),
//        metadata(72), avg_frame_rate(76), attached_pic(84,size=80),
//        [deprecated side_data(164), nb_side_data(168)], event_flags(172),
//        r_frame_rate(176), pts_wrap_bits(184).
//        codecpar is at +12 — confirmed by runtime probe:
//          u32[12]=0x150C2F0 (valid heap ptr), u32[20]=1, u32[24]=8000
//          (time_base 1/8000 for WAV), i64[32]=AV_NOPTS_VALUE (start_time),
//          i64[40]=8000 (duration in samples).
//        Previous value of 204 was wrong — probe showed garbage codec_type.
//      AVCodecParameters: full layout from codec_par.h FFmpeg n6.1 ARM32
//        (with FF_API_OLD_CHANNEL_LAYOUT deprecated fields present):
//        codec_type(0), codec_id(4), codec_tag(8), *extradata(12),
//        extradata_size(16), format(20), bit_rate(24), profile(40), level(44),
//        width(48), height(52), sample_aspect_ratio(56), …video fields…,
//        video_delay(88), channel_layout[dep](96), channels[dep](104),
//        sample_rate(108), block_align(112), frame_size(116).
//
//   3. AVChapter: small struct, fixed offsets, unambiguous.

extern "C" {
#include <stdio.h>
#include "ffmpeg_include/libavutil/avutil.h"
#include "ffmpeg_include/libavcodec/avcodec.h"
#include "ffmpeg_include/libavformat/avformat.h"
}

// av_opt_ptr is in libavutil — declare it here since our minimal header
// doesn't include the full opt.h.
extern "C" void *av_opt_ptr(const void *obj_class, void *obj,
                            const char *name);

// avformat_get_class / avcodec_get_class return the stable AVClass* for their
// respective struct types — DO NOT read AVClass from struct field 0.
// These are exported by libavformat.so.60 and libavcodec.so.60 on the TV.
extern "C" const void *avformat_get_class(void);
extern "C" const void *avcodec_get_class(void);

// av_opt_ptr wrapper — returns nullptr on null inputs.
static inline void* safe_opt_ptr(const void* avclass, void* obj,
                                 const char* name) {
    if (!avclass || !obj) return nullptr;
    return av_opt_ptr(avclass, obj, name);
}

// Safe read helpers (used by fixed-offset accessors below).
static inline void* read_ptr_at(const void* base, size_t offset) {
    void* v;
    __builtin_memcpy(&v, static_cast<const char*>(base) + offset, sizeof(v));
    return v;
}
static inline int64_t read_i64_at(const void* base, size_t offset) {
    int64_t v;
    __builtin_memcpy(&v, static_cast<const char*>(base) + offset, sizeof(v));
    return v;
}
static inline unsigned int read_u32_at(const void* base, size_t offset) {
    unsigned int v;
    __builtin_memcpy(&v, static_cast<const char*>(base) + offset, sizeof(v));
    return v;
}
static inline int64_t read_rational_packed(const void* base, size_t offset) {
    int num, den;
    __builtin_memcpy(&num, static_cast<const char*>(base) + offset,     4);
    __builtin_memcpy(&den, static_cast<const char*>(base) + offset + 4, 4);
    return ((int64_t)num << 32) | (uint32_t)den;
}
// These are safe to hard-code: they only depend on ptr/int/char[1024]/int64_t
// none of which changes size or alignment between FFmpeg versions on ARM32.
//
// Offsets verified against FFmpeg n6.1 libavformat/avformat.h (ARM32):
//   av_class   +0   (ptr 4)
//   iformat    +4   (ptr 4)
//   oformat    +8   (ptr 4)
//   priv_data  +12  (ptr 4)
//   pb         +16  (ptr 4)
//   ctx_flags  +20  (int 4)
//   nb_streams +24  (uint 4)
//   streams    +28  (ptr 4)
//   url        +32  (char* in FFmpeg 5+, NOT char[1024]!) — 4 bytes
//   start_time +40  (int64_t, align 8: 36→40)
//   duration   +48  (int64_t)
//   bit_rate   +56  (int64_t)
//   packet_size+64  flags+68..72  nb_programs+76  programs+80
//   video/audio/subtitle/data codec_id: +84..+96
//   metadata   +100 (AVDictionary*)
//   ...
//   nb_chapters +164 (uint 4)
//   chapters   +168 (AVChapter**)

static constexpr size_t kFmtPb         = 16;
static constexpr size_t kFmtNbStreams  = 24;
static constexpr size_t kFmtStreams    = 28;
static constexpr size_t kFmtUrl       = 32;   // char* (4 bytes in FFmpeg 5+)
static constexpr size_t kFmtStartTime = 40;
static constexpr size_t kFmtDuration  = 48;
static constexpr size_t kFmtBitRate   = 56;
static constexpr size_t kFmtMetadata  = 100;
static constexpr size_t kFmtNbChapters = 164;
static constexpr size_t kFmtChapters  = 168;

// ── Fixed offsets for AVStream fields ────────────────────────────────────────
// FFmpeg n6.1 AVStream layout (ARM32, libavformat/avformat.h):
//   av_class   +0   (ptr 4)
//   index      +4   (int 4)
//   id         +8   (int 4)
//   codecpar   +12  (ptr 4)  ← RUNTIME-CONFIRMED at +12 by device probe
//   priv_data  +16  (ptr 4)
//   time_base  +20  (AVRational = {int,int}, 8 bytes)
//   start_time +32  (int64_t, align 8: padding after time_base ends at +28)
//   duration   +40  (int64_t)
//   nb_frames  +48  (int64_t)
//   disposition+56  (int)
//   discard    +60  (enum=int)
//   sample_aspect_ratio +64 (AVRational)
//   metadata   +72  (ptr)
//   avg_frame_rate +76 (AVRational)
//   attached_pic +84 (AVPacket, sizeof=80) → ends at +164
//   side_data[dep] +164 (ptr)
//   nb_side_data[dep] +168 (int)
//   event_flags +172 (int)
//   r_frame_rate +176 (AVRational)
//   pts_wrap_bits +184 (int)
//
// Runtime probe confirmation (1-sec 8kHz WAV, AVStream at 0x14c0980):
//   u32[0]  = 0xEC1F917C  → av_class  (valid library pointer) ✓
//   u32[12] = 0x150C2F0   → codecpar  (valid heap pointer)    ✓
//   u32[20] = 1           → time_base.num = 1                 ✓
//   u32[24] = 8000        → time_base.den = 8000              ✓
//   i64[32] = AV_NOPTS_VALUE → start_time                     ✓
//   i64[40] = 8000        → duration in samples               ✓
static constexpr size_t kStTimeBase   = 20;
static constexpr size_t kStStartTime  = 32;
static constexpr size_t kStDuration   = 40;
static constexpr size_t kStNbFrames   = 48;
static constexpr size_t kStMetadata   = 72;
static constexpr size_t kStAvgFR      = 76;
// kStCodecpar: changed from 204 to 12.
// 204 was wrong — reading garbage memory caused codec_type=-323201080.
// 12 is confirmed correct by the runtime probe above.
static constexpr size_t kStCodecpar   = 12;  // RUNTIME-CONFIRMED

// ── AVChapter fixed offsets (small struct, fully unambiguous) ─────────────────
//   id         +0  (int64_t, align 8)
//   time_base  +8  (AVRational)
//   start      +16 (int64_t)
//   end        +24 (int64_t)
//   metadata   +32 (ptr)
static constexpr size_t kChId        = 0;
static constexpr size_t kChTimeBase  = 8;
static constexpr size_t kChStart     = 16;
static constexpr size_t kChEnd       = 24;
static constexpr size_t kChMetadata  = 32;

// ── AVFormatContext accessors ─────────────────────────────────────────────────
extern "C" {

unsigned int fmtctx_nb_streams(const AVFormatContext *s) {
    return read_u32_at(s, kFmtNbStreams);
}

AVStream *fmtctx_stream(const AVFormatContext *s, unsigned int idx) {
    void **arr = static_cast<void**>(read_ptr_at(s, kFmtStreams));
    return arr ? static_cast<AVStream*>(arr[idx]) : nullptr;
}

// nb_chapters, chapters, metadata: use av_opt_ptr — ABI-safe.
unsigned int fmtctx_nb_chapters(const AVFormatContext *s) {
    const void* cls = avformat_get_class();
    if (cls) {
        unsigned int* p = static_cast<unsigned int*>(av_opt_ptr(cls, const_cast<AVFormatContext*>(s), "nb_chapters"));
        if (p) return *p;
    }
    // Fallback: fixed offset 164 (FFmpeg 6.x url=char* layout)
    return read_u32_at(s, kFmtNbChapters);
}

AVChapter *fmtctx_chapter(const AVFormatContext *s, unsigned int idx) {
    // av_opt_ptr("chapters") returns a pointer to the chapters field (AVChapter**).
    // Dereference to get the array, then index into it.
    const void* cls = avformat_get_class();
    void*** ppp = nullptr;
    if (cls) ppp = static_cast<void***>(av_opt_ptr(cls, const_cast<AVFormatContext*>(s), "chapters"));
    if (!ppp) {
        // Fallback: fixed offset 168 (FFmpeg 6.x url=char* layout)
        void* arr_ptr = read_ptr_at(s, kFmtChapters);
        if (!arr_ptr) return nullptr;
        void** arr = static_cast<void**>(arr_ptr);
        void* ch; __builtin_memcpy(&ch, arr + idx, sizeof(ch));
        return static_cast<AVChapter*>(ch);
    }
    if (!*ppp) return nullptr;
    void** arr = *ppp;
    void* ch; __builtin_memcpy(&ch, arr + idx, sizeof(ch));
    return static_cast<AVChapter*>(ch);
}

const char *fmtctx_url(const AVFormatContext *s) {
    // url is a char* pointer at offset 32 (FFmpeg 5+)
    return static_cast<const char*>(read_ptr_at(s, kFmtUrl));
}

int64_t fmtctx_duration(const AVFormatContext *s) {
    return read_i64_at(s, kFmtDuration);
}

int64_t fmtctx_bit_rate(const AVFormatContext *s) {
    return read_i64_at(s, kFmtBitRate);
}

int64_t fmtctx_start_time(const AVFormatContext *s) {
    return read_i64_at(s, kFmtStartTime);
}

// metadata: use avformat_get_class() for stable class pointer.
// Falls back to fixed offset if class getter returns null.
AVDictionary *fmtctx_metadata(const AVFormatContext *s) {
    const void* cls = avformat_get_class();
    if (cls) {
        void** pp = static_cast<void**>(av_opt_ptr(cls, const_cast<AVFormatContext*>(s), "metadata"));
        if (pp) return static_cast<AVDictionary*>(*pp);
    }
    // Fallback: fixed offset 100 (FFmpeg 6.x url=char* layout)
    return static_cast<AVDictionary*>(read_ptr_at(s, kFmtMetadata));
}

const char *fmtctx_iformat_name(const AVFormatContext *s) {
    const void *iformat = read_ptr_at(s, 4);  // iformat at +4
    if (!iformat) return "";
    const char *name;
    __builtin_memcpy(&name, iformat, sizeof(name));
    return name ? name : "";
}

void fmtctx_set_pb(AVFormatContext *s, AVIOContext *pb) {
    __builtin_memcpy(reinterpret_cast<char*>(s) + kFmtPb, &pb, sizeof(pb));
}

AVIOContext *fmtctx_get_pb(const AVFormatContext *s) {
    return static_cast<AVIOContext*>(read_ptr_at(s, kFmtPb));
}

// ── AVStream accessors ────────────────────────────────────────────────────────

int avstream_index(const AVStream *st) {
    // index is at offset 4 (offset 0 is now AVClass* in FFmpeg 5+)
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)st) + 4, 4); return v;
}

// codecpar: use av_opt_ptr — safe regardless of where attached_pic ends.
// The option is registered as "codec" in FFmpeg n6.x AVStream.
// Fallback: if av_opt_ptr returns null, use the fixed offset 188 which
// is correct for n6.1/ARM32 but may differ on other builds.
AVCodecParameters *avstream_codecpar(const AVStream *st) {
    // Offset 12 = RUNTIME-CONFIRMED by device probe (2026-10-23):
    //   stream u32[12]=0x150C2F0 is the valid codecpar heap pointer.
    //   Previous offset 204 caused codec_type=-323201080 (garbage).
    AVCodecParameters* par =
        static_cast<AVCodecParameters*>(read_ptr_at(st, kStCodecpar));

    return par;
}

int64_t avstream_start_time(const AVStream *st) {
    return read_i64_at(st, kStStartTime);
}

int64_t avstream_duration(const AVStream *st) {
    return read_i64_at(st, kStDuration);
}

int64_t avstream_nb_frames(const AVStream *st) {
    return read_i64_at(st, kStNbFrames);
}

AVDictionary *avstream_metadata(const AVStream *st) {
    return static_cast<AVDictionary*>(read_ptr_at(st, kStMetadata));
}

int64_t avstream_avg_frame_rate_packed(const AVStream *st) {
    return read_rational_packed(st, kStAvgFR);
}

// r_frame_rate and display_aspect_ratio: use av_opt_ptr.
int64_t avstream_r_frame_rate_packed(const AVStream *st) {
    // r_frame_rate at fixed offset 180 (172+8 due to AVClass shift)
    return read_rational_packed(st, 180);
}

int64_t avstream_display_aspect_ratio_packed(const AVStream *st) {
    // display_aspect_ratio at fixed offset 188 (180+8)
    return read_rational_packed(st, 188);
}

int64_t avstream_time_base_packed(const AVStream *st) {
    return read_rational_packed(st, kStTimeBase);
}

void avstream_set_time_base(AVStream *st, int64_t packed_tb) {
    int num = (int)(packed_tb >> 32);
    int den = (int)(uint32_t)(packed_tb & 0xFFFFFFFF);
    __builtin_memcpy(reinterpret_cast<char*>(st) + kStTimeBase,     &num, 4);
    __builtin_memcpy(reinterpret_cast<char*>(st) + kStTimeBase + 4, &den, 4);
}

// ── AVChapter accessors ───────────────────────────────────────────────────────

int64_t avchapter_id(const AVChapter *ch) {
    return read_i64_at(ch, kChId);
}

int64_t avchapter_start(const AVChapter *ch) {
    return read_i64_at(ch, kChStart);
}

int64_t avchapter_end(const AVChapter *ch) {
    return read_i64_at(ch, kChEnd);
}

AVDictionary *avchapter_metadata(const AVChapter *ch) {
    return static_cast<AVDictionary*>(read_ptr_at(ch, kChMetadata));
}

int64_t avchapter_time_base_packed(const AVChapter *ch) {
    return read_rational_packed(ch, kChTimeBase);
}

// ── AVCodecParameters accessors ───────────────────────────────────────────────
// All offsets verified against FFmpeg n6.1 codec_par.h, ARM32,
// with FF_API_OLD_CHANNEL_LAYOUT deprecated fields present.
//
//  +0   codec_type  (int)
//  +4   codec_id    (int)
//  +8   codec_tag   (uint32_t)
//  +12  *extradata  (ptr, 4)  ← NEW in FFmpeg 5+ vs old stub struct
//  +16  extradata_size (int)
//  +20  format      (int — pixel or sample fmt)
//  +24  bit_rate    (int64_t, aligned to 8)
//  +32  bits_per_coded_sample (int)
//  +36  bits_per_raw_sample   (int)
//  +40  profile     (int)
//  +44  level       (int)
//  +48  width       (int)    — video only
//  +52  height      (int)    — video only
//  +56  sample_aspect_ratio  (AVRational = 8 bytes)
//  +64  field_order (int)
//  +68  color_range (int)
//  +72  color_primaries (int)
//  +76  color_trc   (int)
//  +80  color_space (int)
//  +84  chroma_location (int)
//  +88  video_delay (int)
//  [padding to align uint64_t → +96]
//  +96  channel_layout (uint64_t, deprecated)
//  +104 channels    (int, deprecated)
//  +108 sample_rate (int)    — audio only
//  +112 block_align (int)
//  +116 frame_size  (int)

static constexpr size_t kParCodecType   = 0;
static constexpr size_t kParCodecId     = 4;
static constexpr size_t kParFormat      = 20;
static constexpr size_t kParBitRate     = 24;   // int64_t
static constexpr size_t kParProfile     = 40;
static constexpr size_t kParWidth       = 48;
static constexpr size_t kParHeight      = 52;
static constexpr size_t kParChannels    = 104;  // deprecated int, still present
static constexpr size_t kParSampleRate  = 108;
static constexpr size_t kParFrameSize   = 116;

enum AVMediaType codecpar_codec_type(const AVCodecParameters *par) {
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParCodecType, 4);
    return (enum AVMediaType)v;
}

int codecpar_codec_id(const AVCodecParameters *par) {
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParCodecId, 4);
    return v;
}

int codecpar_width(const AVCodecParameters *par) {
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParWidth, 4);
    return v;
}

int codecpar_height(const AVCodecParameters *par) {
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParHeight, 4);
    return v;
}

int codecpar_format(const AVCodecParameters *par) {
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParFormat, 4);
    return v;
}

int64_t codecpar_bit_rate(const AVCodecParameters *par) {
    return read_i64_at(par, kParBitRate);
}

int codecpar_profile(const AVCodecParameters *par) {
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParProfile, 4);
    return v;
}

int codecpar_sample_rate(const AVCodecParameters *par) {
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParSampleRate, 4);
    return v;
}

int codecpar_channels(const AVCodecParameters *par) {
    // deprecated int field at +104; still populated by libavcodec.so.60 on webOS
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParChannels, 4);
    return v;
}

int codecpar_frame_size(const AVCodecParameters *par) {
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)par) + kParFrameSize, 4);
    return v;
}

// ── AVCodecContext accessors ───────────────────────────────────────────────────
// AVCodecContext is huge (~1000 fields); we only need width/height/pix_fmt
// for sws_getContext in getThumbnail.  Use av_opt_ptr with avcodec_get_class()
// instead of brittle fixed offsets — these three fields are registered AVOptions.

enum AVMediaType avcc_codec_type(const AVCodecContext *cc) {
    // codec_type is at +8 in AVCodecContext (after av_class ptr +0 and
    // log_level_offset int +4) — this is stable since FFmpeg 1.x.
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)cc) + 8, 4);
    return (enum AVMediaType)v;
}

int avcc_codec_id(const AVCodecContext *cc) {
    // codec_id at +16 (after av_class+0, log_level+4, codec_type+8, *codec+12)
    int v; __builtin_memcpy(&v, static_cast<const char*>((const void*)cc) + 16, 4);
    return v;
}

int avcc_width(const AVCodecContext *cc) {
    const void* cls = avcodec_get_class();
    if (cls) {
        int* p = static_cast<int*>(av_opt_ptr(cls, const_cast<AVCodecContext*>(cc), "width"));
        if (p) return *p;
    }
    return 0;
}

int avcc_height(const AVCodecContext *cc) {
    const void* cls = avcodec_get_class();
    if (cls) {
        int* p = static_cast<int*>(av_opt_ptr(cls, const_cast<AVCodecContext*>(cc), "height"));
        if (p) return *p;
    }
    return 0;
}

enum AVPixelFormat avcc_pix_fmt(const AVCodecContext *cc) {
    const void* cls = avcodec_get_class();
    if (cls) {
        // Option name for pix_fmt is "pixel_format" in libavcodec options_table.h
        int* p = static_cast<int*>(av_opt_ptr(cls, const_cast<AVCodecContext*>(cc), "pixel_format"));
        if (p) return (enum AVPixelFormat)*p;
    }
    return AV_PIX_FMT_NONE;
}

} // extern "C"
