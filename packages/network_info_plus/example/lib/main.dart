// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:network_info_plus/network_info_plus.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Network Info Plus – webOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF080B14),
      ),
      home: const NetworkInfoScreen(),
    );
  }
}

class NetworkInfoScreen extends StatefulWidget {
  const NetworkInfoScreen({Key? key}) : super(key: key);
  @override
  State<NetworkInfoScreen> createState() => _NetworkInfoScreenState();
}

class _NetworkInfoScreenState extends State<NetworkInfoScreen>
    with SingleTickerProviderStateMixin {
  final NetworkInfo _networkInfo = NetworkInfo();

  bool _loading = true;
  String? _ssid;
  String? _bssid;
  String? _ip;
  String? _ipv6;
  String? _subnet;
  String? _gateway;
  String? _broadcast;

  late AnimationController _shimmerController;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _refresh();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    if (_loading) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _networkInfo.getWifiName(),
        _networkInfo.getWifiBSSID(),
        _networkInfo.getWifiIP(),
        _networkInfo.getWifiIPv6(),
        _networkInfo.getWifiSubmask(),
        _networkInfo.getWifiGatewayIP(),
        _networkInfo.getWifiBroadcast(),
      ]);
      if (!mounted) return;
      setState(() {
        _ssid = results[0];
        _bssid = results[1];
        _ip = results[2];
        _ipv6 = results[3];
        _subnet = results[4];
        _gateway = results[5];
        _broadcast = results[6];
        _loading = false;
      });
    } on PlatformException catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _connected => _ssid != null && _ssid!.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080B14),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 72, vertical: 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(
                _connected ? Icons.wifi : Icons.wifi_off,
                color: _connected
                    ? const Color(0xFF00E5FF)
                    : const Color(0xFF445566),
                size: 28,
              ),
              const SizedBox(width: 12),
              Text(
                'Network Info',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 26,
                  fontWeight: FontWeight.w200,
                  letterSpacing: 3,
                ),
              ),
              const Spacer(),
              _StatusBadge(connected: _connected, ssid: _ssid),
            ]),
            const SizedBox(height: 40),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF00E5FF),
                        strokeWidth: 2,
                      ),
                    )
                  : _buildGrid(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid() {
    return Column(children: [
      _WifiCard(
        icon: Icons.wifi,
        label: 'SSID (Network Name)',
        value: _ssid,
        accent: const Color(0xFF00E5FF),
        large: true,
      ),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(
            child: _WifiCard(
          icon: Icons.dns,
          label: 'IP Address (IPv4)',
          value: _ip,
          accent: const Color(0xFF69FF47),
        )),
        const SizedBox(width: 16),
        Expanded(
            child: _WifiCard(
          icon: Icons.router,
          label: 'Gateway IP',
          value: _gateway,
          accent: const Color(0xFF69FF47),
        )),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(
            child: _WifiCard(
          icon: Icons.lan,
          label: 'Subnet Mask',
          value: _subnet,
          accent: const Color(0xFF00E5FF),
        )),
        const SizedBox(width: 16),
        Expanded(
            child: _WifiCard(
          icon: Icons.broadcast_on_personal,
          label: 'Broadcast',
          value: _broadcast,
          accent: const Color(0xFF00E5FF),
        )),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(
            child: _WifiCard(
          icon: Icons.memory,
          label: 'BSSID (MAC)',
          value: _bssid,
          accent: const Color(0xFF9C88FF),
        )),
        const SizedBox(width: 16),
        Expanded(
            child: _WifiCard(
          icon: Icons.device_hub,
          label: 'IPv6 Address',
          value: _ipv6,
          accent: const Color(0xFF9C88FF),
        )),
      ]),
    ]);
  }
}

class _WifiCard extends StatelessWidget {
  const _WifiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    this.large = false,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Color accent;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 20,
        vertical: large ? 20 : 14,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1220),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: accent, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.35),
                      fontSize: 10,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const _SupportBadge(),
              ]),
              const SizedBox(height: 4),
              Text(
                value ?? '—',
                style: TextStyle(
                  color: value != null ? Colors.white : Colors.white38,
                  fontSize: large ? 19 : 15,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _SupportBadge extends StatelessWidget {
  const _SupportBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFF003322),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: const Color(0xFF00AA55).withValues(alpha: 0.6),
        ),
      ),
      child: const Text(
        '✓ webOS',
        style: TextStyle(
          color: Color(0xFF44DD88),
          fontSize: 9,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.connected, this.ssid});
  final bool connected;
  final String? ssid;

  @override
  Widget build(BuildContext context) {
    final color = connected ? const Color(0xFF00E5FF) : const Color(0xFF556677);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 7),
        Text(
          connected ? (ssid ?? 'WiFi Connected') : 'WiFi Disconnected',
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ]),
    );
  }
}
