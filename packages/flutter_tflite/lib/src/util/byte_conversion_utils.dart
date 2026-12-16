// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:flutter_tflite_webos/tflite_flutter.dart';

import 'list_shape_extension.dart';

class ByteConversionError extends ArgumentError {
  ByteConversionError({required this.input, required this.tensorType})
    : super(
        'The input element is ${input.runtimeType} while tensor data type is $tensorType',
      );

  final Object input;
  final TensorType tensorType;
}

class ByteConversionUtils {
  static Uint8List convertObjectToBytes(Object o, TensorType tensorType) {
    if (o is Uint8List) return o;
    if (o is ByteBuffer) return o.asUint8List();
    List<int> bytes = <int>[];
    if (o is List) {
      for (var e in o) bytes.addAll(convertObjectToBytes(e, tensorType));
    } else {
      return _convertElementToBytes(o, tensorType);
    }
    return Uint8List.fromList(bytes);
  }

  static Uint8List _convertElementToBytes(Object o, TensorType tensorType) {
    if (tensorType.value == TfLiteType.kTfLiteFloat32) {
      if (o is num) {
        var bdata = ByteData.view(Uint8List(4).buffer);
        bdata.setFloat32(0, o.toDouble(), Endian.little);
        return bdata.buffer.asUint8List();
      }
      throw ByteConversionError(input: o, tensorType: tensorType);
    }
    if (tensorType.value == TfLiteType.kTfLiteUInt8) {
      if (o is int) {
        var bdata = ByteData.view(Uint8List(1).buffer);
        bdata.setUint8(0, o);
        return bdata.buffer.asUint8List();
      }
      throw ByteConversionError(input: o, tensorType: tensorType);
    }
    if (tensorType.value == TfLiteType.kTfLiteInt32) {
      if (o is int) {
        var bdata = ByteData.view(Uint8List(4).buffer);
        bdata.setInt32(0, o, Endian.little);
        return bdata.buffer.asUint8List();
      }
      throw ByteConversionError(input: o, tensorType: tensorType);
    }
    if (tensorType.value == TfLiteType.kTfLiteInt64) {
      if (o is int) {
        var bdata = ByteData.view(Uint8List(8).buffer);
        bdata.setInt64(0, o, Endian.big);
        return bdata.buffer.asUint8List();
      }
      throw ByteConversionError(input: o, tensorType: tensorType);
    }
    if (tensorType.value == TfLiteType.kTfLiteInt16) {
      if (o is int) {
        var bdata = ByteData.view(Uint8List(2).buffer);
        bdata.setInt16(0, o, Endian.little);
        return bdata.buffer.asUint8List();
      }
      throw ByteConversionError(input: o, tensorType: tensorType);
    }
    if (tensorType.value == TfLiteType.kTfLiteFloat16) {
      if (o is num) return floatToFloat16Bytes(o.toDouble());
      throw ByteConversionError(input: o, tensorType: tensorType);
    }
    if (tensorType.value == TfLiteType.kTfLiteInt8) {
      if (o is int) {
        var bdata = ByteData.view(Uint8List(1).buffer);
        bdata.setInt8(0, o);
        return bdata.buffer.asUint8List();
      }
      throw ByteConversionError(input: o, tensorType: tensorType);
    }
    throw ArgumentError(
      'The input data tfliteType ${o.runtimeType} is unsupported',
    );
  }

  static List<String> decodeTFStrings(Uint8List bytes) {
    List<String> decoded = [];
    int num = ByteData.view(bytes.sublist(0, sizeOf<Int32>()).buffer)
        .getInt32(0, Endian.little);
    for (int s = 0; s < num; s++) {
      int start = ByteData.view(
        bytes
            .sublist((1 + s) * sizeOf<Int32>(), (2 + s) * sizeOf<Int32>())
            .buffer,
      ).getInt32(0, Endian.little);
      int end = ByteData.view(
        bytes
            .sublist((2 + s) * sizeOf<Int32>(), (3 + s) * sizeOf<Int32>())
            .buffer,
      ).getInt32(0, Endian.little);
      decoded.add(utf8.decode(bytes.sublist(start, end)));
    }
    return decoded;
  }

  static Object convertBytesToObject(
    Uint8List bytes,
    TensorType tensorType,
    List<int> shape,
  ) {
    List<dynamic> list = [];
    if (tensorType.value == TfLiteType.kTfLiteInt32) {
      for (var i = 0; i < bytes.length; i += 4)
        list.add(ByteData.view(bytes.buffer).getInt32(i, Endian.little));
      return list.reshape<int>(shape);
    } else if (tensorType.value == TfLiteType.kTfLiteFloat32) {
      for (var i = 0; i < bytes.length; i += 4)
        list.add(ByteData.view(bytes.buffer).getFloat32(i, Endian.little));
      return list.reshape<double>(shape);
    } else if (tensorType.value == TfLiteType.kTfLiteInt16) {
      for (var i = 0; i < bytes.length; i += 2)
        list.add(ByteData.view(bytes.buffer).getInt16(i, Endian.little));
      return list.reshape<int>(shape);
    } else if (tensorType.value == TfLiteType.kTfLiteFloat16) {
      for (var i = 0; i < bytes.length; i += 2)
        list.add(
          _float16ToFloat32(
            ByteData.view(bytes.buffer).getUint16(i, Endian.little),
          ),
        );
      return list.reshape<double>(shape);
    } else if (tensorType.value == TfLiteType.kTfLiteInt8) {
      for (var i = 0; i < bytes.length; i++)
        list.add(ByteData.view(bytes.buffer).getInt8(i));
      return list.reshape<int>(shape);
    } else if (tensorType.value == TfLiteType.kTfLiteUInt8) {
      for (var i = 0; i < bytes.length; i++)
        list.add(ByteData.view(bytes.buffer).getUint8(i));
      return list.reshape<int>(shape);
    } else if (tensorType.value == TfLiteType.kTfLiteInt64) {
      for (var i = 0; i < bytes.length; i += 8)
        list.add(ByteData.view(bytes.buffer).getInt64(i));
      return list.reshape<int>(shape);
    } else if (tensorType.value == TfLiteType.kTfLiteString) {
      list.add(decodeTFStrings(bytes));
      return list;
    }
    throw UnsupportedError('$tensorType is not Supported.');
  }

  static Uint8List floatToFloat16Bytes(double value) {
    final ByteData bd = ByteData(2)
      ..setUint16(0, _float32ToFloat16(value), Endian.little);
    return Uint8List.fromList(bd.buffer.asUint8List());
  }

  static int _float32ToFloat16(double value) {
    final Float32List f32 = Float32List(1);
    final Uint32List i32 = f32.buffer.asUint32List();
    f32[0] = value;
    int f = i32[0];
    int sign = (f >> 16) & 0x8000;
    int exp = (f >> 23) & 0xFF;
    int man = f & 0x007FFFFF;
    if (exp == 0) return sign;
    if (exp == 255) return sign | 0x7C00;
    exp = exp - 127 + 15;
    if (exp >= 31) return sign | 0x7C00;
    if (exp <= 0) return sign;
    return sign | (exp << 10) | ((man >> 13) + ((man >> 12) & 1));
  }

  static double _float16ToFloat32(int value) {
    final Float32List f32 = Float32List(1);
    final Uint32List i32 = f32.buffer.asUint32List();
    int sign = (value & 0x8000) << 16;
    int exp = (value & 0x7C00) >> 10;
    int man = (value & 0x03FF) << 13;
    if (exp == 0) {
      if (man == 0) return sign == 0 ? 0.0 : -0.0;
      while ((man & 0x00800000) == 0) {
        man <<= 1;
        exp -= 1;
      }
      exp += 1;
    } else if (exp == 31) {
      return man == 0
          ? (sign == 0 ? double.infinity : double.negativeInfinity)
          : double.nan;
    }
    exp = exp - 15 + 127;
    i32[0] = sign | (exp << 23) | man;
    return f32[0];
  }
}
