// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Minimal libswscale header for webOS cross-compilation against
// /usr/lib/libswscale.so.7 (FFmpeg 6.x).

#ifndef SWSCALE_SWSCALE_H
#define SWSCALE_SWSCALE_H

#include <stdint.h>
#include "libavutil/avutil.h"

#define SWS_BILINEAR 2
#define SWS_BICUBIC  4
#define SWS_FAST_BILINEAR 1

typedef struct SwsContext SwsContext;

SwsContext *sws_getContext(int srcW, int srcH, enum AVPixelFormat srcFormat,
                           int dstW, int dstH, enum AVPixelFormat dstFormat,
                           int flags, void *srcFilter, void *dstFilter,
                           const double *param);

int sws_scale(SwsContext *c,
              const uint8_t * const srcSlice[], const int srcStride[],
              int srcSliceY, int srcSliceH,
              uint8_t * const dst[], const int dstStride[]);

void sws_freeContext(SwsContext *swsContext);

SwsContext *sws_getCachedContext(SwsContext *context,
                                 int srcW, int srcH, enum AVPixelFormat srcFormat,
                                 int dstW, int dstH, enum AVPixelFormat dstFormat,
                                 int flags, void *srcFilter, void *dstFilter,
                                 const double *param);

#endif /* SWSCALE_SWSCALE_H */
