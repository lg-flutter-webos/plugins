// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:quiver/check.dart';
import 'package:flutter_tflite_webos/src/bindings/bindings.dart';
import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';

import '../delegate.dart';

class XNNPackDelegate implements Delegate {
  Pointer<TfLiteDelegate> _delegate;
  bool _deleted = false;

  @override
  Pointer<TfLiteDelegate> get base => _delegate;

  XNNPackDelegate._(this._delegate);

  factory XNNPackDelegate({XNNPackDelegateOptions? options}) {
    return XNNPackDelegate._(
      tfliteBinding.TfLiteXNNPackDelegateCreate(options?.base ?? nullptr),
    );
  }

  @override
  void delete() {
    checkState(!_deleted, message: 'XNNPackDelegate already deleted.');
    tfliteBinding.TfLiteXNNPackDelegateDelete(_delegate);
    _deleted = true;
  }
}

class XNNPackDelegateOptions {
  Pointer<TfLiteXNNPackDelegateOptions> _options;
  bool _deleted = false;

  Pointer<TfLiteXNNPackDelegateOptions> get base => _options;
  XNNPackDelegateOptions._(this._options);

  factory XNNPackDelegateOptions({int numThreads = 1}) {
    final o = calloc<TfLiteXNNPackDelegateOptions>();
    o.ref.num_threads = numThreads;
    return XNNPackDelegateOptions._(o);
  }

  void delete() {
    checkState(!_deleted, message: 'XNNPackDelegateOptions already deleted.');
    calloc.free(_options);
    _deleted = true;
  }
}
