# API Reference — opencv_dart_webos

> **Note:** For standard API documentation, see [dartcv4 on pub.dev](https://pub.dev/documentation/dartcv4/latest/).
> This document covers webOS-specific behavior only.

## Features

- Full OpenCV 4 Dart API on webOS via vendored dartcv4 2.3.1
- Uses system-resident OpenCV 4.9 libraries — no bundling required
- Compatibility shims for APIs added after OpenCV 4.9

## Overview

This plugin provides the webOS platform support for `dartcv4` / `opencv_dart`. After calling `initOpenCvDartWebos()`, all standard `dartcv4` APIs are available. See the [dartcv4 API reference](https://pub.dev/documentation/dartcv4/latest/) for the full documentation.

## initOpenCvDartWebos()

```dart
void initOpenCvDartWebos({
  void Function(String)? logInfo,
  void Function(String)? logError,
})
```

Loads `libdartcv.so` with `RTLD_GLOBAL` so all `dartcv4` Dart APIs resolve
correctly through `DynamicLibrary.process()`.

Must be called in `main()` before `runApp()` and before any `cv.*` API.
The function is idempotent — safe to call multiple times.

| Parameter | Type | Description |
|---|---|---|
| `logInfo` | `void Function(String)?` | Receives structured info messages. |
| `logError` | `void Function(String)?` | Receives error messages. |

## All other APIs

All `dartcv4` APIs are available after calling `initOpenCvDartWebos()`.
See the [dartcv4 API reference](https://pub.dev/documentation/dartcv4/latest/)
for the full documentation.
