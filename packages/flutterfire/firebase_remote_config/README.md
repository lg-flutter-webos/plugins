# firebase_remote_config_webos

The webOS implementation of [`firebase_remote_config`](https://pub.dev/packages/firebase_remote_config).

> **Important**: This plugin requires a dedicated webOS NDK and firmware image (EPK), which are only available to authorized partners.
>
> **Beta**: This plugin relies on the [Firebase C++ SDK for desktop platforms](https://firebase.google.com/docs/cpp/setup?platform=android#libraries-desktop), which Google currently provides as a beta feature.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above). Operation on webOS 27 media with webOS NDK 12.0.0 is not guaranteed.

## Usage

Add both `firebase_remote_config` and `firebase_remote_config_webos` as dependencies in your `pubspec.yaml`:

```yaml
dependencies:
  firebase_core: ^3.0.0
  firebase_core_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/flutterfire/firebase_core
      ref: main
  firebase_remote_config: ^5.5.0
  firebase_remote_config_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/flutterfire/firebase_remote_config
      ref: main
```

Then import the upstream package:

```dart
import 'package:firebase_remote_config/firebase_remote_config.dart';
```

The webOS implementation is automatically used when running on webOS devices.

## Example

For a complete example app, see the [`example`](example/) directory.

## API Reference

See [API_REFERENCE.md](API_REFERENCE.md) for webOS-specific API details.

## Real-time config updates

`onConfigUpdated` is supported via polling (every 30 seconds). It emits a `RemoteConfigUpdate` with the changed keys. Note that the plugin does not auto-activate; call `fetchAndActivate()` or `activate()` in your handler to apply changes.

## Limitations

- `setCustomSignals()` is a no-op in the current implementation.

## Notes

- `firebase_remote_config` 1.0.0 does not build with flutter-webos 3.38.10 (webOS NDK 11.2.0). For that release, see [Using an earlier flutter-webos version](../../../README.md#using-an-earlier-flutter-webos-version).
