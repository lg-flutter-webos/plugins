# API Reference — flutter_onnxruntime_webos

> **Note:** For standard API documentation, see [flutter_onnxruntime on pub.dev](https://pub.dev/documentation/flutter_onnxruntime/latest/).
> This document covers webOS-specific behavior only.
> This plugin is supported on webOS 27 media or above (requires webOS NDK 12.1.0 or above).

## Features

- ONNX inference via system-resident ORT library — no bundled engine required
- Full `FlutterOnnxruntimePlatform` interface implementation
- Session lifecycle management (create, run, close)
- Tensor creation, conversion, and release
- Execution provider enumeration

## Overview

This plugin provides the webOS platform implementation of `flutter_onnxruntime`. Users interact with the standard `flutter_onnxruntime` API — this package is registered automatically and requires no direct usage.

## OnnxRuntime

Main entry point for ONNX Runtime operations.

| Method | Description |
|---|---|
| `createSession(String modelPath, {OrtSessionOptions? options})` | Create a session from a file path |
| `createSessionFromAsset(String assetKey, {OrtSessionOptions? options})` | Create a session from a Flutter asset |
| `getAvailableProviders()` | Returns `List<OrtProvider>` of available execution providers |
| `getPlatformVersion()` | Returns the platform version string |

## OrtSession

Returned by `OnnxRuntime.createSession*`. Manages inference lifecycle.

| Method | Description |
|---|---|
| `run(Map<String, OrtValue> inputs, {OrtRunOptions? options})` | Run inference; returns `Map<String, OrtValue>` |
| `getInputInfo()` | Returns `List<Map<String, dynamic>>` with name/type/shape per input |
| `getOutputInfo()` | Returns `List<Map<String, dynamic>>` with name/type/shape per output |
| `getMetadata()` | Returns `OrtModelMetadata` |
| `close()` | Release native session resources |
| `inputNames` | `List<String>` of input tensor names |
| `outputNames` | `List<String>` of output tensor names |

## OrtValue

Represents a tensor for input/output.

| Method | Description |
|---|---|
| `OrtValue.fromList(dynamic data, List<int> shape)` | Create tensor from typed list |
| `asFlattenedList()` | Returns flat `List<dynamic>` of tensor data |
| `asList()` | Returns nested `List<dynamic>` matching tensor shape |
| `to(OrtDataType targetType)` | Convert to a different data type |
| `dispose()` | Release native tensor resources |
| `id` | Native tensor identifier |
| `dataType` | `OrtDataType` enum value |
| `shape` | `List<int>` of tensor dimensions |

## OrtDataType

```dart
enum OrtDataType {
  float32, float16, int32, int64, int16, int8,
  uint8, uint16, uint32, uint64, bool, string,
  complex64, complex128, bfloat16,
}
```

## OrtSessionOptions

| Field | Type | Description |
|---|---|---|
| `intraOpNumThreads` | `int?` | Threads per op |
| `interOpNumThreads` | `int?` | Threads across ops |
| `providers` | `List<OrtProvider>?` | Requested execution providers (ignored on webOS) |
| `useArena` | `bool?` | Enable memory arena |
| `deviceId` | `int?` | Device ID (ignored on webOS) |
| `sessionConfigs` | `Map<String, String>?` | Extra session config key-value pairs |

## OrtRunOptions

| Field | Type | Description |
|---|---|---|
| `logSeverityLevel` | `int?` | 0=Verbose … 4=Fatal |
| `logVerbosityLevel` | `int?` | Verbosity level |
| `terminate` | `bool?` | Request run termination |

## OrtProvider

```dart
enum OrtProvider { cpu, cuda, coreml, nnapi, ... }
```

## initOnnxruntimeWebos (optional)

```dart
void initOnnxruntimeWebos({
  void Function(String)? logInfo,
  void Function(String)? logError,
})
```

Verifies `/usr/lib/libonnxruntime_1_20.so.1` is present. Throws `StateError` if not found.
Call early in `main()` to surface missing-library errors before any model load.
