// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// zxing_models.dart — Dart data models for the ZXing FFI API.
// Mirrors upstream flutter_zxing models; no dependency on the camera package.

import 'dart:typed_data';

// ── Barcode formats ────────────────────────────────────────────────────────

/// Bitmask constants for barcode symbologies (match upstream flutter_zxing).
abstract class Format {
  static const int none = 0;
  static const int aztec = 1 << 0;
  static const int codabar = 1 << 1;
  static const int code39 = 1 << 2;
  static const int code93 = 1 << 3;
  static const int code128 = 1 << 4;
  static const int dataBar = 1 << 5;
  static const int dataBarExpanded = 1 << 6;
  static const int dataMatrix = 1 << 7;
  static const int ean8 = 1 << 8;
  static const int ean13 = 1 << 9;
  static const int itf = 1 << 10;
  static const int maxiCode = 1 << 11;
  static const int pdf417 = 1 << 12;
  static const int qrCode = 1 << 13;
  static const int upca = 1 << 14;
  static const int upce = 1 << 15;
  static const int microQRCode = 1 << 16;
  static const int rmqrCode = 1 << 17;
  static const int dxFilmEdge = 1 << 18;
  static const int dataBarLimited = 1 << 19;
  static const int telepen = 1 << 20;
  static const int microPdf417 = 1 << 21;

  static const int linearCodes =
      codabar |
      code39 |
      code93 |
      code128 |
      ean8 |
      ean13 |
      itf |
      dataBar |
      dataBarExpanded |
      dataBarLimited |
      dxFilmEdge |
      telepen |
      upca |
      upce;

  static const int matrixCodes =
      aztec |
      dataMatrix |
      maxiCode |
      pdf417 |
      microPdf417 |
      qrCode |
      microQRCode |
      rmqrCode;

  static const int any = linearCodes | matrixCodes;
}

// ── Image formats ──────────────────────────────────────────────────────────

/// Pixel layout constants — must match ZXing::ImageFormat exactly.
/// High byte = pixel stride; remaining bytes = R/G/B channel offsets.
abstract class ImageFormat {
  static const int none = 0;
  static const int lum = 0x01000000; // 8-bit grayscale, 1 byte/pixel
  static const int lumA = 0x02000000; // grayscale + alpha, 2 bytes/pixel
  static const int rgb = 0x03000102; // 24-bit RGB
  static const int rgba = 0x04000102; // 32-bit RGBA
}

// ── ECC level ──────────────────────────────────────────────────────────────

/// Error correction level for QR Code, Aztec, and PDF417.
enum EccLevel { low, medium, quartile, high }

extension EccLevelExtension on EccLevel {
  static const Map<EccLevel, int> _valuesMap = {
    EccLevel.low: 2,
    EccLevel.medium: 4,
    EccLevel.quartile: 6,
    EccLevel.high: 8,
  };
  int get value => _valuesMap[this] ?? 0;
}

// ── DecodeParams ───────────────────────────────────────────────────────────

/// Parameters for decoding a barcode from image bytes.
///
/// Note: [maxSize] and [isMultiScan] are retained for API compatibility with
/// upstream flutter_zxing but are not forwarded to the C decoder.
class DecodeParams {
  DecodeParams({
    this.imageFormat = ImageFormat.lum,
    this.format = Format.any,
    this.width = 0,
    this.height = 0,
    this.cropLeft = 0,
    this.cropTop = 0,
    this.cropWidth = 0,
    this.cropHeight = 0,
    this.tryHarder = false,
    this.tryRotate = true,
    this.tryInverted = false,
    this.tryDownscale = false,
    this.maxNumberOfSymbols = 10,
    this.maxSize = 768,
    this.isMultiScan = false,
  });

  int imageFormat;
  int format;
  int width;
  int height;
  int cropLeft;
  int cropTop;
  int cropWidth;
  int cropHeight;
  bool tryHarder;
  bool tryRotate;
  bool tryInverted;
  bool tryDownscale;
  int maxNumberOfSymbols;
  int maxSize; // not forwarded to C decoder
  bool isMultiScan; // not forwarded to C decoder

  DecodeParams copyWith({
    int? imageFormat,
    int? format,
    int? width,
    int? height,
    int? cropLeft,
    int? cropTop,
    int? cropWidth,
    int? cropHeight,
    bool? tryHarder,
    bool? tryRotate,
    bool? tryInverted,
    bool? tryDownscale,
    int? maxNumberOfSymbols,
    int? maxSize,
    bool? isMultiScan,
  }) => DecodeParams(
    imageFormat: imageFormat ?? this.imageFormat,
    format: format ?? this.format,
    width: width ?? this.width,
    height: height ?? this.height,
    cropLeft: cropLeft ?? this.cropLeft,
    cropTop: cropTop ?? this.cropTop,
    cropWidth: cropWidth ?? this.cropWidth,
    cropHeight: cropHeight ?? this.cropHeight,
    tryHarder: tryHarder ?? this.tryHarder,
    tryRotate: tryRotate ?? this.tryRotate,
    tryInverted: tryInverted ?? this.tryInverted,
    tryDownscale: tryDownscale ?? this.tryDownscale,
    maxNumberOfSymbols: maxNumberOfSymbols ?? this.maxNumberOfSymbols,
    maxSize: maxSize ?? this.maxSize,
    isMultiScan: isMultiScan ?? this.isMultiScan,
  );
}

// ── EncodeParams ───────────────────────────────────────────────────────────

/// Parameters for encoding a barcode bitmap.
class EncodeParams {
  EncodeParams({
    this.format = Format.qrCode,
    this.width = 100,
    this.height = 100,
    this.margin = 0,
    this.eccLevel = EccLevel.low,
  });

  int format;
  int width;
  int height;
  int margin;
  EccLevel eccLevel;
}

// ── Code ───────────────────────────────────────────────────────────────────

/// Source of a decoded barcode.
enum CodeSource { camera, localImageFile, remoteImageFile, byteStream }

/// Position of a barcode within the image.
class Position {
  const Position({
    required this.imageWidth,
    required this.imageHeight,
    required this.topLeftX,
    required this.topLeftY,
    required this.topRightX,
    required this.topRightY,
    required this.bottomLeftX,
    required this.bottomLeftY,
    required this.bottomRightX,
    required this.bottomRightY,
  });

  final int imageWidth;
  final int imageHeight;
  final int topLeftX;
  final int topLeftY;
  final int topRightX;
  final int topRightY;
  final int bottomLeftX;
  final int bottomLeftY;
  final int bottomRightX;
  final int bottomRightY;
}

/// Result of decoding a single barcode.
class Code {
  Code({
    this.text,
    this.isValid = false,
    this.error,
    this.rawBytes,
    this.format,
    this.position,
    this.isInverted = false,
    this.isMirrored = false,
    this.duration = 0,
    this.imageBytes,
    this.imageWidth,
    this.imageHeight,
    this.source,
  });

  String? text;
  bool isValid;
  String? error;
  Uint8List? rawBytes;
  int? format;
  Position? position;
  bool isInverted;
  bool isMirrored;
  int duration;
  Uint8List? imageBytes;
  int? imageWidth;
  int? imageHeight;
  CodeSource? source;

  @override
  String toString() =>
      'Code(isValid: $isValid, text: $text, format: $format, '
      'error: $error, source: $source)';
}

/// Result of decoding multiple barcodes from one image.
class Codes {
  Codes({this.codes = const [], this.duration = 0, String? error})
    : _error = error;

  final List<Code> codes;
  final int duration;

  /// A scan-level failure (e.g. unreadable file or failed download).
  /// Kept separate from [codes] so that "nothing found" stays distinguishable
  /// from "nothing could be scanned". Matches upstream flutter_zxing behaviour.
  final String? _error;

  /// Returns the scan-level error, or the first per-code error, or null.
  String? get error {
    if (_error != null) return _error;
    for (final code in codes) {
      if (code.error != null) return code.error;
    }
    return null;
  }
}

// ── Encode ─────────────────────────────────────────────────────────────────

/// Result of encoding a barcode to a bitmap.
class Encode {
  Encode(
    this.isValid,
    this.format,
    this.text,
    this.data,
    this.length,
    this.error, {
    this.width,
    this.height,
  });

  bool isValid;
  int? format;
  String? text;
  Uint8List? data;
  int? length;
  String? error;
  int? width;
  int? height;

  @override
  String toString() =>
      'Encode(isValid: $isValid, format: $format, '
      'width: $width, height: $height, error: $error)';
}
