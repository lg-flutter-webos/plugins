// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:quiver/check.dart';
import 'package:flutter_tflite_webos/src/bindings/bindings.dart';
import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';

import 'ffi/helper.dart';

class Model {
  final Pointer<TfLiteModel> _model;
  // Native buffer for fromBuffer() models — ownership transfers to the
  // Interpreter; do NOT free here. null for fromFile() models.
  final Pointer<Uint8>? buffer;
  bool _deleted = false;

  Pointer<TfLiteModel> get base => _model;

  Model._(this._model, [this.buffer]);

  factory Model.fromFile(String path) {
    final cpath = path.toNativeUtf8().cast<Char>();
    final model = tfliteBinding.TfLiteModelCreateFromFile(cpath);
    calloc.free(cpath);
    checkArgument(
      isNotNull(model),
      message: 'Unable to create model from file',
    );
    return Model._(model);
  }

  factory Model.fromBuffer(Uint8List buffer) {
    final size = buffer.length;
    final ptr = calloc<Uint8>(size);
    ptr.asTypedList(size).setRange(0, size, buffer);
    final model = tfliteBinding.TfLiteModelCreate(ptr.cast(), size);
    checkArgument(
      isNotNull(model),
      message: 'Unable to create model from buffer',
    );
    // ptr ownership passes to the caller (Interpreter) via model.buffer.
    // It must NOT be freed until the Interpreter is closed.
    return Model._(model, ptr);
  }

  void delete() {
    checkState(!_deleted, message: 'Model already deleted.');
    tfliteBinding.TfLiteModelDelete(_model);
    // Do NOT free buffer here — Interpreter.close() is responsible.
    _deleted = true;
  }
}
