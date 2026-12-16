// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/services.dart';

import 'usb_storage_webos_platform_interface.dart';

/// The method-channel implementation of [UsbStorageWebosPlatform].
///
/// Both method calls (query) and push events (hotplug) use the same
/// [MethodChannel] — native invokes [onUsbEvent] to push events, following
/// the established gamepads_webos pattern.
class MethodChannelUsbStorageWebos extends UsbStorageWebosPlatform {
  static const MethodChannel _channel = MethodChannel('usb_storage_webos');

  // Internal broadcast controller that re-emits native push events.
  final StreamController<UsbStorageEvent> _eventController =
      StreamController<UsbStorageEvent>.broadcast();

  MethodChannelUsbStorageWebos() {
    // Receive push events from native via InvokeMethod("onUsbEvent", …).
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onUsbEvent') {
      final map = Map<String, dynamic>.from(call.arguments as Map);
      final event = UsbStorageEvent.fromMap(map);
      _eventController.add(event);
    }
  }

  @override
  Future<List<UsbVolume>> getVolumes() async {
    final raw = await _channel.invokeListMethod<Map>('getVolumes');
    if (raw == null) return [];
    return raw
        .map((m) => UsbVolume.fromMap(Map<String, dynamic>.from(m)))
        .toList();
  }

  @override
  Future<UsbVolume?> getVolume(String device) async {
    final raw = await _channel.invokeMapMethod<String, dynamic>(
      'getVolume',
      <String, String>{'device': device},
    );
    if (raw == null) return null;
    return UsbVolume.fromMap(raw);
  }

  @override
  Stream<UsbStorageEvent> get onUsbEvent => _eventController.stream;
}
