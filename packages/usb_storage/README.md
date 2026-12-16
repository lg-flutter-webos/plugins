# usb_storage_webos

webOS implementation of USB removable storage enumeration and hotplug monitoring. Enumerates mounted USB volumes, reports filesystem type, capacity statistics, and emits insert/remove events via libudev.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  usb_storage_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/usb_storage
      ref: main
```

**Import:**

```dart
import 'package:usb_storage_webos/usb_storage_webos.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Limitations

- Read-only monitoring only — `mount()`, `umount()`, formatting, and partition editing are not supported.
- If a USB drive is already inserted when the app starts, no `usbInserted` event is emitted — call `getVolumes()` on startup to obtain the current state.
- Volume label, vendor/model name, and partition scheme information are not included.
