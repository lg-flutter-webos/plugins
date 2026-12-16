// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:quiver/check.dart';
import 'package:flutter_tflite_webos/src/bindings/bindings.dart';
import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';
import 'package:flutter_tflite_webos/tflite_flutter.dart';

class GpuDelegateV2 implements Delegate {
  Pointer<TfLiteDelegate> _delegate;
  bool _deleted = false;

  @override
  Pointer<TfLiteDelegate> get base => _delegate;

  GpuDelegateV2._(this._delegate);

  factory GpuDelegateV2({GpuDelegateOptionsV2? options}) {
    return GpuDelegateV2._(
      tfliteBindingGpu.TfLiteGpuDelegateV2Create(options?.base ?? nullptr),
    );
  }

  @override
  void delete() {
    checkState(!_deleted, message: 'TfLiteGpuDelegateV2 already deleted.');
    tfliteBindingGpu.TfLiteGpuDelegateV2Delete(_delegate);
    _deleted = true;
  }
}

class GpuDelegateOptionsV2 {
  Pointer<TfLiteGpuDelegateOptionsV2> _options;
  bool _deleted = false;

  Pointer<TfLiteGpuDelegateOptionsV2> get base => _options;
  GpuDelegateOptionsV2._(this._options);

  factory GpuDelegateOptionsV2({
    bool isPrecisionLossAllowed = false,
    int inferencePreference = TfLiteGpuInferenceUsage
        .TFLITE_GPU_INFERENCE_PREFERENCE_FAST_SINGLE_ANSWER,
    int inferencePriority1 =
        TfLiteGpuInferencePriority.TFLITE_GPU_INFERENCE_PRIORITY_MAX_PRECISION,
    int inferencePriority2 =
        TfLiteGpuInferencePriority.TFLITE_GPU_INFERENCE_PRIORITY_AUTO,
    int inferencePriority3 =
        TfLiteGpuInferencePriority.TFLITE_GPU_INFERENCE_PRIORITY_AUTO,
    List<int> experimentalFlags = const [
      TfLiteGpuExperimentalFlags.TFLITE_GPU_EXPERIMENTAL_FLAGS_ENABLE_QUANT,
    ],
    int maxDelegatePartitions = 1,
  }) {
    final o = calloc<TfLiteGpuDelegateOptionsV2>();
    o.ref
      ..is_precision_loss_allowed = isPrecisionLossAllowed ? 1 : 0
      ..inference_preference = inferencePreference
      ..inference_priority1 = inferencePriority1
      ..inference_priority2 = inferencePriority2
      ..inference_priority3 = inferencePriority3
      ..experimental_flags = _bitmask(experimentalFlags)
      ..max_delegated_partitions = maxDelegatePartitions;
    return GpuDelegateOptionsV2._(o);
  }

  void delete() {
    checkState(!_deleted, message: 'GpuDelegateOptionsV2 already deleted.');
    calloc.free(_options);
    _deleted = true;
  }

  static int _bitmask(List<int> flags) {
    int mask = 0;
    for (final f in flags) {
      switch (f) {
        case TfLiteGpuExperimentalFlags
            .TFLITE_GPU_EXPERIMENTAL_FLAGS_ENABLE_QUANT:
          mask |= 1;
          break;
        case TfLiteGpuExperimentalFlags.TFLITE_GPU_EXPERIMENTAL_FLAGS_CL_ONLY:
          mask |= 2;
          break;
        case TfLiteGpuExperimentalFlags.TFLITE_GPU_EXPERIMENTAL_FLAGS_GL_ONLY:
          mask |= 4;
          break;
      }
    }
    return mask;
  }
}
