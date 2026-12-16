// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

// Re-export models so callers only need to import this file.
export 'usb_storage_webos_platform_interface.dart'
    show UsbVolume, UsbStorageEvent, UsbEventType;

import 'usb_storage_webos_platform_interface.dart';

/// Plugin entry point for USB removable storage on webOS.
///
/// Example:
/// ```dart
/// final usb = UsbStorageWebos();
///
/// // One-shot query
/// final volumes = await usb.getVolumes();
///
/// // Continuous monitoring
/// usb.onUsbEvent.listen((e) {
///   if (e.type == UsbEventType.inserted) {
///     print('Inserted: ${e.device} at ${e.mountPoint}');
///   } else {
///     print('Removed:  ${e.device}');
///   }
/// });
/// ```
class UsbStorageWebos {
  /// Returns all USB storage volumes that are currently mounted.
  ///
  /// Reads `/proc/mounts` and filters for `/dev/sd*` entries. Each volume
  /// is enriched with capacity data from `statvfs()`.
  Future<List<UsbVolume>> getVolumes() =>
      UsbStorageWebosPlatform.instance.getVolumes();

  /// Returns the [UsbVolume] for [device] (e.g. `"/dev/sda1"`), or `null`
  /// if the device is not currently mounted.
  Future<UsbVolume?> getVolume(String device) =>
      UsbStorageWebosPlatform.instance.getVolume(device);

  /// A broadcast stream of USB hotplug events.
  ///
  /// Events are delivered from a background thread via the native
  /// `onUsbEvent` method channel call, following the established
  /// gamepads_webos push-event pattern. Subscribe with `.listen()` and
  /// cancel the subscription when done.
  Stream<UsbStorageEvent> get onUsbEvent =>
      UsbStorageWebosPlatform.instance.onUsbEvent;
}
