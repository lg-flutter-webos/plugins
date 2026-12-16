// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

// tflite_loader.h — runtime loader for libtensorflow-lite.so
//
// The webOS NDK sysroot does not ship libtensorflow-lite.so, so we cannot
// link against TFLite at build time.  All symbols are resolved at runtime
// via dlopen/dlsym against /usr/lib/libtensorflow-lite.so on the TV.
// Types come from the vendored TensorFlow v2.13.0 headers (Apache 2.0) so
// the function pointer table matches the real ABI exactly.
//
// Usage:
//   TFLiteLoader& tf = TFLiteLoader::Get();
//   if (!tf.loaded()) { /* runtime not available */ }
//   TfLiteModel* m = tf.ModelCreateFromFile("/path/to/model.tflite");

#ifndef TFLITE_WEBOS_LOADER_H_
#define TFLITE_WEBOS_LOADER_H_

#include <string>

// Vendored TFLite C API types (TensorFlow v2.13.0, Apache 2.0).
// CMakeLists.txt places third_party/tensorflow_lite_c first on the include
// path so this resolves to the vendored copy, not any SDK header.
#include <tensorflow/lite/c/c_api.h>

namespace tflite_webos {

class TFLiteLoader {
 public:
  // Returns the singleton.  Loads the library on the first call.
  static TFLiteLoader& Get();

  // True if dlopen succeeded and every required symbol was resolved.
  bool loaded() const { return loaded_; }

  // Human-readable error from the last failed load attempt.
  const std::string& error() const { return error_; }

  // ------------------------------------------------------------------
  // Function pointer table.
  // All types come from the vendored c_api.h — no hand-written ABI.
  // Callers must check loaded() before using any pointer.
  // ------------------------------------------------------------------

  // Model
  TfLiteModel* (*ModelCreateFromFile)(const char* path)            = nullptr;
  TfLiteModel* (*ModelCreate)(const void* data, size_t size)       = nullptr;
  void         (*ModelDelete)(TfLiteModel*)                        = nullptr;

  // Interpreter options
  TfLiteInterpreterOptions* (*InterpreterOptionsCreate)()          = nullptr;
  void (*InterpreterOptionsDelete)(TfLiteInterpreterOptions*)      = nullptr;
  void (*InterpreterOptionsSetNumThreads)(TfLiteInterpreterOptions*,
                                          int32_t)                 = nullptr;
  void (*InterpreterOptionsAddDelegate)(TfLiteInterpreterOptions*,
                                        TfLiteOpaqueDelegate*)     = nullptr;

  // Interpreter
  TfLiteInterpreter* (*InterpreterCreate)(
      const TfLiteModel*,
      const TfLiteInterpreterOptions*)                             = nullptr;
  void         (*InterpreterDelete)(TfLiteInterpreter*)            = nullptr;
  TfLiteStatus (*InterpreterAllocateTensors)(TfLiteInterpreter*)   = nullptr;
  TfLiteStatus (*InterpreterInvoke)(TfLiteInterpreter*)            = nullptr;
  int32_t (*InterpreterGetInputTensorCount)(
      const TfLiteInterpreter*)                                    = nullptr;
  int32_t (*InterpreterGetOutputTensorCount)(
      const TfLiteInterpreter*)                                    = nullptr;
  TfLiteTensor* (*InterpreterGetInputTensor)(
      const TfLiteInterpreter*, int32_t)                           = nullptr;
  const TfLiteTensor* (*InterpreterGetOutputTensor)(
      const TfLiteInterpreter*, int32_t)                           = nullptr;
  TfLiteStatus (*InterpreterResizeInputTensor)(
      TfLiteInterpreter*, int32_t, const int*, int32_t)            = nullptr;

  // Tensor accessors
  TfLiteType  (*TensorType)(const TfLiteTensor*)                   = nullptr;
  int32_t     (*TensorNumDims)(const TfLiteTensor*)                = nullptr;
  int32_t     (*TensorDim)(const TfLiteTensor*, int32_t)           = nullptr;
  size_t      (*TensorByteSize)(const TfLiteTensor*)               = nullptr;
  const char* (*TensorName)(const TfLiteTensor*)                   = nullptr;
  // TfLiteTensorQuantizationParams intentionally omitted —
  // it returns a struct by value whose layout is ABI-version-dependent.
  TfLiteStatus (*TensorCopyFromBuffer)(TfLiteTensor*,
                                       const void*, size_t)        = nullptr;
  TfLiteStatus (*TensorCopyToBuffer)(const TfLiteTensor*,
                                     void*, size_t)                = nullptr;

 private:
  TFLiteLoader();

  bool        loaded_ = false;
  std::string error_;
};

}  // namespace tflite_webos

#endif  // TFLITE_WEBOS_LOADER_H_
