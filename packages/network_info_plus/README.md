# network_info_plus_webos

webOS implementation of the network_info_plus plugin.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

This package is not an _endorsed_ implementation of `network_info_plus`.
Therefore, you have to include `network_info_plus_webos` alongside `network_info_plus` as dependencies in your `pubspec.yaml` file.

**pubspec.yaml:**

```yaml
dependencies:
  network_info_plus: ^6.0.0
  network_info_plus_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/network_info_plus
      ref: main
```

**Import:**

```dart
import 'package:network_info_plus/network_info_plus.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.
