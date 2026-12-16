// Copyright 2023 The TensorFlow Authors. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

class QuantizationParams {
  final double _scale;
  final int _zeroPoint;

  QuantizationParams(this._scale, this._zeroPoint);

  double get scale => _scale;
  int get zeroPoint => _zeroPoint;

  @override
  String toString() =>
      'QuantizationParams{_scale: $_scale, _zeroPoint: $_zeroPoint}';
}
