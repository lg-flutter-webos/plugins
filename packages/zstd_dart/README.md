# zstd_dart_webos

The webOS implementation of [`zstd_dart`](https://pub.dev/packages/zstd_dart).

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  zstd_dart: ^1.1.0
  zstd_dart_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/zstd_dart
```

**Import:**

```dart
import 'package:zstd_dart/zstd_dart.dart';
```

For detailed usage, see https://pub.dev/packages/zstd_dart#usage.

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for webOS-specific behavior details.

## Notes

- On webOS, `/usr/lib/libzstd.so.1` is loaded from the TV system library first. A bundled fallback compiled from source is used if the system library is unavailable.
- No explicit initialisation call is required — the library is loaded lazily on first use.
