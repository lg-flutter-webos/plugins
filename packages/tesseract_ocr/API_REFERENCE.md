# API Reference — tesseract_ocr_webos

## Features

- Text extraction from image files and raw image bytes
- Region-based OCR with image cropping
- Per-word confidence scoring
- Batch OCR across multiple images
- Language selection and custom tessdata path support

## API Overview

### Classes

- **TesseractOcrWebos** — Static entry point for all OCR operations.
- **OcrConfig** — Configuration for OCR operations (language, tessdata path, page segmentation mode).
- **OcrResult** — Result of a text extraction operation.
- **WordConfidence** — A recognised word with its confidence score.
- **BatchOcrResult** — Result of a single image in a batch OCR operation.

### Enums

- **PageSegMode** — Tesseract page segmentation mode constants.

---

## TesseractOcrWebos

All methods are static.

| Method | Return Type | Description |
|---|---|---|
| `extractText(String imagePath, {OcrConfig config})` | `Future<OcrResult>` | Extract text from an image file |
| `extractTextFromBytes(List<int> imageBytes, {OcrConfig config})` | `Future<OcrResult>` | Extract text from raw image bytes (JPEG, PNG, BMP, etc.) |
| `extractTextWithRegion(String imagePath, {required int regionX, required int regionY, required int regionWidth, required int regionHeight, OcrConfig config})` | `Future<OcrResult>` | Extract text from a sub-region of an image file |
| `extractWithConfidence(String imagePath, {OcrConfig config})` | `Future<List<WordConfidence>>` | Extract text with per-word confidence scores |
| `batchExtract(List<String> imagePaths, {OcrConfig config})` | `Future<List<BatchOcrResult>>` | Run OCR on multiple images in sequence |
| `getVersion()` | `Future<String?>` | Tesseract version string (e.g. `5.4.1`) |
| `getPlatformVersion()` | `Future<String?>` | Platform version string |
| `forkTest()` | `Future<Map<dynamic, dynamic>>` | Diagnostic: verifies fork()+execve()+waitpid() works on device |
| `getVersionSubprocess()` | `Future<String?>` | Diagnostic: runs `tesseract --version` via subprocess |

## OcrConfig

| Field | Type | Default | Description |
|---|---|---|---|
| `language` | `String` | `'eng'` | ISO 639-3 language code (e.g. `eng`, `deu`, `fra`) |
| `tessDataPath` | `String?` | `null` | Path to tessdata directory. Defaults to `/usr/share/tessdata/` |
| `pageSegMode` | `int` | `PageSegMode.auto_` | Tesseract page segmentation mode |
| `options` | `Map<String, String>?` | `null` | Additional Tesseract config variables |

## PageSegMode

| Constant | Value | Description |
|---|---|---|
| `osdOnly` | 0 | Orientation and script detection only |
| `autoOsd` | 1 | Automatic page segmentation with OSD |
| `auto_` | 3 | Fully automatic page segmentation (default) |
| `singleColumn` | 4 | Single column of text |
| `singleBlock` | 6 | Single uniform block of text |
| `singleLine` | 7 | Single text line |
| `singleWord` | 8 | Single word |
| `singleChar` | 10 | Single character |
| `sparseText` | 11 | Sparse text |
| `rawLine` | 13 | Raw line |

## OcrResult

| Field | Type | Description |
|---|---|---|
| `text` | `String` | Recognised UTF-8 text |
| `confidence` | `int` | Mean word confidence (0–100). `-1` if not available |

## WordConfidence

| Field | Type | Description |
|---|---|---|
| `word` | `String` | Recognised word |
| `confidence` | `int` | Per-word confidence score (0–100) |

## BatchOcrResult

| Field | Type | Description |
|---|---|---|
| `path` | `String` | Input image path |
| `text` | `String` | Recognised text |
| `confidence` | `int` | Mean confidence score |
| `error` | `String?` | Error message if OCR failed, `null` on success |
| `isSuccess` | `bool` | `true` if `error == null` |
