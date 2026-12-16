// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'ocr_config.dart';

/// MethodChannel implementation — all calls dispatched to the C++ layer.
class TesseractOcrMethodChannel {
  static const MethodChannel _channel = MethodChannel('tesseract_ocr');

  // ── Core OCR ────────────────────────────────────────────────────────────────
  Future<OcrResult> extractText(
    String imagePath, {
    OcrConfig config = const OcrConfig(),
  }) async {
    final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'extractText',
      {'imagePath': imagePath, ...config.toMap()},
    );
    if (result == null) throw PlatformException(code: 'NULL_RESULT');
    return OcrResult.fromMap(result);
  }

  Future<OcrResult> extractTextFromBytes(
    List<int> imageBytes, {
    OcrConfig config = const OcrConfig(),
  }) async {
    final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'extractTextFromBytes',
      {
        'imageBytes': imageBytes is Uint8List
            ? imageBytes
            : Uint8List.fromList(imageBytes),
        ...config.toMap(),
      },
    );
    if (result == null) throw PlatformException(code: 'NULL_RESULT');
    return OcrResult.fromMap(result);
  }

  Future<OcrResult> extractTextWithRegion(
    String imagePath, {
    required int regionX,
    required int regionY,
    required int regionWidth,
    required int regionHeight,
    OcrConfig config = const OcrConfig(),
  }) async {
    final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'extractTextWithRegion',
      {
        'imagePath': imagePath,
        'regionX': regionX,
        'regionY': regionY,
        'regionWidth': regionWidth,
        'regionHeight': regionHeight,
        ...config.toMap(),
      },
    );
    if (result == null) throw PlatformException(code: 'NULL_RESULT');
    return OcrResult.fromMap(result);
  }

  Future<List<WordConfidence>> extractWithConfidence(
    String imagePath, {
    OcrConfig config = const OcrConfig(),
  }) async {
    final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'extractWithConfidence',
      {'imagePath': imagePath, ...config.toMap()},
    );
    if (result == null) throw PlatformException(code: 'NULL_RESULT');
    final words = result['words'] as List<dynamic>? ?? [];
    return words
        .map((w) => WordConfidence.fromMap(w as Map<dynamic, dynamic>))
        .toList();
  }

  Future<List<BatchOcrResult>> batchExtract(
    List<String> imagePaths, {
    OcrConfig config = const OcrConfig(),
  }) async {
    final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'batchExtract',
      {'imagePaths': imagePaths, ...config.toMap()},
    );
    if (result == null) throw PlatformException(code: 'NULL_RESULT');
    final list = result['results'] as List<dynamic>? ?? [];
    return list
        .map((r) => BatchOcrResult.fromMap(r as Map<dynamic, dynamic>))
        .toList();
  }

  // ── Version info ────────────────────────────────────────────────────────────
  Future<String?> getVersion() => _channel.invokeMethod<String>('getVersion');
  Future<String?> getPlatformVersion() =>
      _channel.invokeMethod<String>('getPlatformVersion');

  // ── Diagnostic probes ────────────────────────────────────────────────────
  // Verify subprocess execution capability on the target device.

  Future<Map<dynamic, dynamic>> forkTest() async {
    final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'forkTest',
    );
    if (result == null) throw PlatformException(code: 'NULL_RESULT');
    return result;
  }

  Future<String?> getVersionSubprocess() =>
      _channel.invokeMethod<String>('getVersionSubprocess');
}
