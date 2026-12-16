// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

/// Tesseract page segmentation modes.
/// Values match Tesseract's PageSegMode enum.
class PageSegMode {
  static const int osdOnly = 0;
  static const int autoOsd = 1;
  static const int autoOnly = 2;
  static const int auto_ = 3;
  static const int singleColumn = 4;
  static const int singleBlockVert = 5;
  static const int singleBlock = 6;
  static const int singleLine = 7;
  static const int singleWord = 8;
  static const int circleWord = 9;
  static const int singleChar = 10;
  static const int sparseText = 11;
  static const int sparseTextOsd = 12;
  static const int rawLine = 13;
}

/// Configuration for an OCR operation.
class OcrConfig {
  const OcrConfig({
    this.language = 'eng',
    this.tessDataPath,
    this.pageSegMode = PageSegMode.auto_,
    this.options,
  });

  /// ISO 639-3 language code (e.g. 'eng', 'deu', 'fra').
  final String language;

  /// Path to the directory containing tessdata/<lang>.traineddata.
  /// If null, the plugin looks for /usr/share/tessdata/ on the TV.
  final String? tessDataPath;

  /// Tesseract page segmentation mode.
  final int pageSegMode;

  /// Additional Tesseract config variables (key → value).
  final Map<String, String>? options;

  Map<String, dynamic> toMap() {
    final m = <String, dynamic>{
      'language': language,
      'pageSegMode': pageSegMode,
    };
    if (tessDataPath != null) m['tessDataPath'] = tessDataPath;
    if (options != null) m.addAll(options!);
    return m;
  }
}

/// Result of a single OCR operation.
class OcrResult {
  const OcrResult({required this.text, required this.confidence});

  /// Recognised UTF-8 text.
  final String text;

  /// Mean word confidence (0–100). -1 if not available.
  final int confidence;

  factory OcrResult.fromMap(Map<dynamic, dynamic> m) => OcrResult(
    text: (m['text'] as String?) ?? '',
    confidence: (m['confidence'] as int?) ?? -1,
  );
}

/// Per-word OCR result with individual confidence scores.
class WordConfidence {
  const WordConfidence({required this.word, required this.confidence});
  final String word;
  final int confidence;

  factory WordConfidence.fromMap(Map<dynamic, dynamic> m) => WordConfidence(
    word: m['word'] as String? ?? '',
    confidence: m['confidence'] as int? ?? 0,
  );
}

/// Result of a batch OCR operation.
class BatchOcrResult {
  const BatchOcrResult({
    required this.path,
    required this.text,
    required this.confidence,
    this.error,
  });

  final String path;
  final String text;
  final int confidence;
  final String? error;

  bool get isSuccess => error == null;

  factory BatchOcrResult.fromMap(Map<dynamic, dynamic> m) => BatchOcrResult(
    path: m['imagePath'] as String? ?? '',
    text: m['text'] as String? ?? '',
    confidence: m['confidence'] as int? ?? 0,
    error: m['error'] as String?,
  );
}
