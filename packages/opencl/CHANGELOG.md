## 1.0.0

Initial release. Validated on real webOS TV hardware (Mali-G510, OpenCL 3.0
FULL_PROFILE). End-to-end vector-addition test: 1024 elements, 100% correct,
126 ms total pipeline time (debug build).

### Platform & device discovery
`OpenCL.getPlatforms()`, `OpenCL.getDevices()` — returns platform name,
vendor, OpenCL version, device name, device type, compute units, clock,
and memory.

### Context management
`OpenCL.createContext()` creates a `cl_context` and `cl_command_queue`
together. `OpenCLContext.release()` cleans up both.

### Program compilation
`OpenCLContext.buildProgram()` compiles an OpenCL C source string via
`clBuildProgram`. Returns build status and the full compiler log.

### Kernel execution
`OpenCLProgram.createKernel()`, `OpenCLKernel.execute()`. Supports
`__global` buffer args, 32-bit integer scalars, 32-bit float scalars,
64-bit integer scalars, and `__local` memory allocations.
Blocks until `clFinish()` returns.

### Buffer I/O
`OpenCLContext.createBuffer()`, `OpenCLBuffer.write()`,
`OpenCLBuffer.read()`, `OpenCLBuffer.release()`.
Transfers `float32` arrays between Dart and device memory.

### Build strategy
Bundles Khronos OpenCL 3.0 headers (Apache-2.0) and a pre-built ARM32
linker stub (`webos/opencl_stubs/libOpenCL.so`, SONAME=libOpenCL.so.1).
Linked with `--no-as-needed` to emit `DT_NEEDED: libOpenCL.so.1`.
At runtime the stub is superseded by `/usr/lib/libOpenCL.so.1` +
`/usr/lib/libmali.so`. No SDK modification required.

No Luna / LS2 — all functionality uses the OpenCL C API directly.
No Yocto changes — the TV runtime is sufficient.
Requires Flutter 3.0+, Dart 3.0+ (uses `sealed class`).
