# opencl_webos

OpenCL compute plugin for webOS TV. Exposes platform discovery, context creation, program compilation, kernel execution, and buffer I/O through the Mali GPU OpenCL driver already present on-device at /usr/lib/libOpenCL.so.1.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  opencl_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/opencl
      ref: main
```

**Import:**

```dart
import 'package:opencl_webos/opencl_webos.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Limitations

- Buffer `write` / `read` transfer `float32` only.
- Only 1-D NDRange dispatch is supported.
- OpenCL availability depends on TV model and firmware — always check `getPlatforms()` before use.

## Notes

- No Luna services or firmware changes required — uses `/usr/lib/libOpenCL.so.1` directly.
- If `getPlatforms()` returns an empty list, OpenCL is not available on that TV — fall back to CPU computation.
