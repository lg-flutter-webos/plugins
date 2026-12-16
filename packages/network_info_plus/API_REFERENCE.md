# API Reference — network_info_plus_webos

> **Note:** For standard API documentation, see [network_info_plus on pub.dev](https://pub.dev/documentation/network_info_plus/latest/).
> This document covers webOS-specific behavior only.

## Features

- WiFi SSID and BSSID retrieval
- IPv4 and IPv6 address retrieval
- Subnet mask and gateway IP retrieval

## Overview

This plugin provides the webOS platform implementation of `network_info_plus`. Users interact with the standard `network_info_plus` API — this package is registered automatically and requires no direct usage.

## Supported APIs

| API | Supported | Notes |
|-----|-----------|-------|
| `getWifiName()` | Yes | Returns SSID |
| `getWifiBSSID()` | Yes | Returns BSSID |
| `getWifiIP()` | Yes | Returns IPv4 address |
| `getWifiIPv6()` | Yes | Returns IPv6 address when enabled |
| `getWifiSubmask()` | Yes | Returns subnet mask |
| `getWifiGatewayIP()` | Yes | Returns default gateway IP |
| `getWifiBroadcast()` | No | Not available in webOS WiFi API |

All unsupported methods return `null`, consistent with other platform implementations.
