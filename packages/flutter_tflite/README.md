# flutter_tflite_webos

webOS support for TensorFlow Lite inference in Flutter apps.

This package ships the full TFLite Dart API — `Interpreter`, `Tensor`,
`IsolateInterpreter`, `XNNPackDelegate` and more — with a webOS-aware library
loader built in.


## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  flutter_tflite_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/flutter_tflite
      ref: main
```

**Import:**

```dart
import 'package:flutter_tflite_webos/tflite_flutter.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for webOS-specific behavior details.

## Notes

- `/usr/lib/libtensorflow-lite.so` (with a hyphen) is the C++ library and does **not** export the TFLite C API. This plugin uses `libtensorflowlite.so` (no hyphen).
- `initTfliteWebos()` must be called in `main()` before `runApp()` and any TFLite API.
