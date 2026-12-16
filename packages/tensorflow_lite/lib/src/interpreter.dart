// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'delegate.dart';
import 'interpreter_options.dart';
import 'tensor.dart';

export 'tensor.dart';
export 'interpreter_options.dart';

// ---------------------------------------------------------------------------
// Internal channel — not part of the public API.
// ---------------------------------------------------------------------------
const MethodChannel _channel = MethodChannel('tensorflow_lite_webos');

// Converts a Dart [Delegate] enum to the integer the C++ plugin expects.
// Values match DelegateType in delegate_factory.h.
int _delegateIndex(Delegate d) {
  switch (d) {
    case Delegate.auto:
      return 0;
    case Delegate.npu:
      return 1;
    case Delegate.gpu:
      return 2;
    case Delegate.xnnpack:
      return 3;
    case Delegate.cpu:
      return 4;
  }
}

// ---------------------------------------------------------------------------
// Conversion helpers
// ---------------------------------------------------------------------------

/// Converts an arbitrary [Object] to a flat [Uint8List] suitable for passing
/// to a TFLite input tensor.
///
/// Supports:
/// - [Uint8List] / [Int8List] / [Int16List] / [Int32List] / [Float32List]
///   / [Float64List] (passed as-is after a byte-view copy)
/// - [List<double>] → Float32List
/// - [List<int>]    → Int32List
/// - Nested [List] (row-major flattening)
Uint8List _toBytes(Object input) {
  if (input is Uint8List) return input;
  if (input is TypedData) {
    return Uint8List.view(
      (input as TypedData).buffer,
      (input as TypedData).offsetInBytes,
      (input as TypedData).lengthInBytes,
    );
  }
  if (input is List<double>) {
    return Uint8List.view(Float32List.fromList(input).buffer);
  }
  if (input is List<int>) {
    return Uint8List.view(Int32List.fromList(input).buffer);
  }
  if (input is List) {
    // Flatten nested list to a Float32List (most common model input type).
    final flat = <double>[];
    void flatten(dynamic obj) {
      if (obj is List) {
        for (final item in obj) flatten(item);
      } else if (obj is double) {
        flat.add(obj);
      } else if (obj is int) {
        flat.add(obj.toDouble());
      } else if (obj is num) {
        flat.add(obj.toDouble());
      }
    }

    flatten(input);
    return Uint8List.view(Float32List.fromList(flat).buffer);
  }
  throw ArgumentError(
    'Unsupported input type: ${input.runtimeType}. '
    'Use TypedData, List<double>, List<int>, or a nested List.',
  );
}

/// Copies raw output bytes from [tensor] into [output].
///
/// Supports the same types as [_toBytes] for inputs.
void _copyTensorToOutput(TFLiteWebosTensor tensor, Object output) {
  if (output is Uint8List) {
    output.setRange(0, output.length, tensor.data);
    return;
  }
  if (output is Float32List) {
    final src = tensor.asFloat32List();
    for (var i = 0; i < src.length && i < output.length; i++) {
      output[i] = src[i];
    }
    return;
  }
  if (output is Int32List) {
    final src = tensor.asInt32List();
    for (var i = 0; i < src.length && i < output.length; i++) {
      output[i] = src[i];
    }
    return;
  }
  if (output is Int8List) {
    final src = tensor.asInt8List();
    for (var i = 0; i < src.length && i < output.length; i++) {
      output[i] = src[i];
    }
    return;
  }
  if (output is Int16List) {
    final src = tensor.asInt16List();
    for (var i = 0; i < src.length && i < output.length; i++) {
      output[i] = src[i];
    }
    return;
  }
  if (output is List<double>) {
    final src = tensor.asFloat32List();
    for (var i = 0; i < src.length && i < output.length; i++) {
      output[i] = src[i];
    }
    return;
  }
  if (output is List<int>) {
    final src = tensor.asInt32List();
    for (var i = 0; i < src.length && i < output.length; i++) {
      output[i] = src[i];
    }
    return;
  }
  if (output is List) {
    // Best-effort: populate a flat list with float32 values.
    final src = tensor.asFloat32List();
    for (var i = 0; i < src.length && i < output.length; i++) {
      output[i] = src[i];
    }
    return;
  }
  throw ArgumentError(
    'Unsupported output type: ${output.runtimeType}. '
    'Use TypedData or List.',
  );
}

// ---------------------------------------------------------------------------
// TFLiteWebosInterpreter
// ---------------------------------------------------------------------------

/// A TensorFlow Lite interpreter running on webOS using the platform-provided
/// runtime libraries.
///
/// The API mirrors `tflite_flutter`'s `Interpreter` class so application code
/// written for that package requires minimal changes.
///
/// ```dart
/// final interpreter = await TFLiteWebosInterpreter.fromAsset(
///   'assets/model.tflite',
///   options: TFLiteWebosInterpreterOptions(delegate: Delegate.auto),
/// );
///
/// final input  = [[1.0, 2.0, 3.0]];
/// final output = List.filled(2, 0.0).reshape([1, 2]); // or Float32List
/// interpreter.run(input, output);
/// interpreter.close();
/// ```
class TFLiteWebosInterpreter {
  final int _handle;
  bool _closed = false;

  // Cached output tensor info — fetched once on first inference and reused.
  // Invalidated whenever resizeInputTensor is called.
  List<TFLiteWebosTensorInfo>? _cachedOutputInfos;

  TFLiteWebosInterpreter._(this._handle);

  // -------------------------------------------------------------------------
  // Factories
  // -------------------------------------------------------------------------

  /// Creates an interpreter from an absolute file path on the device.
  static Future<TFLiteWebosInterpreter> fromFile(
    String modelPath, {
    TFLiteWebosInterpreterOptions? options,
  }) async {
    final opts = options ?? TFLiteWebosInterpreterOptions();
    final handle = await _channel.invokeMethod<int>('createFromFile', {
      'modelPath': modelPath,
      'delegate': _delegateIndex(opts.delegate),
      'numThreads': opts.numThreads,
    });
    if (handle == null || handle < 0) {
      throw StateError('Failed to create interpreter from file: $modelPath');
    }
    return TFLiteWebosInterpreter._(handle);
  }

  /// Creates an interpreter from a raw model byte buffer.
  static Future<TFLiteWebosInterpreter> fromBuffer(
    Uint8List modelData, {
    TFLiteWebosInterpreterOptions? options,
  }) async {
    final opts = options ?? TFLiteWebosInterpreterOptions();
    final handle = await _channel.invokeMethod<int>('createFromBuffer', {
      'modelData': modelData,
      'delegate': _delegateIndex(opts.delegate),
      'numThreads': opts.numThreads,
    });
    if (handle == null || handle < 0) {
      throw StateError('Failed to create interpreter from buffer');
    }
    return TFLiteWebosInterpreter._(handle);
  }

  /// Creates an interpreter from a Flutter asset.
  ///
  /// The asset is loaded using [rootBundle] and passed as a buffer so no
  /// temporary file is written to disk.
  static Future<TFLiteWebosInterpreter> fromAsset(
    String assetName, {
    TFLiteWebosInterpreterOptions? options,
  }) async {
    final byteData = await rootBundle.load(assetName);
    final bytes = byteData.buffer.asUint8List();
    return fromBuffer(bytes, options: options);
  }

  // -------------------------------------------------------------------------
  // Lifecycle
  // -------------------------------------------------------------------------

  /// Releases native resources. Must be called when the interpreter is no
  /// longer needed.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _channel.invokeMethod<void>('close', {'handle': _handle});
  }

  void _checkOpen() {
    if (_closed) throw StateError('Interpreter has been closed.');
  }

  // -------------------------------------------------------------------------
  // Tensor management
  // -------------------------------------------------------------------------

  /// Returns the number of input tensors.
  Future<int> getInputTensorCount() async {
    _checkOpen();
    final count = await _channel.invokeMethod<int>('getInputTensorCount', {
      'handle': _handle,
    });
    return count ?? 0;
  }

  /// Returns the number of output tensors.
  Future<int> getOutputTensorCount() async {
    _checkOpen();
    final count = await _channel.invokeMethod<int>('getOutputTensorCount', {
      'handle': _handle,
    });
    return count ?? 0;
  }

  /// Returns metadata for the input tensor at [index].
  Future<TFLiteWebosTensorInfo> getInputTensorInfo(int index) async {
    _checkOpen();
    final map = await _channel.invokeMethod<Map<Object?, Object?>>(
      'getInputTensor',
      {'handle': _handle, 'index': index},
    );
    if (map == null) throw StateError('getInputTensor returned null');
    return TFLiteWebosTensorInfo.fromMap(map);
  }

  /// Returns metadata for the output tensor at [index].
  Future<TFLiteWebosTensorInfo> getOutputTensorInfo(int index) async {
    _checkOpen();
    final map = await _channel.invokeMethod<Map<Object?, Object?>>(
      'getOutputTensor',
      {'handle': _handle, 'index': index},
    );
    if (map == null) throw StateError('getOutputTensor returned null');
    return TFLiteWebosTensorInfo.fromMap(map);
  }

  /// Resizes input tensor [index] to [newShape] and re-allocates tensors.
  Future<void> resizeInputTensor(int index, List<int> newShape) async {
    _checkOpen();
    _cachedOutputInfos = null;
    await _channel.invokeMethod<void>('resizeInputTensor', {
      'handle': _handle,
      'index': index,
      'shape': newShape,
    });
  }

  /// Explicitly re-allocates tensors. Only needed after [resizeInputTensor].
  Future<void> allocateTensors() async {
    _checkOpen();
    await _channel.invokeMethod<void>('allocateTensors', {'handle': _handle});
  }

  // -------------------------------------------------------------------------
  // Inference
  // -------------------------------------------------------------------------

  /// Runs inference with a single input and single output.
  ///
  /// [input] and [output] may be any of:
  /// - [TypedData] ([Float32List], [Int32List], [Uint8List], [Int8List], …)
  /// - [List<double>] or [List<int>]
  /// - Nested [List] (row-major, converted to float32)
  ///
  /// Output data is written back into [output] in-place.
  Future<void> run(Object input, Object output) async {
    await runForMultipleInputs([input], {0: output});
  }

  /// Runs inference with multiple inputs and outputs.
  ///
  /// [inputs] is a list indexed by tensor order.
  /// [outputs] is a map from tensor index to output container.
  /// Output data is written back into each container in [outputs].
  Future<void> runForMultipleInputs(
    List<Object> inputs,
    Map<int, Object> outputs,
  ) async {
    _checkOpen();
    if (inputs.isEmpty) {
      throw ArgumentError('inputs must not be empty');
    }
    if (outputs.isEmpty) {
      throw ArgumentError('outputs must not be empty');
    }

    // Encode inputs as List<Uint8List>.
    final encodedInputs = inputs.map(_toBytes).toList();

    final rawOutputs = await _channel.invokeMethod<List<Object?>>('run', {
      'handle': _handle,
      'inputs': encodedInputs,
    });

    if (rawOutputs == null) {
      throw StateError('Inference returned null');
    }

    // Fetch output tensor info once and cache. Shapes don't change between
    // inferences unless resizeInputTensor is called (which clears the cache).
    _cachedOutputInfos ??= await Future.wait(
      List.generate(rawOutputs.length, (i) => getOutputTensorInfo(i)),
    );

    // Copy raw bytes into each caller-provided output container.
    final outputCount = rawOutputs.length;
    for (var i = 0; i < outputCount; i++) {
      final container = outputs[i];
      if (container == null) continue;

      final rawBytes = rawOutputs[i];
      Uint8List bytes;
      if (rawBytes is Uint8List) {
        bytes = rawBytes;
      } else if (rawBytes is List<int>) {
        bytes = Uint8List.fromList(rawBytes);
      } else {
        continue;
      }

      final info = _cachedOutputInfos![i];
      final tensor = TFLiteWebosTensor(
        name: info.name,
        type: info.type,
        shape: info.shape,
        data: bytes,
      );
      _copyTensorToOutput(tensor, container);
    }
  }

  @override
  String toString() =>
      'TFLiteWebosInterpreter(handle=$_handle, closed=$_closed)';
}
