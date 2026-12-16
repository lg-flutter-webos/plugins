// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'method_channel_usb_storage_webos.dart';

// ─── Models ──────────────────────────────────────────────────────────────────
// Defined here so that both the platform interface and the public API
// (usb_storage_webos.dart) can import them from one place without creating
// a circular dependency.

/// Type of USB hotplug event.
enum UsbEventType {
  /// A USB storage partition was inserted and mounted.
  inserted,

  /// A USB storage device was removed.
  removed,
}

/// Information about a mounted USB storage volume.
class UsbVolume {
  /// Block device node, e.g. `/dev/sda1`.
  final String device;

  /// Absolute path where the volume is mounted, e.g. `/tmp/usb/sda/sda1`.
  final String mountPoint;

  /// Filesystem type reported by the kernel, e.g. `vfat`, `exfat`, `ntfs`,
  /// `ext4`.
  final String fileSystem;

  /// Total size of the volume in bytes.
  final int totalBytes;

  /// Number of free bytes (all blocks × block size).
  final int freeBytes;

  /// Number of bytes available to unprivileged processes.
  final int availableBytes;

  const UsbVolume({
    required this.device,
    required this.mountPoint,
    required this.fileSystem,
    required this.totalBytes,
    required this.freeBytes,
    required this.availableBytes,
  });

  factory UsbVolume.fromMap(Map<String, dynamic> m) {
    return UsbVolume(
      device: m['device'] as String? ?? '',
      mountPoint: m['mountPoint'] as String? ?? '',
      fileSystem: m['fileSystem'] as String? ?? '',
      totalBytes: (m['totalBytes'] as num?)?.toInt() ?? 0,
      freeBytes: (m['freeBytes'] as num?)?.toInt() ?? 0,
      availableBytes: (m['availableBytes'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  String toString() =>
      'UsbVolume(device: $device, mountPoint: $mountPoint, '
      'fileSystem: $fileSystem, total: $totalBytes, free: $freeBytes)';
}

/// A USB hotplug event emitted by the plugin.
class UsbStorageEvent {
  /// Whether this is an insert or remove event.
  final UsbEventType type;

  /// The block device node involved, e.g. `/dev/sda1`.
  final String device;

  /// Mount path — populated on [UsbEventType.inserted], empty on
  /// [UsbEventType.removed].
  final String mountPoint;

  /// Filesystem type — populated on [UsbEventType.inserted], empty on
  /// [UsbEventType.removed].
  final String fileSystem;

  const UsbStorageEvent({
    required this.type,
    required this.device,
    required this.mountPoint,
    required this.fileSystem,
  });

  factory UsbStorageEvent.fromMap(Map<String, dynamic> m) {
    final eventStr = m['event'] as String? ?? '';
    final type = eventStr == 'usbInserted'
        ? UsbEventType.inserted
        : UsbEventType.removed;
    return UsbStorageEvent(
      type: type,
      device: m['device'] as String? ?? '',
      mountPoint: m['mountPoint'] as String? ?? '',
      fileSystem: m['fileSystem'] as String? ?? '',
    );
  }

  @override
  String toString() =>
      'UsbStorageEvent(type: $type, device: $device, mountPoint: $mountPoint)';
}

// ─── Platform Interface ───────────────────────────────────────────────────────

/// The interface that all platform implementations must extend.
abstract class UsbStorageWebosPlatform extends PlatformInterface {
  UsbStorageWebosPlatform() : super(token: _token);

  static final Object _token = Object();

  static UsbStorageWebosPlatform _instance = MethodChannelUsbStorageWebos();

  static UsbStorageWebosPlatform get instance => _instance;

  static set instance(UsbStorageWebosPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Returns all currently mounted USB volumes.
  Future<List<UsbVolume>> getVolumes() {
    throw UnimplementedError('getVolumes() has not been implemented.');
  }

  /// Returns the volume for [device], or null if not currently mounted.
  Future<UsbVolume?> getVolume(String device) {
    throw UnimplementedError('getVolume() has not been implemented.');
  }

  /// A broadcast stream of USB hotplug events (insert / remove).
  Stream<UsbStorageEvent> get onUsbEvent {
    throw UnimplementedError('onUsbEvent has not been implemented.');
  }
}
