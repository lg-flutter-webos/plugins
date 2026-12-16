// Copyright (c) MASIC AI
// All rights reserved.
//
// This source code is licensed under the license found in the
// LICENSE file in the root directory of this source tree.
//
// Vendored from masicai/flutter_onnxruntime into flutter_onnxruntime_webos
// so the plugin is self-contained with no external package dependency.
// All package:flutter_onnxruntime/... imports replaced with local relative imports.

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'flutter_onnxruntime_method_channel.dart';
import 'ort_value.dart';

abstract class FlutterOnnxruntimePlatform extends PlatformInterface {
  FlutterOnnxruntimePlatform() : super(token: _token);

  static final Object _token = Object();

  static FlutterOnnxruntimePlatform _instance =
      MethodChannelFlutterOnnxruntime();

  static FlutterOnnxruntimePlatform get instance => _instance;

  static set instance(FlutterOnnxruntimePlatform instance) {
    PlatformInterface.verify(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }

  Future<Map<String, dynamic>> createSession(
    String modelPath, {
    Map<String, dynamic>? sessionOptions,
  }) {
    throw UnimplementedError('createSession() has not been implemented.');
  }

  Future<List<String>> getAvailableProviders() {
    throw UnimplementedError(
      'getAvailableProviders() has not been implemented.',
    );
  }

  Future<Map<String, dynamic>> runInference(
    String sessionId,
    Map<String, OrtValue> inputs, {
    Map<String, dynamic>? runOptions,
  }) {
    throw UnimplementedError('runInference() has not been implemented.');
  }

  Future<void> closeSession(String sessionId) {
    throw UnimplementedError('closeSession() has not been implemented.');
  }

  Future<Map<String, dynamic>> getMetadata(String sessionId) {
    throw UnimplementedError('getMetadata() has not been implemented.');
  }

  Future<List<Map<String, dynamic>>> getInputInfo(String sessionId) {
    throw UnimplementedError('getInputInfo() has not been implemented.');
  }

  Future<List<Map<String, dynamic>>> getOutputInfo(String sessionId) {
    throw UnimplementedError('getOutputInfo() has not been implemented.');
  }

  Future<Map<String, dynamic>> createOrtValue(
    String sourceType,
    dynamic data,
    List<int> shape,
  ) {
    throw UnimplementedError('createOrtValue() has not been implemented.');
  }

  Future<Map<String, dynamic>> convertOrtValue(
    String valueId,
    String targetType,
  ) {
    throw UnimplementedError('convertOrtValue() has not been implemented.');
  }

  Future<Map<String, dynamic>> getOrtValueData(String valueId) {
    throw UnimplementedError('getOrtValueData() has not been implemented.');
  }

  Future<void> releaseOrtValue(String valueId) {
    throw UnimplementedError('releaseOrtValue() has not been implemented.');
  }
}
