// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

/// TFLite element type — mirrors TfLiteType from the C API.
///
/// Integer values match TfLiteType exactly so that the C++ plugin can pass
/// the raw int over MethodChannel without a separate mapping table.
enum TensorType {
  noType(0),
  float32(1),
  int32(2),
  uint8(3),
  int64(4),
  string(5),
  boolean(6),
  int16(7),
  complex64(8),
  int8(9),
  float16(10),
  float64(11),
  complex128(12),
  uint64(13),
  resource(14),
  variant(15),
  uint32(16),
  uint16(17),
  int4(18);

  const TensorType(this.value);

  /// The raw TfLiteType integer value.
  final int value;

  /// Looks up a [TensorType] by its raw [value]; returns [TensorType.noType]
  /// for unknown values.
  static TensorType fromValue(int value) {
    for (final t in TensorType.values) {
      if (t.value == value) return t;
    }
    return TensorType.noType;
  }
}
