// Copyright (c) MASIC AI
// All rights reserved.
//
// This source code is licensed under the license found in the
// LICENSE file in the root directory of this source tree.
//
// Vendored from masicai/flutter_onnxruntime into flutter_onnxruntime_webos
// so the plugin is self-contained with no external package dependency.
// All package:flutter_onnxruntime/... imports replaced with local relative imports.

import 'dart:typed_data';

import 'flutter_onnxruntime_platform_interface.dart';

/// Represents a data type in ONNX Runtime
enum OrtDataType {
  // Numeric types
  float32,
  float16,
  int32,
  int64,
  int16,
  int8,
  uint8,
  uint16,
  uint32,
  uint64,
  bool,

  // String type
  string,

  // Complex types
  complex64,
  complex128,

  // Other numeric types
  bfloat16,
}

/// OrtValue represents a tensor or other data structure used for input/output in ONNX Runtime.
///
/// This class manages memory for tensor data and provides methods for data type conversion.
class OrtValue {
  /// Unique identifier for this tensor in the native code
  final String id;

  /// Data type of this tensor
  final OrtDataType dataType;

  /// Shape of the tensor as a list of dimensions
  final List<int> shape;

  /// Private constructor
  OrtValue._({required this.id, required this.dataType, required this.shape});

  /// Creates an OrtValue from a map returned by the platform interface
  factory OrtValue.fromMap(Map<String, dynamic> map) {
    return OrtValue._(
      id: map['valueId'] as String,
      dataType: OrtDataType.values.firstWhere(
        (dt) => dt.toString() == 'OrtDataType.${map['dataType']}',
        orElse: () =>
            throw ArgumentError('Invalid data type: ${map['dataType']}'),
      ),
      shape: List<int>.from(map['shape'] ?? []),
    );
  }

  /// Creates an OrtValue from any supported list type.
  ///
  /// Supported types: Float32List, Int32List, Int64List, Uint8List,
  /// List<bool>, List<String>, and generic List<num>.
  static Future<OrtValue> fromList(dynamic data, List<int> shape) async {
    if (data is List &&
        !(data is Float32List ||
            data is Int32List ||
            data is Int64List ||
            data is Uint8List ||
            data is List<String>)) {
      data = _convertListToTypedData(data);
    }

    int expectedElements = _calculateExpectedElements(shape);
    int actualElements = _getElementCount(data);

    if (expectedElements != -1 && actualElements != expectedElements) {
      throw ArgumentError(
        'Shape/data size mismatch: data has $actualElements elements, '
        'but shape $shape requires $expectedElements elements',
      );
    }

    String sourceType;
    if (data is Float32List) {
      sourceType = 'float32';
    } else if (data is Int32List) {
      sourceType = 'int32';
    } else if (data is Int64List) {
      sourceType = 'int64';
    } else if (data is Uint8List) {
      sourceType = 'uint8';
    } else if (data is List<bool>) {
      sourceType = 'bool';
    } else if (data is List<String>) {
      sourceType = 'string';
    } else {
      throw ArgumentError('Unsupported data type: ${data.runtimeType}');
    }

    final result = await FlutterOnnxruntimePlatform.instance.createOrtValue(
      sourceType,
      data,
      shape,
    );
    return OrtValue.fromMap(result);
  }

  /// Convert this tensor to a different data type
  Future<OrtValue> to(OrtDataType targetType) async {
    final result = await FlutterOnnxruntimePlatform.instance.convertOrtValue(
      id,
      targetType.toString().split('.').last,
    );
    return OrtValue.fromMap(result);
  }

  /// Get the data from this tensor as a nested list following the shape
  Future<List<dynamic>> asList() async {
    final data = await FlutterOnnxruntimePlatform.instance.getOrtValueData(id);
    final rawData = data['data'];
    var dataList1d = (rawData is List) ? rawData : List<dynamic>.from(rawData);
    if (dataType == OrtDataType.bool &&
        dataList1d.isNotEmpty &&
        dataList1d.first is! bool) {
      dataList1d = dataList1d.map((e) => e != 0).toList();
    }
    return _reshapeList(dataList1d, shape);
  }

  /// Get the data from this tensor as a flattened 1-D list
  Future<List<dynamic>> asFlattenedList() async {
    final data = await FlutterOnnxruntimePlatform.instance.getOrtValueData(id);
    final rawData = data['data'];
    final list = (rawData is List) ? rawData : List<dynamic>.from(rawData);
    if (dataType == OrtDataType.bool &&
        list.isNotEmpty &&
        list.first is! bool) {
      return list.map((e) => e != 0).toList();
    }
    return list;
  }

  /// Release native resources associated with this tensor
  Future<void> dispose() async {
    await FlutterOnnxruntimePlatform.instance.releaseOrtValue(id);
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  static dynamic _convertListToTypedData(List data) {
    if (data.isEmpty)
      throw ArgumentError('Cannot create OrtValue from empty list');
    if (data.first is List) {
      data = _flattenNestedList(data);
      if (data.isEmpty)
        throw ArgumentError('Cannot create OrtValue from empty nested list');
    }
    final first = data.first;
    if (first is bool) return data.cast<bool>();
    if (first is String) return data.cast<String>();
    if (first is num) {
      if (first is double ||
          data.any((e) => e is double || (e is num && e % 1 != 0))) {
        return Float32List.fromList(
          data.map((e) => (e as num).toDouble()).toList(),
        );
      }
      bool needsInt64 = data.any(
        (e) => (e as num).toInt() > 2147483647 || (e).toInt() < -2147483648,
      );
      return needsInt64
          ? Int64List.fromList(data.map((e) => (e as num).toInt()).toList())
          : Int32List.fromList(data.map((e) => (e as num).toInt()).toList());
    }
    throw ArgumentError('Unsupported element type: ${first.runtimeType}');
  }

  static List _flattenNestedList(List nestedList) {
    final result = [];
    for (var item in nestedList) {
      if (item is List) {
        result.addAll(_flattenNestedList(item));
      } else {
        result.add(item);
      }
    }
    return result;
  }

  static int _calculateExpectedElements(List<int> shape) {
    if (shape.any((dim) => dim < 0)) {
      throw ArgumentError('Shape contains negative dimension: $shape');
    }
    return shape.fold(1, (product, dim) => product * dim);
  }

  static int _getElementCount(dynamic data) {
    if (data is Float32List ||
        data is Int32List ||
        data is Int64List ||
        data is Uint8List ||
        data is List) {
      return data.length;
    }
    throw ArgumentError(
      'Cannot determine element count for type: ${data.runtimeType}',
    );
  }

  static List _reshapeList(List<dynamic> data, List<int> shape) {
    if (shape.isEmpty || shape.length == 1) return data;
    int expectedElements = _calculateExpectedElements(shape);
    if (data.length != expectedElements) {
      throw ArgumentError(
        'Shape/data size mismatch: data has ${data.length} elements, '
        'but shape $shape requires $expectedElements elements',
      );
    }
    return _buildNestedList(data, shape, 0);
  }

  static List _buildNestedList(
    List<dynamic> flatData,
    List<int> dimensions,
    int offset,
  ) {
    if (dimensions.length == 1)
      return flatData.sublist(offset, offset + dimensions[0]);
    final dimSize = dimensions[0];
    final remainingDims = dimensions.sublist(1);
    final subArraySize = remainingDims.fold(1, (product, dim) => product * dim);
    final result = [];
    for (int i = 0; i < dimSize; i++) {
      result.add(
        _buildNestedList(flatData, remainingDims, offset + i * subArraySize),
      );
    }
    return result;
  }
}
