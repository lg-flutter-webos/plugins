// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'package:network_info_plus_platform_interface/network_info_plus_platform_interface.dart';
import 'package:flutter/services.dart';

/// webOS implementation of [NetworkInfoPlatform].
///
/// Uses standard Linux kernel interfaces — no Luna dependency:
///   getifaddrs(), ioctl(SIOCGIWESSID/SIOCGIWAP), rtnetlink RTM_GETROUTE.
///
/// WiFi interface is discovered dynamically via SIOCGIWNAME on each call.
/// All methods return `null` when WiFi is disconnected or data is unavailable.
class NetworkInfoPlusWebOSPlugin extends NetworkInfoPlatform {
  static void registerWith() {
    NetworkInfoPlatform.instance = NetworkInfoPlusWebOSPlugin();
  }

  static const MethodChannel _channel = MethodChannel(
    'dev.fluttercommunity.plus/network_info',
  );

  @override
  Future<String?> getWifiName() => _channel.invokeMethod<String>('wifiName');

  @override
  Future<String?> getWifiBSSID() => _channel.invokeMethod<String>('wifiBSSID');

  @override
  Future<String?> getWifiIP() => _channel.invokeMethod<String>('wifiIPAddress');

  /// Prefers global unicast > unique-local > link-local.
  /// Returns link-local as a last resort when no other IPv6 address exists.
  @override
  Future<String?> getWifiIPv6() =>
      _channel.invokeMethod<String>('wifiIPv6Address');

  @override
  Future<String?> getWifiSubmask() =>
      _channel.invokeMethod<String>('wifiSubmask');

  @override
  Future<String?> getWifiGatewayIP() =>
      _channel.invokeMethod<String>('wifiGatewayAddress');

  /// Sourced from ifa_broadaddr; falls back to IP | ~mask computation.
  @override
  Future<String?> getWifiBroadcast() =>
      _channel.invokeMethod<String>('wifiBroadcast');
}
