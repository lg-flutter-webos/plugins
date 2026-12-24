# API Reference — usb_storage_webos

> **Note:** This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Features

- Enumerate currently mounted USB volumes
- Per-volume details: device node, mount path, filesystem type, and capacity statistics
- Real-time USB insertion and removal events via `libudev` (no polling)

## API Overview

### Classes

- **UsbStorageWebos** — Main plugin class for volume enumeration and hotplug monitoring.
- **UsbVolume** — Represents a mounted USB partition.
- **UsbStorageEvent** — Represents a USB hotplug event.

### Enums

- **UsbEventType** — USB event type (`inserted` or `removed`).

---

## UsbStorageWebos

Main plugin class.

| Method / Property | Return Type | Description |
|---|---|---|
| `getVolumes()` | `Future<List<UsbVolume>>` | Returns all currently mounted USB volumes |
| `getVolume(String device)` | `Future<UsbVolume?>` | Returns details for one device, or `null` if not mounted |
| `onUsbEvent` | `Stream<UsbStorageEvent>` | Broadcast stream of insert / remove events |

## UsbVolume

Represents a mounted USB partition.

| Field | Type | Example |
|---|---|---|
| `device` | `String` | `/dev/sda1` |
| `mountPoint` | `String` | `/tmp/usb/sda/sda1` |
| `fileSystem` | `String` | `vfat` |
| `totalBytes` | `int` | `15728640000` |
| `freeBytes` | `int` | `8053063680` |
| `availableBytes` | `int` | `8053063680` |

## UsbStorageEvent

Represents a USB hotplug event.

| Field | Type | Notes |
|---|---|---|
| `type` | `UsbEventType` | `inserted` or `removed` |
| `device` | `String` | Block device node, e.g. `/dev/sda1` |
| `mountPoint` | `String` | Populated on `inserted`, empty on `removed` |
| `fileSystem` | `String` | Populated on `inserted`, empty on `removed` |

## UsbEventType

```dart
enum UsbEventType { inserted, removed }
```
