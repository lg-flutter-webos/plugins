// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Minimal libavcodec header for webOS cross-compilation against
// /usr/lib/libavcodec.so.60 (FFmpeg 6.x).
//
// IMPORTANT: AVCodecParameters is kept FULLY OPAQUE, just like
// AVFormatContext and AVStream.  All field access goes through the safe
// offset-based accessor functions declared at the bottom of this file
// and implemented in ffmpeg_accessors.cc.
//
// The sizeof() discrepancy between our stub struct and the real runtime
// struct was the root cause of all previous codec_type / sample_rate
// garbage reads.  With an opaque typedef there is no longer any struct
// definition for the compiler to get wrong.

#ifndef AVCODEC_AVCODEC_H
#define AVCODEC_AVCODEC_H

#include <stdint.h>
#include "libavutil/avutil.h"

// ── Codec descriptor (tiny, stable, safe to define) ──────────────────────────
typedef struct AVCodec {
    const char       *name;
    const char       *long_name;
    enum AVMediaType  type;
    int               id;
} AVCodec;

// ── AVCodecContext — kept opaque; only used via avcodec_* API calls ───────────
typedef struct AVCodecContext AVCodecContext;

// ── AVCodecParameters — FULLY OPAQUE ─────────────────────────────────────────
// Do NOT add fields here.  All access is through the accessor functions below.
typedef struct AVCodecParameters AVCodecParameters;

// ── AVCodecContext API ────────────────────────────────────────────────────────
AVCodecContext *avcodec_alloc_context3(const AVCodec *codec);
void            avcodec_free_context(AVCodecContext **avctx);
int             avcodec_parameters_to_context(AVCodecContext *codec,
                                              const AVCodecParameters *par);
const AVCodec  *avcodec_find_decoder(int id);
const AVCodec  *avcodec_find_encoder(int id);
int             avcodec_open2(AVCodecContext *avctx, const AVCodec *codec,
                              AVDictionary **options);
int             avcodec_send_packet(AVCodecContext *avctx, const AVPacket *avpkt);
int             avcodec_receive_frame(AVCodecContext *avctx, AVFrame *frame);
int             avcodec_send_frame(AVCodecContext *avctx, const AVFrame *frame);
int             avcodec_receive_packet(AVCodecContext *avctx, AVPacket *avpkt);
void            avcodec_flush_buffers(AVCodecContext *avctx);
const char     *avcodec_get_name(int id);
const void     *avcodec_get_class(void);

// ── Image utilities (needed for thumbnail extraction) ────────────────────────
int av_image_get_buffer_size(enum AVPixelFormat pix_fmt, int width, int height,
                             int align);
int av_image_copy_to_buffer(uint8_t *dst, int dst_size,
                            const uint8_t * const src_data[],
                            const int src_linesize[],
                            enum AVPixelFormat pix_fmt,
                            int width, int height, int align);
int av_image_fill_arrays(uint8_t *dst_data[], int dst_linesize[],
                         const uint8_t *src,
                         enum AVPixelFormat pix_fmt,
                         int width, int height, int align);

// ── AVCodecContext field accessors ────────────────────────────────────────────
// AVCodecContext is also opaque; we access its fields via these helpers which
// are implemented in ffmpeg_accessors.cc using verified ARM32 offsets.
#ifdef __cplusplus
extern "C" {
#endif

// AVCodecContext field readers (needed for getThumbnail / transcode)
enum AVMediaType avcc_codec_type(const AVCodecContext *cc);
int              avcc_codec_id(const AVCodecContext *cc);
int              avcc_width(const AVCodecContext *cc);
int              avcc_height(const AVCodecContext *cc);
enum AVPixelFormat avcc_pix_fmt(const AVCodecContext *cc);

// AVCodecParameters field readers — safe offset-based, ARM32 FFmpeg 6.x.
//
// Verified offsets (codec_par.h FFmpeg n6.1, ARM32, FF_API_OLD_CHANNEL_LAYOUT):
//   +0   codec_type          (enum AVMediaType = int)
//   +4   codec_id            (enum AVCodecID   = int)
//   +8   codec_tag           (uint32_t)
//   +12  *extradata          (ptr — SKIP in old struct, now present)
//   +16  extradata_size      (int)
//   +20  format              (int — pixel/sample fmt)
//   +24  bit_rate            (int64_t, aligned to 8)
//   +32  bits_per_coded_sample (int)
//   +36  bits_per_raw_sample (int)
//   +40  profile             (int)
//   +44  level               (int)
//   +48  width               (int)
//   +52  height              (int)
//   +56  sample_aspect_ratio (AVRational = 8 bytes)
//   +64  field_order         (int)
//   +68  color_range … +84 chroma_location … +88 video_delay
//   +96  channel_layout (deprecated uint64_t, aligned to 8)
//   +104 channels (deprecated int)
//   +108 sample_rate         (int)
//   +112 block_align         (int)
//   +116 frame_size          (int)
enum AVMediaType    codecpar_codec_type(const AVCodecParameters *par);
int                 codecpar_codec_id(const AVCodecParameters *par);
int                 codecpar_width(const AVCodecParameters *par);
int                 codecpar_height(const AVCodecParameters *par);
int                 codecpar_format(const AVCodecParameters *par);
int64_t             codecpar_bit_rate(const AVCodecParameters *par);
int                 codecpar_profile(const AVCodecParameters *par);
int                 codecpar_sample_rate(const AVCodecParameters *par);
int                 codecpar_channels(const AVCodecParameters *par);
int                 codecpar_frame_size(const AVCodecParameters *par);

#ifdef __cplusplus
}
#endif

#endif /* AVCODEC_AVCODEC_H */
