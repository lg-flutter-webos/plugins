## 1.0.0

* Initial release.
* Implements the full `FlutterOnnxruntimePlatform` interface (12 methods) on webOS.
* Loads `/usr/lib/libonnxruntime.so.1` (v1.15.0) from the webOS system firmware — no bundling required.
* Session lifecycle: `createSession`, `closeSession`, `getMetadata`, `getInputInfo`, `getOutputInfo`.
* Inference: `runInference` with CPU execution provider.
* Tensor management: `createOrtValue`, `convertOrtValue`, `getOrtValueData`, `releaseOrtValue`.
* Supports data types: `float32`, `int32`, `int64`, `uint8`, `bool`, `string`.
* Optional `initOnnxruntimeWebos()` helper for early library-presence check.
