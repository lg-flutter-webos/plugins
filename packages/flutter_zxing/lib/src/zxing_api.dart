// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

import 'dart:io' show File;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'zxing_ffi.dart';
import 'zxing_models.dart';

// ── Image helpers ─────────────────────────────────────────────────────────────

/// Decodes [imageBytes] (any format recognised by `package:image`) into an RGB
/// byte buffer and the matching [DecodeParams]. Returns null on decode failure.
({Uint8List bytes, DecodeParams params})? _decodeImageBytes(
  Uint8List imageBytes,
  DecodeParams params,
) {
  final img.Image? decoded = img.decodeImage(imageBytes);
  if (decoded == null) return null;

  // Downscale when the image is larger than params.maxSize.
  final img.Image image = _resizeToMaxSize(decoded, params.maxSize);
  final Uint8List rgbBytes = _rgbBytes(image);
  return (
    bytes: rgbBytes,
    params: params.copyWith(
      imageFormat: ImageFormat.rgb,
      width: image.width,
      height: image.height,
    ),
  );
}

/// Resizes [image] so neither side exceeds [maxSize], keeping aspect ratio.
img.Image _resizeToMaxSize(img.Image image, int maxSize) {
  if (maxSize <= 0) return image;
  if (image.width <= maxSize && image.height <= maxSize) return image;
  if (image.width > image.height) {
    return img.copyResize(image, width: maxSize);
  } else {
    return img.copyResize(image, height: maxSize);
  }
}

/// Packs [image] pixels into a tightly-packed RGB byte buffer.
Uint8List _rgbBytes(img.Image image) {
  final out = Uint8List(image.width * image.height * 3);
  int i = 0;
  for (final pixel in image) {
    out[i++] = pixel.r.toInt();
    out[i++] = pixel.g.toInt();
    out[i++] = pixel.b.toInt();
  }
  return out;
}

// ── Public API class ──────────────────────────────────────────────────────────

/// webOS barcode API — wraps ZXing-C++ via FFI.
/// Use the [zxWebOS] singleton; do not construct directly.
class ZxingWebOS {
  ZxingWebOS._();

  // ── Core FFI wrappers ───────────────────────────────────────────────────────

  /// ZXing-C++ library version (e.g. "3.1.1").
  String version() => zxVersion();

  /// Enables or disables native ZXing debug logging.
  void setLogEnabled(bool enabled) => zxSetLogEnabled(enabled);

  /// Returns a human-readable name for a [Format] constant.
  String barcodeFormatName(int format) => zxBarcodeFormatName(format);

  /// Encodes [contents] into a 1-byte-per-pixel luminance bitmap.
  /// Pixel 0 = dark module, 255 = light module.
  ///
  /// Synchronous — dispatch to a background isolate for UI-safe usage:
  /// ```dart
  /// final result = await Isolate.run(
  ///     () => zxWebOS.encodeBarcode(contents: contents, params: params));
  /// ```
  Encode encodeBarcode({
    required String contents,
    required EncodeParams params,
  }) => zxEncodeBarcode(contents: contents, params: params);

  /// Decodes a single barcode from raw image [bytes].
  /// [params.width] / [params.height] must match the image dimensions.
  ///
  /// Synchronous — dispatch to a background isolate for UI-safe usage.
  Code readBarcode(Uint8List bytes, DecodeParams params) =>
      zxReadBarcode(bytes, params);

  /// Decodes multiple barcodes from raw image [bytes].
  ///
  /// Synchronous — dispatch to a background isolate for UI-safe usage.
  Codes readBarcodes(Uint8List bytes, DecodeParams params) =>
      zxReadBarcodes(bytes, params);

  // ── Image-file / URL helpers ────────────────────────────────────────────────
  // These match the upstream flutter_zxing API surface so that code written for
  // the upstream package can be used on webOS with minimal changes.
  // Camera-based methods are intentionally omitted (webOS TV has no camera).

  /// Decodes a single barcode from the image file at [path].
  ///
  /// Any format understood by `package:image` is accepted (JPEG, PNG, BMP, …).
  /// Returns a [Code] with [Code.error] set on failure instead of throwing.
  Future<Code> readBarcodeImagePathString(String path, DecodeParams params) =>
      readBarcodeImageFile(File(path), params);

  /// Decodes multiple barcodes from the image file at [path].
  Future<Codes> readBarcodesImagePathString(String path, DecodeParams params) =>
      readBarcodesImageFile(File(path), params);

  /// Decodes a single barcode from [file].
  Future<Code> readBarcodeImageFile(File file, DecodeParams params) async {
    final Uint8List raw;
    try {
      raw = await file.readAsBytes();
    } catch (e) {
      return Code(
        error: 'Failed to read image: $e',
        source: CodeSource.localImageFile,
      );
    }
    return _readBarcodeFromRawImage(raw, params, CodeSource.localImageFile);
  }

  /// Decodes multiple barcodes from [file].
  Future<Codes> readBarcodesImageFile(File file, DecodeParams params) async {
    final Uint8List raw;
    try {
      raw = await file.readAsBytes();
    } catch (e) {
      return Codes(error: 'Failed to read image: $e');
    }
    return _readBarcodesFromRawImage(raw, params, CodeSource.localImageFile);
  }

  // ── Internal helpers ────────────────────────────────────────────────────────

  Code _readBarcodeFromRawImage(
    Uint8List imageBytes,
    DecodeParams params,
    CodeSource source,
  ) {
    final decoded = _decodeImageBytes(imageBytes, params);
    if (decoded == null) {
      return Code(error: 'Failed to decode image', source: source);
    }
    final code = zxReadBarcode(decoded.bytes, decoded.params);
    code.source = source;
    return code;
  }

  Codes _readBarcodesFromRawImage(
    Uint8List imageBytes,
    DecodeParams params,
    CodeSource source,
  ) {
    final decoded = _decodeImageBytes(imageBytes, params);
    if (decoded == null) {
      return Codes(error: 'Failed to decode image');
    }
    final codes = zxReadBarcodes(decoded.bytes, decoded.params);
    for (final c in codes.codes) {
      c.source = source;
    }
    return codes;
  }

  // ── Camera stubs ────────────────────────────────────────────────────────────

  /// Not supported — webOS TV has no user-facing camera.
  Future<void> startCameraProcessing() => throw UnsupportedError(
    'startCameraProcessing() is not supported on webOS (no camera hardware).',
  );

  /// Not supported — webOS TV has no user-facing camera.
  void stopCameraProcessing() => throw UnsupportedError(
    'stopCameraProcessing() is not supported on webOS (no camera hardware).',
  );
}

/// Singleton [ZxingWebOS] instance for use in app code.
final ZxingWebOS zxWebOS = ZxingWebOS._();
