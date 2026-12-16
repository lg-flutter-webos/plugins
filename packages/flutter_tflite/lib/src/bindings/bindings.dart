// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';
import 'dart:io';

import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';

final DynamicLibrary _dylib = () {
  // webOS: FLUTTER_BUNDLE_PATH is set by the launcher. Load the system
  // TFLite C API library directly — no blobs/ or symlinks needed.
  final bundlePath = Platform.environment['FLUTTER_BUNDLE_PATH'];
  if (bundlePath != null && bundlePath.isNotEmpty) {
    for (final path in [
      '/usr/lib/libtensorflowlite.so',
      '/usr/lib/libtensorflow-lite.so',
    ]) {
      try {
        return DynamicLibrary.open(path);
      } catch (_) {
        continue;
      }
    }
  }

  if (Platform.isAndroid) {
    return DynamicLibrary.open('libtensorflowlite_jni.so');
  }

  if (Platform.isIOS) {
    return DynamicLibrary.process();
  }

  if (Platform.isMacOS) {
    return DynamicLibrary.open(
      '${Directory(Platform.resolvedExecutable).parent.parent.path}/resources/libtensorflowlite_c-mac.dylib',
    );
  }

  if (Platform.isLinux) {
    return DynamicLibrary.open(
      '${Directory(Platform.resolvedExecutable).parent.path}/blobs/libtensorflowlite_c-linux.so',
    );
  }

  if (Platform.isWindows) {
    return DynamicLibrary.open(
      '${Directory(Platform.resolvedExecutable).parent.path}/blobs/libtensorflowlite_c-win.dll',
    );
  }

  throw UnsupportedError('Unknown platform: ${Platform.operatingSystem}');
}();

final DynamicLibrary _dylibGpu = () {
  if (Platform.isAndroid) {
    return DynamicLibrary.open('libtensorflowlite_gpu_jni.so');
  }

  throw UnsupportedError('Unknown platform: ${Platform.operatingSystem}');
}();

/// TensorFlowLite Bindings
final tfliteBinding = TensorFlowLiteBindings(_dylib);

/// TensorFlowLite Gpu Bindings
final tfliteBindingGpu = TensorFlowLiteBindings(_dylibGpu);
