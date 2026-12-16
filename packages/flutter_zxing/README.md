# flutter_zxing_webos

webOS platform support for flutter_zxing. Compiles the vendored ZXing-C++ v3.1.1 source into libflutter_zxing.so via CMake and provides a self-contained Dart FFI API for barcode decoding and generation.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  flutter_zxing_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/flutter_zxing
      ref: main
```

**Import:**

```dart
import 'package:flutter_zxing_webos/flutter_zxing_webos.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Limitations

- Camera APIs (`startCameraProcessing`, `stopCameraProcessing`) throw `UnsupportedError` on webOS — there is no user-facing camera hardware.
- `ReaderWidget` and `WriterWidget` from upstream flutter_zxing are not available.
- All decode/encode calls are synchronous — dispatch to a background isolate when used in a UI context.
