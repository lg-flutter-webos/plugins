// Copyright (c) MASIC AI
// All rights reserved.
//
// This source code is licensed under the license found in the
// LICENSE file in the root directory of this source tree.
//
// Vendored from masicai/flutter_onnxruntime into flutter_onnxruntime_webos
// so the plugin is self-contained with no external package dependency.
// All package:flutter_onnxruntime/... imports replaced with local relative imports.

import 'flutter_onnxruntime_platform_interface.dart';
import 'ort_model_metadata.dart';
import 'ort_provider.dart';
import 'ort_value.dart';

class OrtSession {
  final String id;
  final List<String> inputNames;
  final List<String> outputNames;

  OrtSession._({
    required this.id,
    required this.inputNames,
    required this.outputNames,
  });

  factory OrtSession.fromMap(Map<String, dynamic> map) {
    return OrtSession._(
      id: map['sessionId'] as String,
      inputNames: List<String>.from(map['inputNames'] ?? []),
      outputNames: List<String>.from(map['outputNames'] ?? []),
    );
  }

  /// Run inference on the session.
  ///
  /// [inputs] is a map of input names to OrtValue objects.
  /// [options] is optional run configuration.
  Future<Map<String, OrtValue>> run(
    Map<String, OrtValue> inputs, {
    OrtRunOptions? options,
  }) async {
    final result = await FlutterOnnxruntimePlatform.instance.runInference(
      id,
      inputs,
      runOptions: options?.toMap() ?? {},
    );
    final outputs = <String, OrtValue>{};
    for (final entry in result.entries) {
      final tensorMap = {
        'valueId': entry.value[0],
        'dataType': entry.value[1],
        'shape': entry.value[2],
      };
      outputs[entry.key] = OrtValue.fromMap(tensorMap);
    }
    return outputs;
  }

  Future<void> close() async {
    await FlutterOnnxruntimePlatform.instance.closeSession(id);
  }

  Future<OrtModelMetadata> getMetadata() async {
    final metadataMap = await FlutterOnnxruntimePlatform.instance.getMetadata(
      id,
    );
    return OrtModelMetadata.fromMap(metadataMap);
  }

  Future<List<Map<String, dynamic>>> getInputInfo() async {
    final inputInfoMap = await FlutterOnnxruntimePlatform.instance.getInputInfo(
      id,
    );
    return inputInfoMap.map((info) => Map<String, dynamic>.from(info)).toList();
  }

  Future<List<Map<String, dynamic>>> getOutputInfo() async {
    final outputInfoMap = await FlutterOnnxruntimePlatform.instance
        .getOutputInfo(id);
    return outputInfoMap
        .map((info) => Map<String, dynamic>.from(info))
        .toList();
  }
}

class OrtSessionOptions {
  final int? intraOpNumThreads;
  final int? interOpNumThreads;
  final List<OrtProvider>? providers;
  final bool? useArena;
  final int? deviceId;
  final Map<String, String>? sessionConfigs;

  OrtSessionOptions({
    this.intraOpNumThreads,
    this.interOpNumThreads,
    this.providers,
    this.useArena,
    this.deviceId,
    this.sessionConfigs,
  });

  Map<String, dynamic> toMap() {
    return {
      if (intraOpNumThreads != null) 'intraOpNumThreads': intraOpNumThreads,
      if (interOpNumThreads != null) 'interOpNumThreads': interOpNumThreads,
      if (providers != null && providers!.isNotEmpty)
        'providers': providers!.map((p) => p.name).toList(),
      if (useArena != null) 'useArena': useArena,
      if (deviceId != null) 'deviceId': deviceId,
      if (sessionConfigs != null && sessionConfigs!.isNotEmpty)
        'sessionConfigs': sessionConfigs,
    };
  }
}

class OrtRunOptions {
  // 0=Verbose, 1=Info, 2=Warning, 3=Error, 4=Fatal
  final int? logSeverityLevel;
  final int? logVerbosityLevel;
  final bool? terminate;

  OrtRunOptions({
    this.logSeverityLevel,
    this.logVerbosityLevel,
    this.terminate,
  });

  Map<String, dynamic> toMap() {
    return {
      if (logSeverityLevel != null) 'logSeverityLevel': logSeverityLevel,
      if (logVerbosityLevel != null) 'logVerbosityLevel': logVerbosityLevel,
      if (terminate != null) 'terminate': terminate,
    };
  }
}
