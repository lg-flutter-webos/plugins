# API Reference — flutter_tflite_webos

> **Note:** For standard API documentation, see [tflite_flutter on pub.dev](https://pub.dev/documentation/tflite_flutter/latest/).
> This document covers webOS-specific behavior only.

## Features

- Full TFLite Dart API: `Interpreter`, `Tensor`, `IsolateInterpreter`, `XNNPackDelegate`
- webOS-aware library loader — loads `/usr/lib/libtensorflowlite.so` directly from the TV system
- No CMakeLists.txt changes or bundle symlinks required

## Overview

This package provides webOS platform support for TensorFlow Lite inference. It ships the full TFLite Dart API with a built-in library loader. Call `initTfliteWebos()` in `main()` before `runApp()` to pre-load the native library.

## Supported APIs

### initTfliteWebos()

Loads the TFLite native library from the webOS system path before FFI bindings initialise.

| Parameter | Type | Description |
|-----------|------|-------------|
| `logInfo` | `void Function(String)?` | Optional callback for info-level log messages |
| `logError` | `void Function(String)?` | Optional callback for error-level log messages |

Throws `StateError` if the library cannot be found at any candidate path.

### Interpreter

| API | Supported | Notes |
|-----|-----------|-------|
| `Interpreter.fromAsset(String)` | Yes | Loads model from Flutter asset bundle |
| `Interpreter.fromBuffer(Uint8List)` | Yes | Loads model from in-memory bytes |
| `Interpreter.fromFile(File)` | Yes | Loads model from a file path |
| `Interpreter.fromAddress(int)` | Yes | Wraps an existing native interpreter pointer |
| `run(Object input, Object output)` | Yes | Single input/output inference |
| `runForMultipleInputs(List, Map)` | Yes | Multi-input/output inference |
| `runInference(List<Object>)` | Yes | Runs inference without copying outputs |
| `getInputTensor(int)` | Yes | |
| `getOutputTensor(int)` | Yes | |
| `getInputTensors()` | Yes | |
| `getOutputTensors()` | Yes | |
| `resizeInputTensor(int, List<int>)` | Yes | |
| `allocateTensors()` | Yes | |
| `resetVariableTensors()` | Yes | |
| `close()` | Yes | Frees native resources |
| `address` | Yes | Native pointer address for `IsolateInterpreter` |
| `lastNativeInferenceDurationMicroSeconds` | Yes | Native-only inference time in microseconds |

### InterpreterOptions

| API | Supported | Notes |
|-----|-----------|-------|
| `threads` | Yes | Sets number of inference threads |
| `addDelegate(Delegate)` | Yes | Attaches a hardware delegate |
| `useNnApiForAndroid` | No | Android only |
| `useMetalDelegateForIOS` | No | iOS only |

### IsolateInterpreter

Runs inference on a background Dart isolate to avoid blocking the UI thread.

| API | Supported | Notes |
|-----|-----------|-------|
| `IsolateInterpreter.create(address:)` | Yes | Wraps an existing `Interpreter` by address |
| `run(Object input, Object output)` | Yes | |
| `runForMultipleInputs(List, Map)` | Yes | |
| `close()` | Yes | Kills the isolate |
| `state` | Yes | `IsolateInterpreterState.idle` or `loading` |
| `stateChanges` | Yes | Broadcast stream of state transitions |

### XNNPackDelegate

Enables SIMD CPU acceleration via the XNNPack backend.

| API | Supported | Notes |
|-----|-----------|-------|
| `XNNPackDelegate({options})` | Yes | |
| `XNNPackDelegateOptions({numThreads})` | Yes | Default: 1 thread |
| `delete()` | Yes | Frees native resources |

## webOS-Specific Behavior

- The TFLite C API library (`/usr/lib/libtensorflowlite.so`) ships with the webOS TV firmware — no bundling is needed.
- `/usr/lib/libtensorflow-lite.so` (with a hyphen) is the C++ library and does **not** export the TFLite C API. This plugin uses `libtensorflowlite.so` (no hyphen).
- `FLUTTER_BUNDLE_PATH` environment variable is used to resolve the bundle path at runtime; falls back to the executable's parent directory.
