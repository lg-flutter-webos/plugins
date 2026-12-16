/* Copyright 2018 The TensorFlow Authors. All Rights Reserved.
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
 * Source: tensorflow/lite/core/c/c_api.h @ TensorFlow v2.13.0
 * License: Apache 2.0  (https://github.com/tensorflow/tensorflow)
 *
 * This is a SELF-CONTAINED, dependency-free snapshot of the TFLite C API
 * limited to the symbols confirmed exported by libtensorflow-lite.so on
 * webOS TVs (verified via `strings /usr/lib/libtensorflow-lite.so`).
 *
 * The upstream header chain (c_api.h → builtin_ops.h → async/c/types.h)
 * is NOT available in the webOS NDK.  This vendored copy eliminates those
 * transitive dependencies while keeping every function signature and type
 * definition ABI-compatible with the runtime library already on the device.
 *
 * Symbols included are exactly those called by interpreter_manager.cc:
 *   Model:       TfLiteModelCreate, TfLiteModelCreateFromFile, TfLiteModelDelete
 *   Options:     TfLiteInterpreterOptionsCreate, TfLiteInterpreterOptionsDelete,
 *                TfLiteInterpreterOptionsSetNumThreads,
 *                TfLiteInterpreterOptionsAddDelegate
 *   Interpreter: TfLiteInterpreterCreate, TfLiteInterpreterDelete,
 *                TfLiteInterpreterAllocateTensors, TfLiteInterpreterInvoke,
 *                TfLiteInterpreterGetInputTensorCount,
 *                TfLiteInterpreterGetOutputTensorCount,
 *                TfLiteInterpreterGetInputTensor,
 *                TfLiteInterpreterGetOutputTensor,
 *                TfLiteInterpreterResizeInputTensor
 *   Tensor:      TfLiteTensorType, TfLiteTensorNumDims, TfLiteTensorDim,
 *                TfLiteTensorByteSize, TfLiteTensorName,
 *                TfLiteTensorQuantizationParams,
 *                TfLiteTensorCopyFromBuffer, TfLiteTensorCopyToBuffer
 *
 * DO NOT add symbols here that have not been confirmed on the TV runtime.
 */

#ifndef TFLITE_WEBOS_VENDORED_C_API_H_
#define TFLITE_WEBOS_VENDORED_C_API_H_

#include <stdarg.h>
#include <stddef.h>
#include <stdint.h>

/* Pull in the self-contained type definitions. */
#include "tensorflow/lite/c/c_api_types.h"

#ifdef __cplusplus
extern "C" {
#endif

/* =========================================================================
 * Opaque handle types
 * ====================================================================== */

/** TfLiteModel wraps a loaded TensorFlow Lite model flatbuffer. */
typedef struct TfLiteModel TfLiteModel;

/** TfLiteInterpreterOptions holds configuration for interpreter creation. */
typedef struct TfLiteInterpreterOptions TfLiteInterpreterOptions;

/** TfLiteInterpreter performs inference on a TfLiteModel. */
typedef struct TfLiteInterpreter TfLiteInterpreter;

/** TfLiteTensor wraps one tensor (input or output) in an interpreter. */
typedef struct TfLiteTensor TfLiteTensor;

/* =========================================================================
 * Model API
 * ====================================================================== */

/**
 * Returns a model from the provided in-memory buffer, or NULL on failure.
 *
 * IMPORTANT: The caller owns the buffer.  The buffer MUST remain valid and
 * unmodified for the entire lifetime of the TfLiteModel AND every
 * TfLiteInterpreter created from it.  (TfLiteModelCreate does NOT copy the
 * buffer.)
 */
TFL_CAPI_EXPORT extern TfLiteModel* TfLiteModelCreate(
    const void* model_data, size_t model_size);

/**
 * Returns a model loaded from a file path, or NULL on failure.
 *
 * The file contents must not be modified during the lifetime of the model
 * or any interpreter derived from it.
 */
TFL_CAPI_EXPORT extern TfLiteModel* TfLiteModelCreateFromFile(
    const char* model_path);

/**
 * Destroys the model.  Safe to call with NULL.
 */
TFL_CAPI_EXPORT extern void TfLiteModelDelete(TfLiteModel* model);

/* =========================================================================
 * Interpreter options API
 * ====================================================================== */

/** Returns a new TfLiteInterpreterOptions with default settings. */
TFL_CAPI_EXPORT extern TfLiteInterpreterOptions*
TfLiteInterpreterOptionsCreate(void);

/**
 * Destroys interpreter options.  Safe to call with NULL.
 *
 * The caller may destroy the options object immediately after calling
 * TfLiteInterpreterCreate() — the interpreter copies what it needs.
 */
TFL_CAPI_EXPORT extern void TfLiteInterpreterOptionsDelete(
    TfLiteInterpreterOptions* options);

/**
 * Sets the number of CPU threads the interpreter may use.
 * Pass a positive integer; pass -1 to let the runtime choose.
 */
TFL_CAPI_EXPORT extern void TfLiteInterpreterOptionsSetNumThreads(
    TfLiteInterpreterOptions* options, int32_t num_threads);

/**
 * Adds a hardware delegate.  The delegate is applied during
 * TfLiteInterpreterCreate().  The caller retains ownership of the delegate
 * and must ensure it outlives the interpreter.
 *
 * On standard (non-Play-Services) TFLite builds TfLiteOpaqueDelegate is
 * a typedef alias for TfLiteDelegate, so passing a TfLiteDelegate* is safe.
 */
TFL_CAPI_EXPORT extern void TfLiteInterpreterOptionsAddDelegate(
    TfLiteInterpreterOptions* options, TfLiteOpaqueDelegate* delegate);

/* =========================================================================
 * Interpreter API
 * ====================================================================== */

/**
 * Creates an interpreter for the given model.
 *
 * - model must be non-NULL and remain valid for the interpreter's lifetime.
 * - optional_options may be NULL (default configuration is used).
 * - Returns NULL on failure.
 *
 * The caller MUST call TfLiteInterpreterAllocateTensors() before running
 * inference or reading tensor data.
 */
TFL_CAPI_EXPORT extern TfLiteInterpreter* TfLiteInterpreterCreate(
    const TfLiteModel*              model,
    const TfLiteInterpreterOptions* optional_options);

/**
 * Destroys the interpreter and releases all associated resources.
 * Safe to call with NULL.
 */
TFL_CAPI_EXPORT extern void TfLiteInterpreterDelete(
    TfLiteInterpreter* interpreter);

/**
 * Allocates (or re-allocates after a resize) memory for all tensors.
 *
 * Must be called before the first inference and after every call to
 * TfLiteInterpreterResizeInputTensor().
 *
 * Returns kTfLiteOk on success.
 */
TFL_CAPI_EXPORT extern TfLiteStatus TfLiteInterpreterAllocateTensors(
    TfLiteInterpreter* interpreter);

/**
 * Runs a single forward pass.
 *
 * Input tensors must be populated (via TfLiteTensorCopyFromBuffer) before
 * calling this.  On success output tensors contain valid data.
 *
 * Returns kTfLiteOk on success.
 */
TFL_CAPI_EXPORT extern TfLiteStatus TfLiteInterpreterInvoke(
    TfLiteInterpreter* interpreter);

/** Returns the number of input tensors in the model. */
TFL_CAPI_EXPORT extern int32_t TfLiteInterpreterGetInputTensorCount(
    const TfLiteInterpreter* interpreter);

/** Returns the number of output tensors in the model. */
TFL_CAPI_EXPORT extern int32_t TfLiteInterpreterGetOutputTensorCount(
    const TfLiteInterpreter* interpreter);

/**
 * Returns the input tensor at the given index (0-based).
 *
 * The returned pointer is valid until the interpreter is deleted or
 * TfLiteInterpreterAllocateTensors() is called again.
 * REQUIRES: 0 <= input_index < TfLiteInterpreterGetInputTensorCount()
 */
TFL_CAPI_EXPORT extern TfLiteTensor* TfLiteInterpreterGetInputTensor(
    const TfLiteInterpreter* interpreter, int32_t input_index);

/**
 * Returns the output tensor at the given index (0-based).
 *
 * Best practice: read output tensors AFTER calling TfLiteInterpreterInvoke().
 * REQUIRES: 0 <= output_index < TfLiteInterpreterGetOutputTensorCount()
 */
TFL_CAPI_EXPORT extern const TfLiteTensor* TfLiteInterpreterGetOutputTensor(
    const TfLiteInterpreter* interpreter, int32_t output_index);

/**
 * Resizes input tensor at input_index to the dimensions given by input_dims.
 *
 * After calling this, TfLiteInterpreterAllocateTensors() MUST be called
 * before invoking the interpreter.
 *
 * This function copies the dims array; the caller may free it immediately.
 * Returns kTfLiteOk on success.
 */
TFL_CAPI_EXPORT extern TfLiteStatus TfLiteInterpreterResizeInputTensor(
    TfLiteInterpreter* interpreter,
    int32_t            input_index,
    const int*         input_dims,
    int32_t            input_dims_size);

/* =========================================================================
 * Tensor accessor API
 * ====================================================================== */

/** Returns the element type of the tensor. */
TFL_CAPI_EXPORT extern TfLiteType TfLiteTensorType(
    const TfLiteTensor* tensor);

/** Returns the rank (number of dimensions) of the tensor, or -1 on error. */
TFL_CAPI_EXPORT extern int32_t TfLiteTensorNumDims(
    const TfLiteTensor* tensor);

/**
 * Returns the size of dimension dim_index.
 * REQUIRES: 0 <= dim_index < TfLiteTensorNumDims(tensor)
 */
TFL_CAPI_EXPORT extern int32_t TfLiteTensorDim(
    const TfLiteTensor* tensor, int32_t dim_index);

/** Returns the total byte size of the tensor data buffer. */
TFL_CAPI_EXPORT extern size_t TfLiteTensorByteSize(
    const TfLiteTensor* tensor);

/** Returns the null-terminated name of the tensor, or NULL. */
TFL_CAPI_EXPORT extern const char* TfLiteTensorName(
    const TfLiteTensor* tensor);

/** Returns the asymmetric quantization parameters for the tensor.
 *
 * WARNING: This function returns TfLiteQuantizationParams by value.
 * Calling it via a mismatched ABI (e.g. from a plugin compiled against
 * different struct layout) causes SIGSEGV on ARM.
 * It is declared here for completeness but the plugin does NOT call it.
 * Use TfLiteTensorCopyToBuffer + manual interpretation instead.
 */
TFL_CAPI_EXPORT extern TfLiteQuantizationParams
TfLiteTensorQuantizationParams(const TfLiteTensor* tensor);

/**
 * Copies input_data_size bytes from input_data into the tensor's buffer.
 * REQUIRES: input_data_size == TfLiteTensorByteSize(tensor)
 * Returns kTfLiteOk on success.
 */
TFL_CAPI_EXPORT extern TfLiteStatus TfLiteTensorCopyFromBuffer(
    TfLiteTensor* tensor,
    const void*   input_data,
    size_t        input_data_size);

/**
 * Copies output_data_size bytes from the tensor's buffer into output_data.
 * REQUIRES: output_data_size == TfLiteTensorByteSize(tensor)
 * Returns kTfLiteOk on success.
 */
TFL_CAPI_EXPORT extern TfLiteStatus TfLiteTensorCopyToBuffer(
    const TfLiteTensor* output_tensor,
    void*               output_data,
    size_t              output_data_size);

#ifdef __cplusplus
}  /* extern "C" */
#endif

#endif  /* TFLITE_WEBOS_VENDORED_C_API_H_ */
