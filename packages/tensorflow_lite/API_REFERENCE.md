# API Reference — tensorflow_lite_webos

## Features

- TFLite inference via system-resident `libtensorflow-lite.so` — no bundled binaries
- Model loading from asset, file path, or in-memory buffer
- Single and multiple input/output inference
- Delegate selection with graceful fallback (NPU → GPU → XNNPACK → CPU)
- Full tensor metadata: name, type, shape, byte size

## API Overview

### Classes

- **TFLiteWebosInterpreter** — Main class for loading models and running inference.
- **TFLiteWebosInterpreterOptions** — Configuration options for interpreter creation.
- **TFLiteWebosTensorInfo** — Tensor metadata (name, type, shape, size).
- **TFLiteWebosTensor** — Tensor with raw data access.

### Enums

- **Delegate** — Acceleration delegate selection.
- **TensorType** — TFLite tensor element type.

---

## TFLiteWebosInterpreter

Main class for running TFLite inference on webOS.

### Factories

| Method | Description |
|---|---|
| `TFLiteWebosInterpreter.fromAsset(assetName, {options})` | Load model from a Flutter asset (preferred) |
| `TFLiteWebosInterpreter.fromFile(modelPath, {options})` | Load model from an absolute file path |
| `TFLiteWebosInterpreter.fromBuffer(modelData, {options})` | Load model from a `Uint8List` byte buffer |

### Inference

| Method | Description |
|---|---|
| `run(input, output)` | Single input/output inference; writes results into `output` in-place |
| `runForMultipleInputs(inputs, outputs)` | Multiple inputs (`List<Object>`), multiple outputs (`Map<int, Object>`) |

`input` / `output` accept: `Float32List`, `Int32List`, `Uint8List`, `Int8List`, `Int16List`, `List<double>`, `List<int>`, or nested `List`.

### Tensor management

| Method | Returns | Description |
|---|---|---|
| `getInputTensorCount()` | `Future<int>` | Number of input tensors |
| `getOutputTensorCount()` | `Future<int>` | Number of output tensors |
| `getInputTensorInfo(index)` | `Future<TFLiteWebosTensorInfo>` | Metadata for input tensor at index |
| `getOutputTensorInfo(index)` | `Future<TFLiteWebosTensorInfo>` | Metadata for output tensor at index |
| `resizeInputTensor(index, newShape)` | `Future<void>` | Resize input tensor and re-allocate |
| `allocateTensors()` | `Future<void>` | Explicitly re-allocate tensors |

### Lifecycle

| Method | Description |
|---|---|
| `close()` | Release native resources; must be called when done |

---

## TFLiteWebosInterpreterOptions

| Field | Type | Default | Description |
|---|---|---|---|
| `delegate` | `Delegate` | `Delegate.auto` | Acceleration delegate |
| `numThreads` | `int` | `-1` | CPU thread count; `-1` = auto |

---

## Delegate

```dart
enum Delegate { auto, npu, gpu, xnnpack, cpu }
```

| Value | Behaviour |
|---|---|
| `auto` | Progressive fallback: NPU → GPU → XNNPACK → CPU |
| `npu` | webOS NPU delegate; falls back to CPU if unavailable |
| `gpu` | GPU V2 delegate; falls back to CPU if unavailable |
| `xnnpack` | XNNPACK delegate; falls back to CPU if unavailable |
| `cpu` | CPU only |

The plugin never crashes when a delegate is unavailable — it always falls back gracefully.

---

## TFLiteWebosTensorInfo

Metadata returned before inference (no data).

| Field | Type | Description |
|---|---|---|
| `name` | `String` | Tensor name from the model |
| `type` | `TensorType` | Element type |
| `shape` | `List<int>` | Tensor dimensions, e.g. `[1, 224, 224, 3]` |
| `numBytes` | `int` | Total byte size |
| `numElements` | `int` | Product of all shape dimensions |

---

## TFLiteWebosTensor

Tensor with raw data (returned from inference internals).

| Method | Returns | Description |
|---|---|---|
| `asFloat32List()` | `Float32List` | Reinterpret buffer as float32 |
| `asInt32List()` | `Int32List` | Reinterpret buffer as int32 |
| `asInt8List()` | `Int8List` | Reinterpret buffer as int8 |
| `asUint8List()` | `Uint8List` | Raw bytes |
| `asInt16List()` | `Int16List` | Reinterpret buffer as int16 |

---

## TensorType

Mirrors `TfLiteType` from the TFLite C API.

```dart
enum TensorType {
  noType, float32, int32, uint8, int64, string, boolean,
  int16, complex64, int8, float16, float64, complex128,
  uint64, resource, variant, uint32, uint16, int4
}
```

| Method | Description |
|---|---|
| `TensorType.fromValue(int)` | Look up by raw `TfLiteType` integer value |
