# tesseract_ocr_webos

webOS platform support for Tesseract OCR. Invokes /usr/bin/tesseract as a subprocess — no in-process TessBaseAPI calls are made. Supports image OCR, region-based OCR, confidence scoring, batch recognition, and language selection.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  tesseract_ocr_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/tesseract_ocr
      ref: main
```

**Import:**

```dart
import 'package:tesseract_ocr_webos/tesseract_ocr_webos.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Notes

- Requires `/usr/bin/tesseract` and `/usr/share/tessdata` already present on the TV.
- Each OCR call spawns a `tesseract` subprocess — overhead is approximately 300–600 ms per call.
