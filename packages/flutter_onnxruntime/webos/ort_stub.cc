// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Link-time stub for libonnxruntime.so.1 on webOS.
//
// This file is compiled into a shared library (libonnxruntime_1_20.so.1) whose
// sole purpose is to give the cross-linker a DT_NEEDED entry to satisfy
// when building the plugin .so. At runtime on device the dynamic linker
// finds the real /usr/lib/libonnxruntime_1_20.so.1 first (it is on the default
// LD_LIBRARY_PATH), so this stub is never actually executed.
//
// The stub provides the one symbol that onnxruntime_cxx_api.h's global
// initializer needs: OrtGetApiBase. Returning nullptr here is safe because
// this code only runs if the real ORT library is somehow absent.

#include "ort_include/onnxruntime_c_api.h"

extern "C" {

ORT_EXPORT const OrtApiBase* ORT_API_CALL OrtGetApiBase(void) NO_EXCEPTION {
    // On device /usr/lib/libonnxruntime.so.1 overrides this.
    // If this stub is actually called, ORT is not installed on the device.
    return nullptr;
}

}  // extern "C"
