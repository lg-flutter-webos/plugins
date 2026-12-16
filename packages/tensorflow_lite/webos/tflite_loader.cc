// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "tflite_loader.h"

#include <dlfcn.h>
#include <string>

#include "log.h"

#define TAG "TFLiteLoader::"

// Path of the runtime library on every webOS TV.
static constexpr const char* kTFLiteLibPath = "/usr/lib/libtensorflow-lite.so";

namespace tflite_webos {

// ---------------------------------------------------------------------------
// Helper: resolve one symbol from |lib|.
// Returns false and fills |err| if the symbol is missing.
// ---------------------------------------------------------------------------
template <typename FnPtr>
static bool Resolve(void* lib, const char* sym, FnPtr& out,
                    std::string& err) {
  out = reinterpret_cast<FnPtr>(dlsym(lib, sym));
  if (!out) {
    err = std::string("dlsym(") + sym + "): " + dlerror();
    return false;
  }
  return true;
}

// ---------------------------------------------------------------------------
// Constructor — loads the library and resolves every symbol.
// ---------------------------------------------------------------------------
TFLiteLoader::TFLiteLoader() {
  LogInfo(TAG) << "dlopen(" << kTFLiteLibPath << ")";

  void* lib = dlopen(kTFLiteLibPath, RTLD_NOW | RTLD_LOCAL);
  if (!lib) {
    error_ = std::string("dlopen failed: ") + dlerror();
    LogError(TAG) << error_;
    return;
  }

  // Resolve each symbol. Any single failure marks the loader not-loaded.
#define LOAD(field, symbol)                      \
  if (!Resolve(lib, (symbol), field, error_)) { \
    LogError(TAG) << error_;                     \
    return;                                      \
  }

  // Model
  LOAD(ModelCreateFromFile,  "TfLiteModelCreateFromFile");
  LOAD(ModelCreate,          "TfLiteModelCreate");
  LOAD(ModelDelete,          "TfLiteModelDelete");

  // Options
  LOAD(InterpreterOptionsCreate,        "TfLiteInterpreterOptionsCreate");
  LOAD(InterpreterOptionsDelete,        "TfLiteInterpreterOptionsDelete");
  LOAD(InterpreterOptionsSetNumThreads, "TfLiteInterpreterOptionsSetNumThreads");
  LOAD(InterpreterOptionsAddDelegate,   "TfLiteInterpreterOptionsAddDelegate");

  // Interpreter
  LOAD(InterpreterCreate,               "TfLiteInterpreterCreate");
  LOAD(InterpreterDelete,               "TfLiteInterpreterDelete");
  LOAD(InterpreterAllocateTensors,      "TfLiteInterpreterAllocateTensors");
  LOAD(InterpreterInvoke,               "TfLiteInterpreterInvoke");
  LOAD(InterpreterGetInputTensorCount,  "TfLiteInterpreterGetInputTensorCount");
  LOAD(InterpreterGetOutputTensorCount, "TfLiteInterpreterGetOutputTensorCount");
  LOAD(InterpreterGetInputTensor,       "TfLiteInterpreterGetInputTensor");
  LOAD(InterpreterGetOutputTensor,      "TfLiteInterpreterGetOutputTensor");
  LOAD(InterpreterResizeInputTensor,    "TfLiteInterpreterResizeInputTensor");

  // Tensor accessors
  LOAD(TensorType,            "TfLiteTensorType");
  LOAD(TensorNumDims,         "TfLiteTensorNumDims");
  LOAD(TensorDim,             "TfLiteTensorDim");
  LOAD(TensorByteSize,        "TfLiteTensorByteSize");
  LOAD(TensorName,            "TfLiteTensorName");
  // TfLiteTensorQuantizationParams is intentionally not loaded — it returns a
  // struct by value whose layout varies across TFLite builds (SIGSEGV on ARM).
  LOAD(TensorCopyFromBuffer,  "TfLiteTensorCopyFromBuffer");
  LOAD(TensorCopyToBuffer,    "TfLiteTensorCopyToBuffer");

#undef LOAD

  loaded_ = true;
  LogInfo(TAG) << "TFLite runtime loaded";
}

// ---------------------------------------------------------------------------
// Singleton accessor
// ---------------------------------------------------------------------------
TFLiteLoader& TFLiteLoader::Get() {
  static TFLiteLoader instance;
  return instance;
}

}  // namespace tflite_webos
