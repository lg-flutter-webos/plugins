// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:typed_data';

import 'tensor_type.dart';

export 'tensor_type.dart';

/// Metadata and raw data for a single TFLite tensor.
///
/// Mirrors the public API of `tflite_flutter`'s `Tensor` class so that
/// application code written for that package requires minimal changes.
class TFLiteWebosTensor {
  /// Name of the tensor as reported by the model.
  final String name;

  /// Element type.
  final TensorType type;

  /// Shape of the tensor (e.g. [1, 224, 224, 3]).
  final List<int> shape;

  /// Raw contents as a flat byte buffer.
  ///
  /// The interpretation depends on [type]:
  /// - float32  → 4 bytes per element, little-endian
  /// - int8/uint8 → 1 byte per element
  /// - int16/uint16 → 2 bytes per element, little-endian
  /// - int32/uint32 → 4 bytes per element, little-endian
  final Uint8List data;

  const TFLiteWebosTensor({
    required this.name,
    required this.type,
    required this.shape,
    required this.data,
  });

  /// Total number of bytes in the tensor buffer.
  int get numBytes => data.length;

  /// Number of scalar elements (product of all shape dimensions).
  int get numElements => shape.fold(1, (a, b) => a * b);

  /// Reinterprets the raw buffer as a Float32List.
  /// Only valid when [type] is [TensorType.float32].
  Float32List asFloat32List() {
    assert(
      type == TensorType.float32,
      'asFloat32List() called on a ${type.name} tensor',
    );
    // The Uint8List from MethodChannel may be a view at a non-zero offset
    // in a larger buffer. Float32List.view() requires 4-byte alignment.
    // Copy to a fresh aligned buffer first.
    final aligned = Uint8List(data.length)..setRange(0, data.length, data);
    return aligned.buffer.asFloat32List();
  }

  /// Reinterprets the raw buffer as an Int8List.
  /// Only valid when [type] is [TensorType.int8].
  Int8List asInt8List() {
    assert(
      type == TensorType.int8,
      'asInt8List() called on a ${type.name} tensor',
    );
    return data.buffer.asInt8List(data.offsetInBytes);
  }

  /// Reinterprets the raw buffer as a Uint8List.
  /// Valid when [type] is [TensorType.uint8].
  Uint8List asUint8List() => data;

  /// Reinterprets the raw buffer as an Int16List.
  /// Only valid when [type] is [TensorType.int16].
  Int16List asInt16List() {
    assert(
      type == TensorType.int16,
      'asInt16List() called on a ${type.name} tensor',
    );
    final aligned = Uint8List(data.length)..setRange(0, data.length, data);
    return aligned.buffer.asInt16List();
  }

  /// Reinterprets the raw buffer as an Int32List.
  /// Only valid when [type] is [TensorType.int32].
  Int32List asInt32List() {
    assert(
      type == TensorType.int32,
      'asInt32List() called on a ${type.name} tensor',
    );
    final aligned = Uint8List(data.length)..setRange(0, data.length, data);
    return aligned.buffer.asInt32List();
  }

  @override
  String toString() =>
      'TFLiteWebosTensor(name=$name, type=${type.name}, shape=$shape, '
      'numBytes=$numBytes)';
}

/// Metadata for a tensor returned before inference (no data yet).
class TFLiteWebosTensorInfo {
  final String name;
  final TensorType type;
  final List<int> shape;
  final int numBytes;

  const TFLiteWebosTensorInfo({
    required this.name,
    required this.type,
    required this.shape,
    required this.numBytes,
  });

  /// Number of scalar elements.
  int get numElements => shape.fold(1, (a, b) => a * b);

  /// Constructs from the Map returned by the MethodChannel.
  factory TFLiteWebosTensorInfo.fromMap(Map<Object?, Object?> map) {
    final rawShape = map['shape'] as List<Object?>? ?? [];
    return TFLiteWebosTensorInfo(
      name: (map['name'] as String?) ?? '',
      type: TensorType.fromValue(
        map['type'] is int
            ? map['type'] as int
            : (map['type'] as num?)?.toInt() ?? 0,
      ),
      shape: rawShape.map((e) => e is int ? e : (e as num).toInt()).toList(),
      numBytes: map['numBytes'] is int
          ? map['numBytes'] as int
          : (map['numBytes'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  String toString() =>
      'TFLiteWebosTensorInfo(name=$name, type=${type.name}, shape=$shape, '
      'numBytes=$numBytes)';
}
