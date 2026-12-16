## 1.0.0

* Initial release.
* webOS implementation of `NetworkInfoPlatform` using standard Linux kernel interfaces — no Luna dependency.
* `getWifiName()` — SSID via `ioctl(SIOCGIWESSID)`.
* `getWifiBSSID()` — BSSID via `ioctl(SIOCGIWAP)`.
* `getWifiIP()` — IPv4 address via `getifaddrs()`.
* `getWifiIPv6()` — IPv6 address via `getifaddrs()`, prefers global unicast > unique-local > link-local.
* `getWifiSubmask()` — subnet mask via `getifaddrs()`.
* `getWifiGatewayIP()` — default gateway via `rtnetlink RTM_GETROUTE`.
* `getWifiBroadcast()` — broadcast address from `ifa_broadaddr`, falls back to IP | ~mask computation.
* WiFi interface discovered dynamically via `SIOCGIWNAME` on each call.
* All methods return `null` when WiFi is disconnected or data is unavailable.
