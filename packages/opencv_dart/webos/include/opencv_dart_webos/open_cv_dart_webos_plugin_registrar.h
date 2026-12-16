// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Plugin registrar header for opencv_dart_webos.
//
// The function name is derived from pubspec.yaml:
//   flutter.plugin.platforms.webos.pluginClass: OpenCvDartWebosPluginRegistrar
// Flutter snake_cases this to:
//   open_cv_dart_webos_plugin_registrar.h
// and generates a call to:
//   OpenCvDartWebosPluginRegistrarRegisterWithRegistrar()
//
// See also: flutter_onnxruntime_webos/flutter_onnxruntime_webos_plugin.h

#ifndef FLUTTER_PLUGIN_OPEN_CV_DART_WEBOS_PLUGIN_REGISTRAR_H_
#define FLUTTER_PLUGIN_OPEN_CV_DART_WEBOS_PLUGIN_REGISTRAR_H_

#include <flutter_plugin_registrar.h>

#ifdef FLUTTER_PLUGIN_IMPL
#define FLUTTER_PLUGIN_EXPORT __attribute__((visibility("default")))
#else
#define FLUTTER_PLUGIN_EXPORT
#endif

#ifdef __cplusplus
extern "C" {
#endif

FLUTTER_PLUGIN_EXPORT void OpenCvDartWebosPluginRegistrarRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar);

#ifdef __cplusplus
}
#endif

#endif  // FLUTTER_PLUGIN_OPEN_CV_DART_WEBOS_PLUGIN_REGISTRAR_H_
