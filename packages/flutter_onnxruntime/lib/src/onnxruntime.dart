// Copyright (c) MASIC AI
// All rights reserved.
//
// This source code is licensed under the license found in the
// LICENSE file in the root directory of this source tree.
//
// Vendored from masicai/flutter_onnxruntime into flutter_onnxruntime_webos
// so the plugin is self-contained with no external package dependency.
// All package:flutter_onnxruntime/... imports replaced with local relative imports.

// ignore_for_file: constant_identifier_names

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'flutter_onnxruntime_platform_interface.dart';
import 'ort_provider.dart';
import 'ort_session.dart';

class OnnxRuntime {
  Future<String?> getPlatformVersion() {
    return FlutterOnnxruntimePlatform.instance.getPlatformVersion();
  }

  /// Create an ONNX Runtime session with the given model path
  Future<OrtSession> createSession(
    String modelPath, {
    OrtSessionOptions? options,
  }) async {
    final result = await FlutterOnnxruntimePlatform.instance.createSession(
      modelPath,
      sessionOptions: options?.toMap() ?? {},
    );
    return OrtSession.fromMap(result);
  }

  static const _errorCodesBeforeModelLoad = {
    'SESSION_OPTIONS_ERROR',
    'INVALID_PROVIDER',
    'PROVIDER_ERROR',
    'ENV_NOT_INITIALIZED',
  };

  /// Create an ONNX Runtime session from an asset model file.
  ///
  /// Extracts the asset to the temporary directory then loads from the file
  /// path. On web, the asset key is passed directly.
  Future<OrtSession> createSessionFromAsset(
    String assetKey, {
    OrtSessionOptions? options,
  }) async {
    if (kIsWeb) {
      return createSession(assetKey, options: options);
    }
    final directory = await getTemporaryDirectory();
    final fileName = assetKey.split('/').last;
    final filePath = '${directory.path}${Platform.pathSeparator}$fileName';
    final file = File(filePath);
    final wasCached = await file.exists();
    if (!wasCached) {
      await _extractAsset(assetKey, file);
    }
    try {
      return await createSession(filePath, options: options);
    } catch (e) {
      if (!wasCached ||
          (e is PlatformException &&
              _errorCodesBeforeModelLoad.contains(e.code))) {
        rethrow;
      }
      await _extractAsset(assetKey, file);
      return await createSession(filePath, options: options);
    }
  }

  /// Extracts a bundled asset to [destination] atomically via a sibling .tmp file.
  Future<void> _extractAsset(String assetKey, File destination) async {
    await destination.parent.create(recursive: true);
    final data = await rootBundle.load(assetKey);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final tempFile = File('${destination.path}.tmp');
    await tempFile.writeAsBytes(bytes, flush: true);
    try {
      await tempFile.rename(destination.path);
    } on FileSystemException {
      if (await destination.exists()) await destination.delete();
      await tempFile.rename(destination.path);
    }
  }

  /// Get the available execution providers.
  ///
  /// Provider names reported by the native runtime that match no [OrtProvider]
  /// value are silently dropped so an unknown provider never breaks the call.
  Future<List<OrtProvider>> getAvailableProviders() async {
    final providers = await FlutterOnnxruntimePlatform.instance
        .getAvailableProviders();
    final providersByName = OrtProvider.values.asNameMap();
    final unknown = providers.where((p) => !providersByName.containsKey(p));
    return providers
        .map((p) => providersByName[p])
        .whereType<OrtProvider>()
        .toList();
  }
}
