// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// webOS platform support for flutter_onnxruntime.
//
// webOS TVs ship /usr/lib/libonnxruntime.so.1 (v1.15.0) as a system library —
// no bundling is needed. The full FlutterOnnxruntimePlatform interface is
// implemented in native C++ (webos/flutter_onnxruntime_webos_plugin.cc) and
// wired to the standard 'flutter_onnxruntime' MethodChannel.
//
// Because webOS uses pluginClass + dartPluginClass, the engine auto-calls
// FlutterOnnxruntimeWebOSPlugin.registerWith() on startup. That method sets
// the MethodChannelFlutterOnnxruntime instance — the C++ layer behind the
// 'flutter_onnxruntime' channel handles all 12 methods natively.
//
// Usage in your app:
//   1. Add to pubspec.yaml:
//        flutter_onnxruntime_webos: ...   # this package (provides the API too)
//
//   2. No extra init needed — just use the exported APIs:
//        final onnxruntime = OnnxRuntime();
//        final session = await onnxruntime.createSession('/path/to/model.onnx');
//        final result  = await session.run({'input': inputTensor});

library flutter_onnxruntime_webos;

import 'dart:io';

import 'src/flutter_onnxruntime_method_channel.dart';
import 'src/flutter_onnxruntime_platform_interface.dart';
import 'src/ort_value.dart';

export 'src/flutter_onnxruntime_platform_interface.dart'
    show FlutterOnnxruntimePlatform;
export 'src/flutter_onnxruntime_method_channel.dart'
    show MethodChannelFlutterOnnxruntime;
export 'src/onnxruntime.dart' show OnnxRuntime;
export 'src/ort_model_metadata.dart' show OrtModelMetadata;
export 'src/ort_provider.dart' show OrtProvider;
export 'src/ort_session.dart' show OrtSession, OrtSessionOptions, OrtRunOptions;
export 'src/ort_value.dart' show OrtValue, OrtDataType;

// ── Platform registration ─────────────────────────────────────────────────────

/// webOS implementation of [FlutterOnnxruntimePlatform].
///
/// The heavy lifting is done entirely in C++ via the 'flutter_onnxruntime'
/// MethodChannel (flutter_onnxruntime_webos_plugin.cc). This Dart class is the
/// registration hook that the Flutter engine calls automatically on startup.
class FlutterOnnxruntimeWebOSPlugin extends FlutterOnnxruntimePlatform {
  /// Called automatically by the engine when the plugin is registered.
  static void registerWith() {
    FlutterOnnxruntimePlatform.instance = MethodChannelFlutterOnnxruntime();
  }

  // Delegate every method to the MethodChannel implementation.
  final _delegate = MethodChannelFlutterOnnxruntime();

  @override
  Future<String?> getPlatformVersion() => _delegate.getPlatformVersion();

  @override
  Future<Map<String, dynamic>> createSession(
    String modelPath, {
    Map<String, dynamic>? sessionOptions,
  }) => _delegate.createSession(modelPath, sessionOptions: sessionOptions);

  @override
  Future<List<String>> getAvailableProviders() =>
      _delegate.getAvailableProviders();

  @override
  Future<Map<String, dynamic>> runInference(
    String sessionId,
    Map<String, OrtValue> inputs, {
    Map<String, dynamic>? runOptions,
  }) => _delegate.runInference(sessionId, inputs, runOptions: runOptions);

  @override
  Future<void> closeSession(String sessionId) =>
      _delegate.closeSession(sessionId);

  @override
  Future<Map<String, dynamic>> getMetadata(String sessionId) =>
      _delegate.getMetadata(sessionId);

  @override
  Future<List<Map<String, dynamic>>> getInputInfo(String sessionId) =>
      _delegate.getInputInfo(sessionId);

  @override
  Future<List<Map<String, dynamic>>> getOutputInfo(String sessionId) =>
      _delegate.getOutputInfo(sessionId);

  @override
  Future<Map<String, dynamic>> createOrtValue(
    String sourceType,
    dynamic data,
    List<int> shape,
  ) => _delegate.createOrtValue(sourceType, data, shape);

  @override
  Future<Map<String, dynamic>> convertOrtValue(
    String valueId,
    String targetType,
  ) => _delegate.convertOrtValue(valueId, targetType);

  @override
  Future<Map<String, dynamic>> getOrtValueData(String valueId) =>
      _delegate.getOrtValueData(valueId);

  @override
  Future<void> releaseOrtValue(String valueId) =>
      _delegate.releaseOrtValue(valueId);
}

// ── Optional init helper ──────────────────────────────────────────────────────

/// Verifies that the ONNX Runtime library is present on the device.
///
/// Optional — the C++ plugin also fails gracefully at first use if the library
/// is missing. Call this early in main() to surface the error before any model
/// load is attempted.
///
/// Throws [StateError] if the library cannot be found.
void initOnnxruntimeWebos({
  void Function(String message)? logInfo,
  void Function(String message)? logError,
}) {
  logInfo?.call(
    'initOnnxruntimeWebos: start'
    '  platform=${Platform.operatingSystem}'
    '  isAndroid=${Platform.isAndroid}'
    '  isLinux=${Platform.isLinux}',
  );

  const candidates = <String>[
    '/usr/lib/libonnxruntime.so.1',
    '/usr/lib/libonnxruntime.so.1.15.0',
    '/usr/lib/libonnxruntime.so',
  ];

  for (final path in candidates) {
    if (File(path).existsSync()) {
      logInfo?.call('initOnnxruntimeWebos: library found at $path');
      return;
    }
    logInfo?.call('initOnnxruntimeWebos: not found at $path');
  }

  final msg =
      'flutter_onnxruntime_webos: OnnxRuntime library not found.\n'
      'Checked: ${candidates.join(', ')}\n'
      'Ensure the webOS firmware includes libonnxruntime.so.1 in /usr/lib/.';
  logError?.call('initOnnxruntimeWebos: FATAL $msg');
  throw StateError(msg);
}
