// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#ifndef TFLITE_WEBOS_DELEGATE_FACTORY_H_
#define TFLITE_WEBOS_DELEGATE_FACTORY_H_

#include <string>

// Forward-declare opaque TFLite delegate type to avoid header dependency.
struct TfLiteDelegate;

namespace tflite_webos {

// Delegate selection strategy exposed to Dart.
enum class DelegateType {
  kAuto    = 0,  // NPU → GPU → XNNPACK → CPU
  kNpu     = 1,
  kGpu     = 2,
  kXnnpack = 3,
  kCpu     = 4,
};

struct DelegateResult {
  TfLiteDelegate* delegate = nullptr;  // nullptr = use CPU (no delegate)
  std::string     name;                // human-readable name for logging
};

// Creates a delegate according to |type| with progressive fallback.
// Never throws; on any failure the next tier is tried automatically.
// The caller owns the returned delegate and must call DeleteDelegate().
DelegateResult CreateDelegate(DelegateType type);

// Releases a delegate created by CreateDelegate().
// Safe to call with delegate == nullptr.
void DeleteDelegate(DelegateResult& result);

}  // namespace tflite_webos

#endif  // TFLITE_WEBOS_DELEGATE_FACTORY_H_
