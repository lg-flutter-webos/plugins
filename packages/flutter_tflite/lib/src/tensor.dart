// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:quiver/check.dart';
import 'package:flutter_tflite_webos/src/bindings/bindings.dart';
import 'package:flutter_tflite_webos/src/bindings/tensorflow_lite_bindings_generated.dart';
import 'package:flutter_tflite_webos/src/util/byte_conversion_utils.dart';
import 'package:flutter/foundation.dart';

import 'ffi/helper.dart';
import 'quanitzation_params.dart';
import 'util/list_shape_extension.dart';

export 'bindings/tensorflow_lite_bindings_generated.dart' show TfLiteType;

class Tensor {
  final Pointer<TfLiteTensor> _tensor;

  Tensor(this._tensor) {
    ArgumentError.checkNotNull(_tensor);
  }

  String get name =>
      tfliteBinding.TfLiteTensorName(_tensor).cast<Utf8>().toDartString();
  TensorType get type =>
      TensorType.fromValue(tfliteBinding.TfLiteTensorType(_tensor));
  List<int> get shape => List.generate(
    tfliteBinding.TfLiteTensorNumDims(_tensor),
    (i) => tfliteBinding.TfLiteTensorDim(_tensor, i),
  );

  Uint8List get data {
    final d = cast<Uint8>(tfliteBinding.TfLiteTensorData(_tensor));
    return d
        .asTypedList(tfliteBinding.TfLiteTensorByteSize(_tensor))
        .asUnmodifiableView();
  }

  QuantizationParams get params {
    final ref = tfliteBinding.TfLiteTensorQuantizationParams(_tensor);
    return QuantizationParams(ref.scale, ref.zero_point);
  }

  set data(Uint8List bytes) {
    final size = tfliteBinding.TfLiteTensorByteSize(_tensor);
    checkArgument(size == bytes.length);
    final d = cast<Uint8>(tfliteBinding.TfLiteTensorData(_tensor));
    checkState(isNotNull(d), message: 'Tensor data is null.');
    d.asTypedList(size).setRange(0, size, bytes);
  }

  int numDimensions() => tfliteBinding.TfLiteTensorNumDims(_tensor);
  int numBytes() => tfliteBinding.TfLiteTensorByteSize(_tensor);
  int numElements() => computeNumElements(shape);

  static int computeNumElements(List<int> shape) {
    int n = 1;
    for (var d in shape) n *= d;
    return n;
  }

  static List<int> computeShapeOf(Object o) {
    int size = computeNumDimensions(o);
    List<int> dims = List.filled(size, 0);
    fillShape(o, 0, dims);
    return dims;
  }

  static int computeNumDimensions(Object? o) {
    if (o == null || o is! List) return 0;
    if (o.isEmpty) throw ArgumentError('Array lengths cannot be 0.');
    return 1 + computeNumDimensions(o.elementAt(0));
  }

  static void fillShape(Object o, int dim, List<int>? shape) {
    if (shape == null || dim == shape.length) return;
    final len = (o as List).length;
    if (shape[dim] == 0) {
      shape[dim] = len;
    } else if (shape[dim] != len) {
      throw ArgumentError(
        'Mismatched lengths ${shape[dim]} and $len in dimension $dim',
      );
    }
    for (var i = 0; i < len; i++) fillShape(o.elementAt(0), dim + 1, shape);
  }

  static int dataTypeOf(Object o) {
    while (o is List) o = o.elementAt(0);
    if (o is double) return TfLiteType.kTfLiteFloat32;
    if (o is int) return TfLiteType.kTfLiteInt32;
    if (o is String) return TfLiteType.kTfLiteString;
    if (o is bool) return TfLiteType.kTfLiteBool;
    throw ArgumentError(
      'DataType error: cannot resolve DataType of ${o.runtimeType}',
    );
  }

  void setTo(Object src) {
    Uint8List bytes = ByteConversionUtils.convertObjectToBytes(src, type);
    final ptr = calloc<Uint8>(bytes.length);
    checkState(isNotNull(ptr), message: 'unallocated');
    ptr.asTypedList(bytes.length).setRange(0, bytes.length, bytes);
    try {
      checkState(
        tfliteBinding.TfLiteTensorCopyFromBuffer(
              _tensor,
              ptr.cast(),
              bytes.length,
            ) ==
            TfLiteStatus.kTfLiteOk,
      );
    } finally {
      calloc.free(ptr);
    }
  }

  Object copyTo(Object dst) {
    int size = tfliteBinding.TfLiteTensorByteSize(_tensor);
    final ptr = calloc<Uint8>(size);
    checkState(isNotNull(ptr), message: 'unallocated');
    checkState(
      tfliteBinding.TfLiteTensorCopyToBuffer(_tensor, ptr.cast(), size) ==
          TfLiteStatus.kTfLiteOk,
    );
    final bytes = ptr.asTypedList(size).sublist(0);
    data = bytes;
    late Object obj;
    if (dst is Uint8List) {
      obj = bytes;
    } else if (dst is ByteBuffer) {
      ByteData bdata = dst.asByteData();
      for (int i = 0; i < bdata.lengthInBytes; i++) bdata.setUint8(i, bytes[i]);
      obj = bdata.buffer;
    } else {
      obj = ByteConversionUtils.convertBytesToObject(bytes, type, shape);
    }
    calloc.free(ptr);
    if (obj is List && dst is List)
      _duplicateList(obj, dst);
    else
      dst = obj;
    return obj;
  }

  void _duplicateList(List obj, List dst) {
    if (!listEquals(obj.shape, dst.shape)) {
      throw ArgumentError(
        'Output object shape mismatch: got ${obj.shape} expected ${dst.shape}',
      );
    }
    for (var i = 0; i < obj.length; i++) dst[i] = obj[i];
  }

  List<int>? getInputShapeIfDifferent(Object? input) {
    if (input == null || input is ByteBuffer || input is Uint8List) return null;
    final s = computeShapeOf(input);
    return listEquals(s, shape) ? null : s;
  }

  @override
  String toString() =>
      'Tensor{name: $name, type: $type, shape: $shape, bytes: ${numBytes()}}';
}

enum TensorType {
  noType(TfLiteType.kTfLiteNoType),
  float32(TfLiteType.kTfLiteFloat32),
  int32(TfLiteType.kTfLiteInt32),
  uint8(TfLiteType.kTfLiteUInt8),
  int64(TfLiteType.kTfLiteInt64),
  string(TfLiteType.kTfLiteString),
  boolean(TfLiteType.kTfLiteBool),
  int16(TfLiteType.kTfLiteInt16),
  complex64(TfLiteType.kTfLiteComplex64),
  int8(TfLiteType.kTfLiteInt8),
  float16(TfLiteType.kTfLiteFloat16),
  float64(TfLiteType.kTfLiteFloat64),
  complex128(TfLiteType.kTfLiteComplex128),
  uint64(TfLiteType.kTfLiteUInt64),
  resource(TfLiteType.kTfLiteResource),
  variant(TfLiteType.kTfLiteVariant),
  uint32(TfLiteType.kTfLiteUInt32),
  uint16(TfLiteType.kTfLiteUInt16),
  int4(TfLiteType.kTfLiteInt4);

  const TensorType(this.value);

  static TensorType fromValue(int v) {
    switch (v) {
      case TfLiteType.kTfLiteFloat32:
        return float32;
      case TfLiteType.kTfLiteInt32:
        return int32;
      case TfLiteType.kTfLiteUInt8:
        return uint8;
      case TfLiteType.kTfLiteInt64:
        return int64;
      case TfLiteType.kTfLiteString:
        return string;
      case TfLiteType.kTfLiteBool:
        return boolean;
      case TfLiteType.kTfLiteInt16:
        return int16;
      case TfLiteType.kTfLiteComplex64:
        return complex64;
      case TfLiteType.kTfLiteInt8:
        return int8;
      case TfLiteType.kTfLiteFloat16:
        return float16;
      case TfLiteType.kTfLiteFloat64:
        return float64;
      case TfLiteType.kTfLiteComplex128:
        return complex128;
      case TfLiteType.kTfLiteUInt64:
        return uint64;
      case TfLiteType.kTfLiteResource:
        return resource;
      case TfLiteType.kTfLiteVariant:
        return variant;
      case TfLiteType.kTfLiteUInt32:
        return uint32;
      case TfLiteType.kTfLiteUInt16:
        return uint16;
      case TfLiteType.kTfLiteInt4:
        return int4;
      default:
        return noType;
    }
  }

  final int value;

  @override
  String toString() => name;
}
