// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:quiver/check.dart';
import 'package:flutter_tflite_webos/src/bindings/bindings.dart';
import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';
import 'package:flutter_tflite_webos/tflite_flutter.dart';

class CoreMlDelegate implements Delegate {
  Pointer<TfLiteDelegate> _delegate;
  bool _deleted = false;

  @override
  Pointer<TfLiteDelegate> get base => _delegate;

  CoreMlDelegate._(this._delegate);

  factory CoreMlDelegate({CoreMlDelegateOptions? options}) {
    return CoreMlDelegate._(
      tfliteBinding.TfLiteCoreMlDelegateCreate(
        (options ?? CoreMlDelegateOptions()).base,
      ),
    );
  }

  @override
  void delete() {
    checkState(!_deleted, message: 'CoreMlDelegate already deleted.');
    tfliteBinding.TfLiteCoreMlDelegateDelete(_delegate);
    _deleted = true;
  }
}

class CoreMlDelegateOptions {
  Pointer<TfLiteCoreMlDelegateOptions> _options;
  bool _deleted = false;

  Pointer<TfLiteCoreMlDelegateOptions> get base => _options;
  CoreMlDelegateOptions._(this._options);

  factory CoreMlDelegateOptions({
    int enabledDevices = TfLiteCoreMlDelegateEnabledDevices
        .TfLiteCoreMlDelegateDevicesWithNeuralEngine,
    int coremlVersion = 0,
    int maxDelegatedPartitions = 0,
    int minNodesPerPartition = 2,
  }) {
    final o = calloc<TfLiteCoreMlDelegateOptions>();
    o.ref
      ..enabled_devices = enabledDevices
      ..coreml_version = coremlVersion
      ..max_delegated_partitions = maxDelegatedPartitions
      ..min_nodes_per_partition = minNodesPerPartition;
    return CoreMlDelegateOptions._(o);
  }

  void delete() {
    checkState(!_deleted, message: 'CoreMlDelegateOptions already deleted.');
    calloc.free(_options);
    _deleted = true;
  }
}
