// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

// webOS platform support for tflite_flutter.
//
// This package ships the full TFLite Dart API (Interpreter, Tensor,
// IsolateInterpreter, XNNPackDelegate, etc.) with a webOS-aware library
// loader built in. There is no separate tflite_flutter dependency.
//
// Usage in your app:
//   1. Add to pubspec.yaml:
//        flutter_tflite_webos: ...
//
//   2. Replace:
//        import 'package:tflite_flutter/tflite_flutter.dart';
//      with:
//        import 'package:flutter_tflite_webos/tflite_flutter.dart';
//
//   3. Call initTfliteWebos() in main() before runApp():
//        void main() {
//          initTfliteWebos(
//            logInfo:  (m) => _logger.info('TFLITE', m, withLocation: false),
//            logError: (m) => _logger.error('TFLITE', m, withLocation: false),
//          );
//          runApp(const MyApp());
//        }
//
// The TFLite library (/usr/lib/libtensorflowlite.so) is loaded directly from
// the system path — no CMakeLists.txt changes or bundle symlinks required.

library flutter_tflite_webos;

import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_tflite_webos/tflite_flutter_platform_interface.dart';

export 'tflite_flutter.dart';

// ── Platform interface ────────────────────────────────────────────────────────

/// webOS implementation of [TfliteFlutterPlatform].
/// Auto-registered via dartPluginClass in pubspec.yaml.
class TfliteFlutterWebOSPlugin extends TfliteFlutterPlatform {
  static void registerWith() {
    TfliteFlutterPlatform.instance = TfliteFlutterWebOSPlugin();
  }

  final MethodChannel _channel = const MethodChannel('flutter_tflite');

  @override
  Future<String?> getPlatformVersion() async {
    return _channel.invokeMethod<String>('getPlatformVersion');
  }
}

// ── Library loader ────────────────────────────────────────────────────────────

/// Pre-loads the TFLite native library from the app bundle on webOS.
///
/// Must be called in main() before runApp() and any tflite_flutter API.
///
/// Pass optional [logInfo] / [logError] callbacks to see which library path
/// was loaded (useful for debugging on device via pmlog).
///
/// Throws [StateError] if the library cannot be found at any candidate path.
void initTfliteWebos({
  void Function(String message)? logInfo,
  void Function(String message)? logError,
}) {
  // FLUTTER_BUNDLE_PATH is set by the webOS launcher at runtime.
  final bundlePath =
      Platform.environment['FLUTTER_BUNDLE_PATH'] ??
      Directory(Platform.resolvedExecutable).parent.path;

  logInfo?.call(
    'initTfliteWebos: starting'
    '  platform=${Platform.operatingSystem}'
    '  isAndroid=${Platform.isAndroid}'
    '  isLinux=${Platform.isLinux}'
    '  bundlePath=$bundlePath',
  );

  // Load the TFLite C API library directly from the system path.
  // On webOS, /usr/lib/libtensorflowlite.so exports the full C API
  // (TfLiteVersion, TfLiteInterpreterCreate, etc.) — no blobs/ needed.
  final candidates = [
    '/usr/lib/libtensorflowlite.so',
    '/usr/lib/libtensorflow-lite.so',
  ];

  final errors = <String>[];
  for (final path in candidates) {
    try {
      DynamicLibrary.open(path);
      logInfo?.call('initTfliteWebos: loaded $path');
      return;
    } catch (e) {
      logError?.call('initTfliteWebos: skip $path → $e');
      errors.add('  $path → $e');
    }
  }

  final msg =
      'flutter_tflite_webos: failed to load TFLite library.\n'
      'bundlePath=$bundlePath\n'
      '${errors.join('\n')}\n'
      'Fix: ensure /usr/lib/libtensorflowlite.so exists on the device.\n'
      '(C API library — NOT libtensorflow-lite.so which is C++ only)';

  logError?.call('initTfliteWebos: FATAL $msg');
  throw StateError(msg);
}
