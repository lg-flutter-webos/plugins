# ffmpeg_kit_webos

webOS platform support for FFmpeg operations. Provides media metadata inspection, thumbnail/frame extraction, audio extraction, and transcoding via the FFmpeg libraries already present on the TV at /usr/lib/. No bundled libraries required — all FFmpeg runtime libs are system-resident.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  ffmpeg_kit_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/ffmpeg_kit
      ref: main
```

**Import:**

```dart
import 'package:ffmpeg_kit_webos/ffmpeg_kit_webos.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Notes

- All FFmpeg runtime libs are loaded from `/usr/lib/` on the TV — no bundled libraries or firmware changes required.
- `getThumbnail` returns raw RGB24 pixel data — convert to RGBA for `dart:ui`.
