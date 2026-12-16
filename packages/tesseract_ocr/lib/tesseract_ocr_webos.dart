// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// tesseract_ocr_webos public API barrel.
//
// All OCR is performed by /usr/bin/tesseract as a subprocess via
// fork()+execve()+waitpid(). No in-process TessBaseAPI calls are made.

library tesseract_ocr_webos;

export 'src/ocr_config.dart'
    show OcrConfig, OcrResult, WordConfidence, BatchOcrResult, PageSegMode;

import 'src/tesseract_ocr_method_channel.dart';
import 'src/ocr_config.dart';

final _channel = TesseractOcrMethodChannel();

/// Main API for Tesseract OCR on webOS.
class TesseractOcrWebos {
  TesseractOcrWebos._();

  /// Extract text from an image file.
  ///
  /// [imagePath] must be an absolute path accessible to the process.
  /// [config]    controls language, tessdata path, and PSM.
  static Future<OcrResult> extractText(
    String imagePath, {
    OcrConfig config = const OcrConfig(),
  }) => _channel.extractText(imagePath, config: config);

  /// Extract text from raw image bytes (JPEG, PNG, BMP, etc.).
  ///
  /// Bytes are written to a temp file in /tmp before OCR.
  static Future<OcrResult> extractTextFromBytes(
    List<int> imageBytes, {
    OcrConfig config = const OcrConfig(),
  }) => _channel.extractTextFromBytes(imageBytes, config: config);

  /// Extract text from a sub-region of an image file.
  ///
  /// The region is cropped via Leptonica and written to a temp file,
  /// then /usr/bin/tesseract runs on the cropped PNG.
  static Future<OcrResult> extractTextWithRegion(
    String imagePath, {
    required int regionX,
    required int regionY,
    required int regionWidth,
    required int regionHeight,
    OcrConfig config = const OcrConfig(),
  }) => _channel.extractTextWithRegion(
    imagePath,
    regionX: regionX,
    regionY: regionY,
    regionWidth: regionWidth,
    regionHeight: regionHeight,
    config: config,
  );

  /// Extract text with per-word confidence scores.
  ///
  /// Uses tesseract TSV output; confidence values are real per-word scores
  /// from TSV column 10, not a uniform mean.
  static Future<List<WordConfidence>> extractWithConfidence(
    String imagePath, {
    OcrConfig config = const OcrConfig(),
  }) => _channel.extractWithConfidence(imagePath, config: config);

  /// Run OCR on multiple images in sequence.
  /// Returns one [BatchOcrResult] per input path.
  static Future<List<BatchOcrResult>> batchExtract(
    List<String> imagePaths, {
    OcrConfig config = const OcrConfig(),
  }) => _channel.batchExtract(imagePaths, config: config);

  /// Tesseract version string (e.g. "5.4.1").
  static Future<String?> getVersion() => _channel.getVersion();

  /// Platform version string — webOS kernel + Tesseract version.
  static Future<String?> getPlatformVersion() => _channel.getPlatformVersion();

  // ── Diagnostic probes ─────────────────────────────────────────────────────
  // These methods verify subprocess execution capability on the target device.

  /// Diagnostic probe: verifies fork()+execve()+waitpid() works on this TV.
  ///
  /// Returns a map with three keys:
  ///   "ok"     bool   — true if the subprocess chain succeeded
  ///   "detail" String — version string on success; error description on fail
  ///   "errno"  int    — kernel errno from the failing syscall (0 on success)
  static Future<Map<dynamic, dynamic>> forkTest() => _channel.forkTest();

  /// Diagnostic probe: runs tesseract --version via subprocess, returns stdout.
  ///
  /// Confirms both fork viability and stdout pipe capture end-to-end.
  /// Throws [PlatformException] with code "SUBPROCESS_FAILED" on failure.
  static Future<String?> getVersionSubprocess() =>
      _channel.getVersionSubprocess();
}

/// Dart plugin class registered by the Flutter webOS build system.
class TesseractOcrWebosPlugin {
  static void registerWith() {}
}
