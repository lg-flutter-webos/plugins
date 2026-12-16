/* Copyright 2020 The TensorFlow Authors. All Rights Reserved.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

/*
 * Vendored by tensorflow_lite_webos for the webOS Flutter plugin.
 *
 * Source: tensorflow/lite/core/c/c_api_types.h @ TensorFlow v2.13.0
 * License: Apache 2.0  (https://github.com/tensorflow/tensorflow)
 *
 * This header is a SELF-CONTAINED snapshot of the public TFLite C types.
 * It has NO dependency on any other TensorFlow header.  Its sole purpose is
 * to allow the plugin to compile against a webOS SDK that does not ship
 * TFLite development headers, while remaining ABI-compatible with the
 * libtensorflow-lite.so that is already present on every webOS TV.
 *
 * DO NOT modify the type definitions or enum values — they must stay
 * bit-for-bit identical to the TFLite ABI.
 */

#ifndef TFLITE_WEBOS_VENDORED_C_API_TYPES_H_
#define TFLITE_WEBOS_VENDORED_C_API_TYPES_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* -------------------------------------------------------------------------
 * TFL_CAPI_EXPORT: symbol visibility
 * ---------------------------------------------------------------------- */
#ifdef SWIG
#  define TFL_CAPI_EXPORT
#elif defined(TFL_STATIC_LIBRARY_BUILD)
#  define TFL_CAPI_EXPORT
#elif defined(_WIN32)
#  ifdef TFL_COMPILE_LIBRARY
#    define TFL_CAPI_EXPORT __declspec(dllexport)
#  else
#    define TFL_CAPI_EXPORT __declspec(dllimport)
#  endif
#else
#  define TFL_CAPI_EXPORT __attribute__((visibility("default")))
#endif

/* -------------------------------------------------------------------------
 * TfLiteStatus — return codes used throughout the C API
 * ---------------------------------------------------------------------- */
typedef enum TfLiteStatus {
  kTfLiteOk                  = 0,
  kTfLiteError               = 1,
  kTfLiteDelegateError       = 2,
  kTfLiteApplicationError    = 3,
  kTfLiteDelegateDataNotFound    = 4,
  kTfLiteDelegateDataWriteError  = 5,
  kTfLiteDelegateDataReadError   = 6,
  kTfLiteUnresolvedOps           = 7,
  kTfLiteCancelled               = 8,
} TfLiteStatus;

/* -------------------------------------------------------------------------
 * TfLiteType — tensor element types
 * Values are fixed by the ABI and must not be changed.
 * ---------------------------------------------------------------------- */
typedef enum {
  kTfLiteNoType    =  0,
  kTfLiteFloat32   =  1,
  kTfLiteInt32     =  2,
  kTfLiteUInt8     =  3,
  kTfLiteInt64     =  4,
  kTfLiteString    =  5,
  kTfLiteBool      =  6,
  kTfLiteInt16     =  7,
  kTfLiteComplex64 =  8,
  kTfLiteInt8      =  9,
  kTfLiteFloat16   = 10,
  kTfLiteFloat64   = 11,
  kTfLiteComplex128 = 12,
  kTfLiteUInt64    = 13,
  kTfLiteResource  = 14,
  kTfLiteVariant   = 15,
  kTfLiteUInt32    = 16,
  kTfLiteUInt16    = 17,
  kTfLiteInt4      = 18,
} TfLiteType;

/* -------------------------------------------------------------------------
 * TfLiteQuantizationParams — asymmetric quantization metadata
 * ---------------------------------------------------------------------- */
typedef struct TfLiteQuantizationParams {
  float   scale;
  int32_t zero_point;
} TfLiteQuantizationParams;

/* -------------------------------------------------------------------------
 * Opaque forward declarations used by c_api.h
 * ---------------------------------------------------------------------- */
typedef struct TfLiteOpaqueContext    TfLiteOpaqueContext;
typedef struct TfLiteOpaqueNode       TfLiteOpaqueNode;
typedef struct TfLiteOpaqueTensor     TfLiteOpaqueTensor;

/* TfLiteDelegate: forward-declared here; defined fully in common.h.
 * We never dereference it — it only ever crosses the boundary as a pointer. */
typedef struct TfLiteDelegate         TfLiteDelegate;

typedef struct TfLiteOpaqueDelegateStruct TfLiteOpaqueDelegateStruct;

/* On standard (non-Play-Services, non-STABLE_ABI) TFLite builds,
 * TfLiteOpaqueDelegate is a typedef alias for TfLiteDelegate.
 * The conditional below mirrors the upstream definition exactly. */
#if defined(TFLITE_WITH_STABLE_ABI) || defined(TFLITE_USE_OPAQUE_DELEGATE)
typedef TfLiteOpaqueDelegateStruct TfLiteOpaqueDelegate;
#else
typedef TfLiteDelegate             TfLiteOpaqueDelegate;
#endif

#ifdef __cplusplus
}  /* extern "C" */
#endif

#endif  /* TFLITE_WEBOS_VENDORED_C_API_TYPES_H_ */
