// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Minimal Leptonica header for webOS cross-compilation.
// Links against /usr/lib/liblept.so.5.0.4 on the TV.
// Only the declarations needed by tesseract_ocr_webos are included.

#ifndef LEPTONICA_ALLHEADERS_H_
#define LEPTONICA_ALLHEADERS_H_

#include <stdint.h>
#include <stddef.h>

// ── Core Pix type ─────────────────────────────────────────────────────────────
typedef unsigned int  l_uint32;
typedef int           l_int32;
typedef float         l_float32;
typedef double        l_float64;
typedef unsigned char l_uint8;

typedef struct Pix {
    l_uint32  w;
    l_uint32  h;
    l_uint32  d;
    l_uint32  wpl;
    l_uint32  refcount;
    l_int32   xres;
    l_int32   yres;
    l_int32   informat;
    l_int32   special;
    char     *text;
    void     *colormap;
    l_uint32 *data;
} PIX;

// ── Geometry ──────────────────────────────────────────────────────────────────
typedef struct Box {
    l_int32 x;
    l_int32 y;
    l_int32 w;
    l_int32 h;
    l_uint32 refcount;
} BOX;

typedef struct Boxa {
    l_int32  n;
    l_int32  nalloc;
    l_uint32 refcount;
    BOX    **box;
} BOXA;

// ── Image format constants ────────────────────────────────────────────────────
#define IFF_UNKNOWN   0
#define IFF_BMP       1
#define IFF_JFIF_JPEG 2
#define IFF_PNG       3
#define IFF_TIFF      4
#define IFF_PNM       6

// ── Rotation constants ────────────────────────────────────────────────────────
#define L_ROTATE_AREA_MAP  1
#define L_ROTATE_SHEAR     2
#define L_ROTATE_SAMPLING  3
#define L_BRING_IN_WHITE   1
#define L_BRING_IN_BLACK   2

// ── All Leptonica function declarations must use C linkage. ───────────────────
// liblept.so.5 on the TV is a C library — its symbols are unmangled.
// Without extern "C" the C++ compiler emits mangled call sites (e.g.
// _Z7pixReadPKc) which the dynamic linker cannot match to the plain-C
// export pixRead, causing an "undefined symbol" dlopen failure.
#ifdef __cplusplus
extern "C" {
#endif

// ── File I/O ──────────────────────────────────────────────────────────────────
PIX    *pixRead(const char *filename);
PIX    *pixReadMem(const l_uint8 *data, size_t size);
l_int32 pixWrite(const char *filename, PIX *pix, l_int32 format);
void    pixDestroy(PIX **ppix);

// ── Geometry ──────────────────────────────────────────────────────────────────
BOX    *boxCreate(l_int32 x, l_int32 y, l_int32 w, l_int32 h);
void    boxDestroy(BOX **pbox);

// ── Image conversion ──────────────────────────────────────────────────────────
PIX    *pixConvertTo32(PIX *pix);
PIX    *pixConvertTo8(PIX *pix, int cmapflag);
PIX    *pixConvertRGBToGray(PIX *pix, l_float32 rwt, l_float32 gwt, l_float32 bwt);
PIX    *pixScale(PIX *pix, l_float32 scalex, l_float32 scaley);
PIX    *pixRotate(PIX *pix, l_float32 angle, l_int32 type, l_int32 incolor,
                  l_int32 width, l_int32 height);
PIX    *pixClipRectangle(PIX *pix, BOX *box, BOX **pboxc);
void   *pixGetData(PIX *pix);
l_int32 pixGetWidth(PIX *pix);
l_int32 pixGetHeight(PIX *pix);
l_int32 pixGetDepth(PIX *pix);
l_int32 pixGetWpl(PIX *pix);

#ifdef __cplusplus
}
#endif

#endif // LEPTONICA_ALLHEADERS_H_
