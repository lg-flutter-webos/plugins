// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Minimal libswresample header for webOS cross-compilation against
// /usr/lib/libswresample.so.4 (FFmpeg 6.x).

#ifndef SWRESAMPLE_SWRESAMPLE_H
#define SWRESAMPLE_SWRESAMPLE_H

#include <stdint.h>
#include "libavutil/avutil.h"

typedef struct SwrContext SwrContext;

SwrContext *swr_alloc(void);
SwrContext *swr_alloc_set_opts(SwrContext *s,
                               int64_t out_ch_layout, enum AVSampleFormat out_sample_fmt,
                               int out_sample_rate,
                               int64_t in_ch_layout, enum AVSampleFormat in_sample_fmt,
                               int in_sample_rate,
                               int log_offset, void *log_ctx);

int  swr_init(SwrContext *s);
void swr_free(SwrContext **s);

int swr_convert(SwrContext *s,
                uint8_t **out, int out_count,
                const uint8_t **in, int in_count);

int64_t swr_get_delay(SwrContext *s, int64_t base);

#endif /* SWRESAMPLE_SWRESAMPLE_H */
