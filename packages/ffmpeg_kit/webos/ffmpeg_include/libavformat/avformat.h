// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Minimal libavformat header for webOS cross-compilation.
// AVFormatContext and AVStream are kept FULLY OPAQUE.
// All field access goes through safe accessor functions defined in
// ffmpeg_accessors.cc (compiled into the plugin .so), which contain
// the only code that touches struct internals — via the real runtime
// library's own exported symbols.

#ifndef AVFORMAT_AVFORMAT_H
#define AVFORMAT_AVFORMAT_H

#include <stdint.h>
#include "libavutil/avutil.h"
#include "libavcodec/avcodec.h"

// ── Opaque types ──────────────────────────────────────────────────────────────
typedef struct AVFormatContext  AVFormatContext;
typedef struct AVInputFormat    AVInputFormat;
typedef struct AVOutputFormat   AVOutputFormat;
typedef struct AVIOContext      AVIOContext;
typedef struct AVStream         AVStream;
typedef struct AVChapter        AVChapter;
typedef struct AVProgram        AVProgram;

// ── Core open/close ───────────────────────────────────────────────────────────
int  avformat_open_input(AVFormatContext **ps, const char *url,
                         const AVInputFormat *fmt, AVDictionary **options);
void avformat_close_input(AVFormatContext **s);
int  avformat_find_stream_info(AVFormatContext *ic, AVDictionary **options);

// ── Stream search ─────────────────────────────────────────────────────────────
int av_find_best_stream(AVFormatContext *ic, enum AVMediaType type,
                        int wanted_stream_nb, int related_stream,
                        const AVCodec **decoder_ret, int flags);

// ── Packet I/O ────────────────────────────────────────────────────────────────
int  av_read_frame(AVFormatContext *s, AVPacket *pkt);
int  av_seek_frame(AVFormatContext *s, int stream_index, int64_t timestamp,
                   int flags);

#define AVSEEK_FLAG_BACKWARD 1
#define AVSEEK_FLAG_ANY      4

// ── Output muxing ─────────────────────────────────────────────────────────────
int  avformat_alloc_output_context2(AVFormatContext **ctx,
                                    const AVOutputFormat *oformat,
                                    const char *format_name,
                                    const char *filename);
void avformat_free_context(AVFormatContext *s);
int  avformat_write_header(AVFormatContext *s, AVDictionary **options);
int  av_interleaved_write_frame(AVFormatContext *s, AVPacket *pkt);
int  av_write_trailer(AVFormatContext *s);
int  avio_open(AVIOContext **s, const char *url, int flags);
int  avio_close(AVIOContext *s);
#define AVIO_FLAG_WRITE 2

AVStream *avformat_new_stream(AVFormatContext *s, const AVCodec *c);
int       avcodec_parameters_copy(AVCodecParameters *dst,
                                  const AVCodecParameters *src);

// ── Safe accessor functions — defined in ffmpeg_accessors.cc ─────────────────
// These use dlsym/function-pointer indirection to read AVFormatContext and
// AVStream fields, avoiding any compile-time struct layout dependency.
// Implemented in ffmpeg_accessors.cc.

#ifdef __cplusplus
extern "C" {
#endif

// AVFormatContext accessors
unsigned int    fmtctx_nb_streams(const AVFormatContext *s);
AVStream       *fmtctx_stream(const AVFormatContext *s, unsigned int idx);
unsigned int    fmtctx_nb_chapters(const AVFormatContext *s);
AVChapter      *fmtctx_chapter(const AVFormatContext *s, unsigned int idx);
const char     *fmtctx_url(const AVFormatContext *s);
int64_t         fmtctx_duration(const AVFormatContext *s);
int64_t         fmtctx_bit_rate(const AVFormatContext *s);
int64_t         fmtctx_start_time(const AVFormatContext *s);
AVDictionary   *fmtctx_metadata(const AVFormatContext *s);
const char     *fmtctx_iformat_name(const AVFormatContext *s);
void            fmtctx_set_pb(AVFormatContext *s, AVIOContext *pb);
AVIOContext    *fmtctx_get_pb(const AVFormatContext *s);

// AVStream accessors
int                avstream_index(const AVStream *st);
AVCodecParameters *avstream_codecpar(const AVStream *st);
int64_t            avstream_start_time(const AVStream *st);
int64_t            avstream_duration(const AVStream *st);
int64_t            avstream_nb_frames(const AVStream *st);
AVDictionary      *avstream_metadata(const AVStream *st);
// Returns {num, den} packed as (int64_t)num << 32 | (uint32_t)den
int64_t            avstream_avg_frame_rate_packed(const AVStream *st);
int64_t            avstream_r_frame_rate_packed(const AVStream *st);
int64_t            avstream_display_aspect_ratio_packed(const AVStream *st);
int64_t            avstream_time_base_packed(const AVStream *st);
void               avstream_set_time_base(AVStream *st, int64_t packed_tb);

// AVChapter accessors
int64_t       avchapter_id(const AVChapter *ch);
int64_t       avchapter_start(const AVChapter *ch);
int64_t       avchapter_end(const AVChapter *ch);
AVDictionary *avchapter_metadata(const AVChapter *ch);
int64_t       avchapter_time_base_packed(const AVChapter *ch);

#ifdef __cplusplus
}
#endif

#endif /* AVFORMAT_AVFORMAT_H */

// ── Stable class getter (use instead of reading AVClass* from struct) ─────────
// avformat_get_class() returns the AVClass used by AVFormatContext.
// Use this as the first argument to av_opt_ptr() — never read it from the struct.
const void *avformat_get_class(void);
