// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';

import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';

abstract class Delegate {
  Pointer<TfLiteDelegate> get base;
  void delete();
}
