# tensorflow_lite_webos

webOS implementation of TensorFlow Lite inference for Flutter. Uses the TFLite runtime already present on webOS TV devices — no bundled binaries, no external downloads, no Luna dependency.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  tensorflow_lite_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/tensorflow_lite
      ref: main
```

**Import:**

```dart
import 'package:tensorflow_lite_webos/tensorflow_lite_webos.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Limitations

- Only `.tflite` model format is supported.
- Delegate availability depends on TV model and firmware.

## Notes

- Uses `libtensorflow-lite.so` from the TV system — no bundled binaries required.
- Delegate selection falls back gracefully: NPU → GPU → XNNPACK → CPU.
