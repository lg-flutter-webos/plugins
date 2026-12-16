// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:quiver/check.dart';
import 'package:flutter_tflite_webos/src/bindings/bindings.dart';
import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';

import 'ffi/helper.dart';
import 'interpreter_options.dart';
import 'model.dart';
import 'tensor.dart';

class Interpreter {
  final Pointer<TfLiteInterpreter> _interpreter;
  // Holds the native model buffer alive for fromBuffer() interpreters.
  // Must not be freed until close() is called.
  final Pointer<Uint8>? _modelBuffer;
  bool _deleted = false;
  bool _allocated = false;
  int _lastNativeInferenceDurationMicroSeconds = 0;

  List<Tensor>? _inputTensors;
  List<Tensor>? _outputTensors;
  int? _inputTensorsCount;
  int? _outputTensorsCount;

  int get lastNativeInferenceDurationMicroSeconds =>
      _lastNativeInferenceDurationMicroSeconds;

  Interpreter._(this._interpreter, [this._modelBuffer]);

  Interpreter._allocated_(this._interpreter, [this._modelBuffer]) {
    allocateTensors();
  }

  factory Interpreter._create(Model model, {InterpreterOptions? options}) {
    final i = tfliteBinding.TfLiteInterpreterCreate(
      model.base,
      options?.base ?? cast<TfLiteInterpreterOptions>(nullptr),
    );
    checkArgument(isNotNull(i), message: 'Unable to create interpreter.');
    // Transfer model buffer ownership to the interpreter.
    return Interpreter._allocated_(i, model.buffer);
  }

  factory Interpreter.fromFile(File modelFile, {InterpreterOptions? options}) {
    final model = Model.fromFile(modelFile.path);
    final interp = Interpreter._create(model, options: options);
    model.delete();
    return interp;
  }

  factory Interpreter.fromBuffer(
    Uint8List buffer, {
    InterpreterOptions? options,
  }) {
    final model = Model.fromBuffer(buffer);
    final interp = Interpreter._create(model, options: options);
    model.delete();
    return interp;
  }

  static Future<Interpreter> fromAsset(
    String assetName, {
    InterpreterOptions? options,
  }) async {
    final raw = await rootBundle.load(assetName);
    return Interpreter.fromBuffer(raw.buffer.asUint8List(), options: options);
  }

  factory Interpreter.fromAddress(
    int address, {
    bool allocated = false,
    bool deleted = false,
  }) {
    // fromAddress wraps an existing interpreter pointer — no buffer ownership.
    return Interpreter._(Pointer<TfLiteInterpreter>.fromAddress(address))
      .._deleted = deleted
      .._allocated = allocated;
  }

  void close() {
    checkState(!_deleted, message: 'Interpreter already deleted.');
    tfliteBinding.TfLiteInterpreterDelete(_interpreter);
    // Free the model buffer now that the interpreter no longer needs it.
    if (_modelBuffer != null) calloc.free(_modelBuffer!);
    _deleted = true;
  }

  void allocateTensors() {
    checkState(
      tfliteBinding.TfLiteInterpreterAllocateTensors(_interpreter) ==
          TfLiteStatus.kTfLiteOk,
    );
    _allocated = true;
  }

  void invoke() {
    checkState(_allocated, message: 'Interpreter not allocated.');
    checkState(
      tfliteBinding.TfLiteInterpreterInvoke(_interpreter) ==
          TfLiteStatus.kTfLiteOk,
    );
  }

  void run(Object input, Object output) =>
      runForMultipleInputs([input], {0: output});

  void runForMultipleInputs(List<Object> inputs, Map<int, Object> outputs) {
    if (outputs.isEmpty) throw ArgumentError('Outputs should not be empty.');
    runInference(inputs);
    var out = getOutputTensors();
    for (var i = 0; i < out.length; i++) out[i].copyTo(outputs[i]!);
  }

  void runInference(List<Object> inputs) {
    if (inputs.isEmpty) throw ArgumentError('Inputs should not be empty.');
    var inputTensors = getInputTensors();
    for (int i = 0; i < inputs.length; i++) {
      final newShape = inputTensors[i].getInputShapeIfDifferent(inputs[i]);
      if (newShape != null) resizeInputTensor(i, newShape);
    }
    if (!_allocated) {
      allocateTensors();
      _allocated = true;
    }
    inputTensors = getInputTensors();
    for (int i = 0; i < inputs.length; i++) inputTensors[i].setTo(inputs[i]);
    final start = DateTime.now().microsecondsSinceEpoch;
    invoke();
    _lastNativeInferenceDurationMicroSeconds =
        DateTime.now().microsecondsSinceEpoch - start;
  }

  List<Tensor> getInputTensors() {
    if (_inputTensors != null) return _inputTensors!;
    return List.generate(
      tfliteBinding.TfLiteInterpreterGetInputTensorCount(_interpreter),
      (i) => Tensor(
        tfliteBinding.TfLiteInterpreterGetInputTensor(_interpreter, i),
      ),
      growable: false,
    );
  }

  List<Tensor> getOutputTensors() {
    if (_outputTensors != null) return _outputTensors!;
    return List.generate(
      tfliteBinding.TfLiteInterpreterGetOutputTensorCount(_interpreter),
      (i) => Tensor(
        tfliteBinding.TfLiteInterpreterGetOutputTensor(_interpreter, i),
      ),
      growable: false,
    );
  }

  void resizeInputTensor(int tensorIndex, List<int> shape) {
    final dims = calloc<Int>(shape.length);
    dims
        .cast<Int32>()
        .asTypedList(shape.length)
        .setRange(0, shape.length, shape);
    final status = tfliteBinding.TfLiteInterpreterResizeInputTensor(
      _interpreter,
      tensorIndex,
      dims,
      shape.length,
    );
    calloc.free(dims);
    checkState(status == TfLiteStatus.kTfLiteOk);
    _inputTensors = null;
    _outputTensors = null;
    _allocated = false;
  }

  Tensor getInputTensor(int index) {
    _inputTensorsCount ??= tfliteBinding.TfLiteInterpreterGetInputTensorCount(
      _interpreter,
    );
    if (index < 0 || index >= _inputTensorsCount!)
      throw ArgumentError('Invalid input index: $index');
    return _inputTensors?[index] ??
        Tensor(
          tfliteBinding.TfLiteInterpreterGetInputTensor(_interpreter, index),
        );
  }

  Tensor getOutputTensor(int index) {
    _outputTensorsCount ??= tfliteBinding.TfLiteInterpreterGetOutputTensorCount(
      _interpreter,
    );
    if (index < 0 || index >= _outputTensorsCount!)
      throw ArgumentError('Invalid output index: $index');
    return _outputTensors?[index] ??
        Tensor(
          tfliteBinding.TfLiteInterpreterGetOutputTensor(_interpreter, index),
        );
  }

  int getInputIndex(String opName) {
    var t = getInputTensors();
    var map = {for (var i = 0; i < t.length; i++) t[i].name: i};
    if (map.containsKey(opName)) return map[opName]!;
    throw ArgumentError('$opName is not a valid input name. Available: $map');
  }

  int getOutputIndex(String opName) {
    var t = getOutputTensors();
    var map = {for (var i = 0; i < t.length; i++) t[i].name: i};
    if (map.containsKey(opName)) return map[opName]!;
    throw ArgumentError('$opName is not a valid output name. Available: $map');
  }

  void resetVariableTensors() {
    checkState(!_deleted, message: 'Interpreter already closed.');
    tfliteBinding.TfLiteInterpreterResetVariableTensors(_interpreter);
  }

  int get address => _interpreter.address;
  bool get isAllocated => _allocated;
  bool get isDeleted => _deleted;
}
