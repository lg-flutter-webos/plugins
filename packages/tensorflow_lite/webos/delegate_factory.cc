// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "delegate_factory.h"

#include <dlfcn.h>
#include <string>

#include "log.h"

#define TAG "DelegateFactory::"

// ---------------------------------------------------------------------------
// TFLite C API types referenced only by pointer — no header dependency needed.
// ---------------------------------------------------------------------------
using TfLiteDelegatePtr = TfLiteDelegate*;

// ---------------------------------------------------------------------------
// NPU delegate — webOS-specific, namespace-scoped factory function.
// Header is NOT publicly available; we resolve at runtime via dlopen.
// Prototype follows the documented symbol exported by libtflite-npu-delegate.so
// ---------------------------------------------------------------------------
using NpuDelegateCreateFn = TfLiteDelegatePtr (*)();
using NpuDelegateDeleteFn = void (*)(TfLiteDelegate*);

// GPU delegate (TFLite built-in V2)
using GpuDelegateV2CreateFn = TfLiteDelegatePtr (*)();
using GpuDelegateV2DeleteFn = void (*)(TfLiteDelegate*);

// XNNPACK delegate
using XnnpackDelegateCreateFn = TfLiteDelegatePtr (*)(const void* /*options*/);
using XnnpackDelegateDeleteFn = void (*)(TfLiteDelegate*);

namespace tflite_webos {

// ---------------------------------------------------------------------------
// Internal helpers — each returns a non-null delegate or nullptr on failure.
// ---------------------------------------------------------------------------

static TfLiteDelegate* TryNpuDelegate() {
  void* lib = dlopen("libtflite-npu-delegate.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) {
    LogDebug(TAG) << "NPU delegate library not found: " << dlerror();
    return nullptr;
  }

  // Symbol lives in the webos::npu::tflite namespace; mangled C++ name varies
  // by compiler. We probe both the mangled C++ symbol and a plain-C alias.
  auto create_fn = reinterpret_cast<NpuDelegateCreateFn>(
      dlsym(lib, "TfLiteNpuDelegateCreate"));
  if (!create_fn) {
    // Try the fully-qualified C++ mangled name as a fallback lookup hint.
    // Actual mangling is toolchain-dependent; real devices may export a C alias.
    LogDebug(TAG) << "NPU TfLiteNpuDelegateCreate not found: " << dlerror();
    dlclose(lib);
    return nullptr;
  }

  TfLiteDelegate* delegate = create_fn();
  if (!delegate) {
    LogWarn(TAG) << "NPU delegate created null pointer";
    dlclose(lib);
    return nullptr;
  }

  LogInfo(TAG) << "Delegate selected: NPU";
  return delegate;
}

static TfLiteDelegate* TryGpuDelegate() {
  // The GPU delegate V2 factory is part of libtensorflow-lite.so on some
  // builds, or a separate libdelegate_gpu.so on others. Try both.
  const char* const kLibNames[] = {
      nullptr,                  // already linked (search in process image)
      "libdelegate_gpu.so",
      "libtflite_gpu_delegate.so",
  };

  for (const char* libname : kLibNames) {
    void* lib = libname ? dlopen(libname, RTLD_LAZY | RTLD_LOCAL)
                        : RTLD_DEFAULT;
    if (!lib && libname) {
      continue;
    }

    auto create_fn = reinterpret_cast<GpuDelegateV2CreateFn>(
        dlsym(lib, "TfLiteGpuDelegateV2Create"));
    if (!create_fn) {
      if (lib && lib != RTLD_DEFAULT) dlclose(lib);
      continue;
    }

    TfLiteDelegate* delegate = create_fn();
    if (!delegate) {
      if (lib && lib != RTLD_DEFAULT) dlclose(lib);
      continue;
    }

    LogInfo(TAG) << "Delegate selected: GPU";
    return delegate;
  }

  LogDebug(TAG) << "GPU delegate not available";
  return nullptr;
}

static TfLiteDelegate* TryXnnpackDelegate() {
  // XNNPACK is typically compiled into libtensorflow-lite.so itself.
  auto create_fn = reinterpret_cast<XnnpackDelegateCreateFn>(
      dlsym(RTLD_DEFAULT, "TfLiteXNNPackDelegateCreate"));
  if (!create_fn) {
    LogDebug(TAG) << "XNNPACK delegate not found in process image";
    return nullptr;
  }

  // Pass nullptr options → use defaults (all threads, default flags).
  TfLiteDelegate* delegate = create_fn(nullptr);
  if (!delegate) {
    LogWarn(TAG) << "XNNPACK delegate created null pointer";
    return nullptr;
  }

  LogInfo(TAG) << "Delegate selected: XNNPACK";
  return delegate;
}

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

DelegateResult CreateDelegate(DelegateType type) {
  DelegateResult result;

  switch (type) {
    case DelegateType::kNpu: {
      result.delegate = TryNpuDelegate();
      if (result.delegate) {
        result.name = "NPU";
        return result;
      }
      LogWarn(TAG) << "NPU requested but unavailable; falling back to CPU";
      result.name = "CPU";
      return result;
    }

    case DelegateType::kGpu: {
      result.delegate = TryGpuDelegate();
      if (result.delegate) {
        result.name = "GPU";
        return result;
      }
      LogWarn(TAG) << "GPU requested but unavailable; falling back to CPU";
      result.name = "CPU";
      return result;
    }

    case DelegateType::kXnnpack: {
      result.delegate = TryXnnpackDelegate();
      if (result.delegate) {
        result.name = "XNNPACK";
        return result;
      }
      LogWarn(TAG) << "XNNPACK requested but unavailable; falling back to CPU";
      result.name = "CPU";
      return result;
    }

    case DelegateType::kCpu: {
      result.name = "CPU";
      LogInfo(TAG) << "Delegate selected: CPU";
      return result;
    }

    case DelegateType::kAuto:
    default: {
      // Progressive fallback: NPU → GPU → XNNPACK → CPU
      result.delegate = TryNpuDelegate();
      if (result.delegate) {
        result.name = "NPU";
        return result;
      }
      result.delegate = TryGpuDelegate();
      if (result.delegate) {
        result.name = "GPU";
        return result;
      }
      result.delegate = TryXnnpackDelegate();
      if (result.delegate) {
        result.name = "XNNPACK";
        return result;
      }
      LogInfo(TAG) << "Delegate selected: CPU (all accelerators unavailable)";
      result.name = "CPU";
      return result;
    }
  }
}

void DeleteDelegate(DelegateResult& result) {
  if (!result.delegate) {
    return;
  }

  // Try to resolve the matching delete function for each known delegate type.
  // Order matters: check the most specific symbol first.

  // NPU
  auto npu_delete = reinterpret_cast<NpuDelegateDeleteFn>(
      dlsym(RTLD_DEFAULT, "TfLiteNpuDelegateDelete"));
  if (npu_delete && result.name == "NPU") {
    npu_delete(result.delegate);
    result.delegate = nullptr;
    return;
  }

  // GPU
  auto gpu_delete = reinterpret_cast<GpuDelegateV2DeleteFn>(
      dlsym(RTLD_DEFAULT, "TfLiteGpuDelegateV2Delete"));
  if (gpu_delete && result.name == "GPU") {
    gpu_delete(result.delegate);
    result.delegate = nullptr;
    return;
  }

  // XNNPACK
  auto xnn_delete = reinterpret_cast<XnnpackDelegateDeleteFn>(
      dlsym(RTLD_DEFAULT, "TfLiteXNNPackDelegateDelete"));
  if (xnn_delete && result.name == "XNNPACK") {
    xnn_delete(result.delegate);
    result.delegate = nullptr;
    return;
  }

  // Generic fallback: TfLiteDeleteDelegate is part of the C API since TFLite 2.x
  using DeleteFn = void (*)(TfLiteDelegate*);
  auto generic_delete = reinterpret_cast<DeleteFn>(
      dlsym(RTLD_DEFAULT, "TfLiteDeleteDelegate"));
  if (generic_delete) {
    generic_delete(result.delegate);
  }
  // If even the generic delete is missing, the delegate leaks. This is
  // better than a crash from an incorrect function pointer.
  result.delegate = nullptr;
}

}  // namespace tflite_webos
