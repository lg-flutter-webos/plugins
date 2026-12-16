// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Minimal libavutil header subset for webOS cross-compilation.
// Full headers are NOT in the NDK sysroot; these declarations are sufficient
// to compile against /usr/lib/libavutil.so.58 (FFmpeg 6.x) on the TV.

#ifndef AVUTIL_AVUTIL_H
#define AVUTIL_AVUTIL_H

#include <stdint.h>
#include <stddef.h>

#define AV_VERSION_INT(a, b, c) ((a) << 16 | (b) << 8 | (c))
#define LIBAVUTIL_VERSION_MAJOR 58
#define LIBAVUTIL_VERSION_MINOR 29
#define LIBAVUTIL_VERSION_MICRO 100

typedef struct AVDictionary AVDictionary;

typedef struct AVDictionaryEntry {
    char *key;
    char *value;
} AVDictionaryEntry;

#define AV_DICT_IGNORE_SUFFIX  2
#define AV_DICT_MATCH_CASE     1

AVDictionaryEntry *av_dict_get(const AVDictionary *m, const char *key,
                               const AVDictionaryEntry *prev, int flags);
int                av_dict_set(AVDictionary **pm, const char *key,
                               const char *value, int flags);
void               av_dict_free(AVDictionary **m);
int                av_dict_count(const AVDictionary *m);

void  *av_malloc(size_t size);
void  *av_mallocz(size_t size);
void   av_free(void *ptr);
void   av_freep(void *ptr);
char  *av_strdup(const char *s);

int    av_log_get_level(void);
void   av_log_set_level(int level);

#define AV_LOG_QUIET   -8
#define AV_LOG_PANIC    0
#define AV_LOG_FATAL    8
#define AV_LOG_ERROR   16
#define AV_LOG_WARNING 24
#define AV_LOG_INFO    32
#define AV_LOG_VERBOSE 40
#define AV_LOG_DEBUG   48

typedef enum AVMediaType {
    AVMEDIA_TYPE_UNKNOWN    = -1,
    AVMEDIA_TYPE_VIDEO      =  0,
    AVMEDIA_TYPE_AUDIO      =  1,
    AVMEDIA_TYPE_DATA       =  2,
    AVMEDIA_TYPE_SUBTITLE   =  3,
    AVMEDIA_TYPE_ATTACHMENT =  4,
    AVMEDIA_TYPE_NB
} AVMediaType;

typedef enum AVSampleFormat {
    AV_SAMPLE_FMT_NONE = -1,
    AV_SAMPLE_FMT_U8,
    AV_SAMPLE_FMT_S16,
    AV_SAMPLE_FMT_S32,
    AV_SAMPLE_FMT_FLT,
    AV_SAMPLE_FMT_DBL,
    AV_SAMPLE_FMT_U8P,
    AV_SAMPLE_FMT_S16P,
    AV_SAMPLE_FMT_S32P,
    AV_SAMPLE_FMT_FLTP,
    AV_SAMPLE_FMT_DBLP,
    AV_SAMPLE_FMT_S64,
    AV_SAMPLE_FMT_S64P,
    AV_SAMPLE_FMT_NB
} AVSampleFormat;

typedef enum AVPixelFormat {
    AV_PIX_FMT_NONE = -1,
    AV_PIX_FMT_YUV420P,
    AV_PIX_FMT_YUYV422,
    AV_PIX_FMT_RGB24,
    AV_PIX_FMT_BGR24,
    AV_PIX_FMT_YUV422P,
    AV_PIX_FMT_YUV444P,
    AV_PIX_FMT_YUV410P,
    AV_PIX_FMT_YUV411P,
    AV_PIX_FMT_GRAY8,
    AV_PIX_FMT_RGBA  = 26,
    AV_PIX_FMT_BGRA  = 28,
    AV_PIX_FMT_NB
} AVPixelFormat;

typedef struct AVRational { int num; int den; } AVRational;

static inline double av_q2d(AVRational a) {
    return a.num / (double)a.den;
}

int64_t av_rescale_q(int64_t a, AVRational bq, AVRational cq);
int64_t av_rescale(int64_t a, int64_t b, int64_t c);

#define AV_NOPTS_VALUE ((int64_t)UINT64_C(0x8000000000000000))
#define AV_TIME_BASE   1000000

typedef struct AVFrame {
    uint8_t *data[8];
    int      linesize[8];
    // extended_data is present in FFmpeg 5+ AVFrame (libavutil/frame.h).
    // It sits at offset +64 on ARM32 between linesize[8] and width.
    // Proven missing by TV logs 2026-10-24:
    //   frame->width=-270298688 (was reading extended_data ptr)
    //   frame->height=640       (was reading real width=640)
    //   frame->format=334       (was reading real height=334)
    //   → sws_getContext(−270298688,640,334) → libswscale abort() → SIGABRT
    uint8_t **extended_data; // +64 (ptr, 4 bytes)
    int       width;         // +68
    int       height;        // +72
    int       nb_samples;    // +76
    int       format;        // +80
    // Fields below are not directly accessed by the plugin; kept for
    // sizeof(AVFrame) correctness in case future code uses them.
    int64_t   pts;                    // +88 (aligned to 8 from +84)
    int64_t   best_effort_timestamp;  // +96
    int       sample_rate;            // +104
    int       channels;               // +108
    int       channel_layout;         // +112 (legacy int, pre-5.1)
    AVDictionary *metadata;           // +116
    int       key_frame;              // +120
    int       pict_type;              // +124
} AVFrame;

AVFrame *av_frame_alloc(void);
void     av_frame_free(AVFrame **frame);
void     av_frame_unref(AVFrame *frame);

// Forward declaration needed for AVPacket.buf and AVPacket.opaque_ref.
typedef struct AVBufferRef AVBufferRef;

// AVPacketSideData — present in FFmpeg 6.x; the plugin does not use it
// directly but the struct must be declared so AVPacket.side_data compiles.
typedef struct AVPacketSideData {
    uint8_t *data;
    size_t   size;
    int      type;  /* enum AVPacketSideDataType — opaque to the plugin */
} AVPacketSideData;

// AVPacket layout for FFmpeg 6.1 / libavcodec.so.60 (ARM32).
// CRITICAL: buf is the FIRST field (offset +0).  It was absent in the
// FFmpeg 4.x struct.  Omitting it shifts every subsequent field by −8 bytes
// relative to the runtime layout, causing av_read_frame() to write packet
// data at a different offset than the C++ code reads — resulting in a
// garbage pkt->data pointer that, when dereferenced inside libavformat,
// jumps to PC=0x0 (SIGSEGV).
//
// Real offsets on ARM32 FFmpeg 6.1 (libavcodec/packet.h, tag n6.1):
//   +0   AVBufferRef *buf            (ptr, 4 bytes)
//   +4   [4 bytes padding to align int64_t]
//   +8   int64_t pts
//   +16  int64_t dts
//   +24  uint8_t *data               (ptr, 4 bytes)
//   +28  int size
//   +32  int stream_index
//   +36  int flags
//   +40  AVPacketSideData *side_data (ptr, 4 bytes)
//   +44  int side_data_elems
//   +48  int64_t duration            (aligned to 8: pad from +44+4=+48)
//   +56  int64_t pos
//   +60  void *opaque
//   +64  AVBufferRef *opaque_ref
//   +68  AVRational time_base        ({int num, int den} = 8 bytes)
typedef struct AVPacket {
    AVBufferRef     *buf;
    int64_t          pts;
    int64_t          dts;
    uint8_t         *data;
    int              size;
    int              stream_index;
    int              flags;
    AVPacketSideData *side_data;
    int              side_data_elems;
    int64_t          duration;
    int64_t          pos;
    void            *opaque;
    AVBufferRef     *opaque_ref;
    AVRational       time_base;
} AVPacket;

AVPacket *av_packet_alloc(void);
void      av_packet_free(AVPacket **pkt);
void      av_packet_unref(AVPacket *pkt);

const char *av_get_media_type_string(AVMediaType media_type);
const char *av_get_sample_fmt_name(AVSampleFormat sample_fmt);

#endif /* AVUTIL_AVUTIL_H */

// ── AVOption reflection API ───────────────────────────────────────────────────
// av_opt_ptr returns a pointer to the field named 'name' in the AVClass-attached
// struct 'obj'. The AVClass is read from obj_class (first field of obj).
// This is the ABI-safe way to access struct fields across FFmpeg versions.
void *av_opt_ptr(const void *obj_class, void *obj, const char *name);

// Used internally by av_opt_ptr to walk the option list.
typedef struct AVOption AVOption;
typedef struct AVClass  AVClass;
