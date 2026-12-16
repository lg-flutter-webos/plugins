## 1.0.0

* Initial release.
* Model loading from file, asset, and in-memory buffer.
* Float32, Int8, UInt8, Int16, Int32 tensor types.
* Single and multiple input/output inference.
* Delegate strategy: NPU → GPU → XNNPACK → CPU with graceful fallback.
* Tensor metadata (name, type, shape, numBytes).
* Input tensor resize and explicit allocateTensors support.
* No bundled binaries — uses webOS platform-provided TFLite runtime.
