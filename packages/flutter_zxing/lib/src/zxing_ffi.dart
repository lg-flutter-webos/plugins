// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// zxing_ffi.dart — FFI bindings and barcode API implementation.
// No dependency on the upstream flutter_zxing package.

import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'zxing_generated_bindings.dart';
import 'zxing_models.dart';

/// Singleton libflutter_zxing.so handle.
/// webOS reports operatingSystem as "android" — do NOT use Platform.isLinux.
final ffi.DynamicLibrary _zxingLib = _loadLib();

ffi.DynamicLibrary _loadLib() {
  final bundlePath = Platform.environment['FLUTTER_BUNDLE_PATH'] ?? '';

  // Pre-load libatomic.so.1 by absolute path.
  // libflutter_zxing.so needs __atomic_fetch_add_4 from libatomic, but
  // /usr/lib is not in LD_LIBRARY_PATH on webOS.  Opening it first makes
  // its symbols available before libflutter_zxing.so is loaded.
  try {
    ffi.DynamicLibrary.open('/usr/lib/libatomic.so.1');
  } catch (e) {}

  // Verify ImageFormat.lum == 0x01000000 (ZXing::ImageFormat::Lum).
  // pixStride = high byte; if 0, ZXing sees an empty image and decode always fails.
  final _pxStride = (ImageFormat.lum >> 24) & 0xFF;

  // 1. Bundle path (most reliable on webOS).
  if (bundlePath.isNotEmpty) {
    final path = '$bundlePath/lib/libflutter_zxing.so';
    try {
      final lib = ffi.DynamicLibrary.open(path);
      return lib;
    } catch (e) {}
  }

  // 2. Bare name — relies on rpath baked into the .so.
  try {
    final lib = ffi.DynamicLibrary.open('libflutter_zxing.so');
    return lib;
  } catch (e) {
    rethrow;
  }
}

/// FFI binding object.
final GeneratedBindings _bindings = GeneratedBindings(_zxingLib);

// ── Owned-pointer helpers ─────────────────────────────────────────────────────
// The C API returns owned pointers that Dart must free with malloc.free.

Uint8List? _copyBytes(ffi.Pointer<ffi.Uint8> ptr, int length) {
  if (ptr == ffi.nullptr || length <= 0) return null;
  final out = Uint8List.fromList(ptr.asTypedList(length));
  malloc.free(ptr);
  return out;
}

String? _copyString(ffi.Pointer<ffi.Char> ptr) {
  if (ptr == ffi.nullptr) return null;
  final out = ptr.cast<Utf8>().toDartString();
  malloc.free(ptr);
  return out;
}

Position _posFromFFI(Pos p) => Position(
  imageWidth: p.imageWidth,
  imageHeight: p.imageHeight,
  topLeftX: p.topLeftX,
  topLeftY: p.topLeftY,
  topRightX: p.topRightX,
  topRightY: p.topRightY,
  bottomLeftX: p.bottomLeftX,
  bottomLeftY: p.bottomLeftY,
  bottomRightX: p.bottomRightX,
  bottomRightY: p.bottomRightY,
);

Code _codeFromFFI(CodeResult r) => Code(
  text: _copyString(r.text),
  isValid: r.isValid,
  error: _copyString(r.error),
  rawBytes: _copyBytes(r.bytes, r.length),
  format: r.format,
  position: _posFromFFI(r.pos),
  isInverted: r.isInverted,
  isMirrored: r.isMirrored,
  duration: r.duration,
  imageBytes: _copyBytes(r.imageBytes, r.imageLength),
  imageWidth: r.imageWidth,
  imageHeight: r.imageHeight,
);

// ── Public API ────────────────────────────────────────────────────────────────

/// ZXing-C++ library version string.
String zxVersion() {
  final v = _bindings.version().cast<Utf8>().toDartString();
  return v;
}

/// Enables or disables native ZXing debug logging.
void zxSetLogEnabled(bool enabled) {
  _bindings.setLogEnabled(enabled);
}

/// Human-readable name for a barcode format integer.
String zxBarcodeFormatName(int format) {
  const names = <int, String>{
    Format.none: 'None',
    Format.aztec: 'Aztec',
    Format.codabar: 'CodaBar',
    Format.code39: 'Code39',
    Format.code93: 'Code93',
    Format.code128: 'Code128',
    Format.dataBar: 'GS1 DataBar',
    Format.dataBarExpanded: 'GS1 DataBar Expanded',
    Format.dataMatrix: 'DataMatrix',
    Format.ean8: 'EAN8',
    Format.ean13: 'EAN13',
    Format.itf: 'ITF',
    Format.maxiCode: 'MaxiCode',
    Format.pdf417: 'PDF417',
    Format.qrCode: 'QR Code',
    Format.upca: 'UPCA',
    Format.upce: 'UPCE',
    Format.microQRCode: 'Micro QR Code',
    Format.rmqrCode: 'Rectangular Micro QR Code',
    Format.dxFilmEdge: 'DX Film Edge',
    Format.dataBarLimited: 'DataBarLimited',
    Format.telepen: 'Telepen',
    Format.microPdf417: 'MicroPDF417',
    Format.linearCodes: 'OneD',
    Format.matrixCodes: 'TwoD',
    Format.any: 'Any',
  };
  return names[format] ?? 'Unknown ($format)';
}

/// Encodes [contents] into a barcode bitmap.
Encode zxEncodeBarcode({
  required String contents,
  required EncodeParams params,
}) {
  final contentsPtr = contents.toNativeUtf8().cast<ffi.Char>();
  final nativeParams = calloc<EncodeBarcodeParams>();
  nativeParams.ref.contents = contentsPtr;
  nativeParams.ref.width = params.width;
  nativeParams.ref.height = params.height;
  nativeParams.ref.format = params.format;
  nativeParams.ref.margin = params.margin;
  nativeParams.ref.eccLevel = params.eccLevel.value;

  // C destructor frees nativeParams (and contentsPtr) before returning.
  final result = _bindings.encodeBarcode(nativeParams);
  // Copy owned pointers immediately — avoids double-free if we logged them twice.
  final encData = _copyBytes(result.data, result.length);
  final encError = _copyString(result.error);

  return Encode(
    result.isValid,
    result.format,
    contents,
    encData,
    result.length,
    encError,
    width: result.width,
    height: result.height,
  );
}

/// Decodes a single barcode from raw [bytes].
Code zxReadBarcode(Uint8List bytes, DecodeParams params) {
  // Log imgFmt in hex — ZXing::ImageFormat::Lum = 0x01000000 (pixStride=1).
  // If pixStride=0, ZXing sees an empty image and decode will always fail.
  final imgFmtHex = '0x${params.imageFormat.toRadixString(16).padLeft(8, '0')}';
  final pixStride = (params.imageFormat >> 24) & 0xFF;
  if (params.imageFormat != ImageFormat.none && pixStride == 0) {}

  final nativeBytes = calloc<ffi.Uint8>(bytes.length);
  nativeBytes.asTypedList(bytes.length).setAll(0, bytes);

  final nativeParams = calloc<DecodeBarcodeParams>();
  nativeParams.ref.bytes = nativeBytes;
  nativeParams.ref.length = bytes.length;
  nativeParams.ref.imageFormat = params.imageFormat;
  nativeParams.ref.format = params.format;
  nativeParams.ref.width = params.width;
  nativeParams.ref.height = params.height;
  nativeParams.ref.cropLeft = params.cropLeft;
  nativeParams.ref.cropTop = params.cropTop;
  nativeParams.ref.cropWidth = params.cropWidth;
  nativeParams.ref.cropHeight = params.cropHeight;
  nativeParams.ref.tryHarder = params.tryHarder;
  nativeParams.ref.tryRotate = params.tryRotate;
  nativeParams.ref.tryInvert = params.tryInverted;
  nativeParams.ref.tryDownscale = params.tryDownscale;
  nativeParams.ref.maxNumberOfSymbols = params.maxNumberOfSymbols;

  // C destructor frees nativeParams (and nativeBytes) before returning.
  final result = _bindings.readBarcode(nativeParams);
  final code = _codeFromFFI(result); // frees owned result pointers
  code.source = CodeSource.byteStream;
  return code;
}

/// Decodes multiple barcodes from raw [bytes].
Codes zxReadBarcodes(Uint8List bytes, DecodeParams params) {
  final imgFmtHex = '0x${params.imageFormat.toRadixString(16).padLeft(8, '0')}';
  final pixStride = (params.imageFormat >> 24) & 0xFF;
  if (params.imageFormat != ImageFormat.none && pixStride == 0) {}

  final nativeBytes = calloc<ffi.Uint8>(bytes.length);
  nativeBytes.asTypedList(bytes.length).setAll(0, bytes);

  final nativeParams = calloc<DecodeBarcodeParams>();
  nativeParams.ref.bytes = nativeBytes;
  nativeParams.ref.length = bytes.length;
  nativeParams.ref.imageFormat = params.imageFormat;
  nativeParams.ref.format = params.format;
  nativeParams.ref.width = params.width;
  nativeParams.ref.height = params.height;
  nativeParams.ref.cropLeft = params.cropLeft;
  nativeParams.ref.cropTop = params.cropTop;
  nativeParams.ref.cropWidth = params.cropWidth;
  nativeParams.ref.cropHeight = params.cropHeight;
  nativeParams.ref.tryHarder = params.tryHarder;
  nativeParams.ref.tryRotate = params.tryRotate;
  nativeParams.ref.tryInvert = params.tryInverted;
  nativeParams.ref.tryDownscale = params.tryDownscale;
  nativeParams.ref.maxNumberOfSymbols = params.maxNumberOfSymbols;

  // C destructor frees nativeParams (and nativeBytes) before returning.
  final results = _bindings.readBarcodes(nativeParams);

  final codes = <Code>[];
  for (var i = 0; i < results.count; i++) {
    final code = _codeFromFFI(
      results.results[i],
    ); // frees element's owned pointers
    code.source = CodeSource.byteStream;
    codes.add(code);
  }
  // Free the C-owned results array (element pointers already freed above).
  // Guard against the exception-path CodeResults{0,nullptr,0} returned by C.
  if (results.results != ffi.nullptr) malloc.free(results.results);

  final out = Codes(codes: codes, duration: results.duration);
  return out;
}
