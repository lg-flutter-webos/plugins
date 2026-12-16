// Copyright (c) MASIC AI
// All rights reserved.
//
// This source code is licensed under the license found in the
// LICENSE file in the root directory of this source tree.
//
// Vendored from masicai/flutter_onnxruntime into flutter_onnxruntime_webos
// so the plugin is self-contained with no external package dependency.
// All package:flutter_onnxruntime/... imports replaced with local relative imports.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'flutter_onnxruntime_platform_interface.dart';
import 'ort_value.dart';

/// An implementation of [FlutterOnnxruntimePlatform] that uses method channels.
class MethodChannelFlutterOnnxruntime extends FlutterOnnxruntimePlatform {
  @visibleForTesting
  final methodChannel = const MethodChannel('flutter_onnxruntime');

  @override
  Future<String?> getPlatformVersion() async {
    return await methodChannel.invokeMethod<String>('getPlatformVersion');
  }

  @override
  Future<Map<String, dynamic>> createSession(
    String modelPath, {
    Map<String, dynamic>? sessionOptions,
  }) async {
    final result = await methodChannel.invokeMethod<Map<Object?, Object?>>(
      'createSession',
      {'modelPath': modelPath, 'sessionOptions': sessionOptions ?? {}},
    );
    return _toStringDynamic(result ?? {});
  }

  @override
  Future<List<String>> getAvailableProviders() async {
    final result = await methodChannel.invokeMethod<List<Object?>>(
      'getAvailableProviders',
    );
    return result?.map((item) => item.toString()).toList() ?? [];
  }

  @override
  Future<Map<String, dynamic>> runInference(
    String sessionId,
    Map<String, OrtValue> inputs, {
    Map<String, dynamic>? runOptions,
  }) async {
    final processedInputs = <String, dynamic>{};
    for (final entry in inputs.entries) {
      processedInputs[entry.key] = {'valueId': entry.value.id};
    }
    final result = await methodChannel.invokeMethod<Map<Object?, Object?>>(
      'runInference',
      {
        'sessionId': sessionId,
        'inputs': processedInputs,
        'runOptions': runOptions ?? {},
      },
    );
    return _toStringDynamic(result ?? {});
  }

  @override
  Future<void> closeSession(String sessionId) async {
    await methodChannel.invokeMethod<void>('closeSession', {
      'sessionId': sessionId,
    });
  }

  @override
  Future<Map<String, dynamic>> getMetadata(String sessionId) async {
    final result = await methodChannel.invokeMethod<Map<Object?, Object?>>(
      'getMetadata',
      {'sessionId': sessionId},
    );
    return _toStringDynamic(result ?? {});
  }

  @override
  Future<List<Map<String, dynamic>>> getInputInfo(String sessionId) async {
    final result = await methodChannel.invokeMethod<List<Object?>>(
      'getInputInfo',
      {'sessionId': sessionId},
    );
    return result
            ?.map((item) => _toStringDynamic(item as Map<Object?, Object?>))
            .toList() ??
        [];
  }

  @override
  Future<List<Map<String, dynamic>>> getOutputInfo(String sessionId) async {
    final result = await methodChannel.invokeMethod<List<Object?>>(
      'getOutputInfo',
      {'sessionId': sessionId},
    );
    return result
            ?.map((item) => _toStringDynamic(item as Map<Object?, Object?>))
            .toList() ??
        [];
  }

  @override
  Future<Map<String, dynamic>> createOrtValue(
    String sourceType,
    dynamic data,
    List<int> shape,
  ) async {
    final result = await methodChannel.invokeMethod<Map<Object?, Object?>>(
      'createOrtValue',
      {'sourceType': sourceType, 'data': data, 'shape': shape},
    );
    return _toStringDynamic(result ?? {});
  }

  @override
  Future<Map<String, dynamic>> convertOrtValue(
    String valueId,
    String targetType,
  ) async {
    final result = await methodChannel.invokeMethod<Map<Object?, Object?>>(
      'convertOrtValue',
      {'valueId': valueId, 'targetType': targetType},
    );
    return _toStringDynamic(result ?? {});
  }

  @override
  Future<Map<String, dynamic>> getOrtValueData(String valueId) async {
    final result = await methodChannel.invokeMethod<Map<Object?, Object?>>(
      'getOrtValueData',
      {'valueId': valueId},
    );
    return _toStringDynamic(result ?? {});
  }

  @override
  Future<void> releaseOrtValue(String valueId) async {
    await methodChannel.invokeMethod<void>('releaseOrtValue', {
      'valueId': valueId,
    });
  }

  Map<String, dynamic> _toStringDynamic(Map<Object?, Object?> map) {
    return map.map((key, value) => MapEntry(key.toString(), value));
  }
}
