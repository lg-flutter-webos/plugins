// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';
import 'dart:io';

import 'package:quiver/check.dart';
import 'package:flutter_tflite_webos/src/bindings/bindings.dart';
import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';
import 'package:flutter_tflite_webos/tflite_flutter.dart';

class InterpreterOptions {
  final Pointer<TfLiteInterpreterOptions> _options;
  bool _deleted = false;

  Pointer<TfLiteInterpreterOptions> get base => _options;

  InterpreterOptions._(this._options);

  factory InterpreterOptions() =>
      InterpreterOptions._(tfliteBinding.TfLiteInterpreterOptionsCreate());

  void delete() {
    checkState(!_deleted, message: 'InterpreterOptions already deleted.');
    tfliteBinding.TfLiteInterpreterOptionsDelete(_options);
    _deleted = true;
  }

  set threads(int threads) =>
      tfliteBinding.TfLiteInterpreterOptionsSetNumThreads(_options, threads);

  set useNnApiForAndroid(bool useNnApi) {
    if (Platform.isAndroid) {
      tfliteBinding.TfLiteInterpreterOptionsSetUseNNAPI(_options, useNnApi);
    }
  }

  set useMetalDelegateForIOS(bool useMetal) {
    if (Platform.isIOS) addDelegate(GpuDelegate());
  }

  void addDelegate(Delegate delegate) {
    tfliteBinding.TfLiteInterpreterOptionsAddDelegate(_options, delegate.base);
  }
}
