# flutter_onnxruntime_webos

webOS platform support for flutter_onnxruntime. Runs ONNX inference using the system-resident /usr/lib/libonnxruntime_1_20.so.1 — no bundling required. Implements the full FlutterOnnxruntimePlatform interface: session lifecycle, tensor management, and inference.

## Supported platforms

This plugin is supported on webOS 27 media or above (requires webOS NDK 12.1.0 or above).

## Usage

This package is not an _endorsed_ implementation of `flutter_onnxruntime`.
Therefore, you have to include `flutter_onnxruntime_webos` alongside `flutter_onnxruntime` as dependencies in your `pubspec.yaml` file.

**pubspec.yaml:**

```yaml
dependencies:
  flutter_onnxruntime: ^1.9.0
  flutter_onnxruntime_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/flutter_onnxruntime
      ref: main
```

**Import:**

```dart
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Limitations

- Only `.ort` flatbuffer format is supported — `.onnx` protobuf format is not supported by the firmware ORT build.
- `OrtSessionOptions.providers` and `OrtSessionOptions.deviceId` are accepted but ignored on webOS.

## Notes

- The system ORT library version is 1.20.1. Use ORT 1.20.x to generate `.ort` model files.
- `initOnnxruntimeWebos()` can be called in `main()` before `runApp()` to surface missing-library errors early.
