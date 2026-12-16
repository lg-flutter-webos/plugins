# API Reference — opencl_webos

## Features

- OpenCL platform and device discovery
- Context and command queue management
- OpenCL C kernel compilation and execution
- GPU buffer allocation, upload, and download
- 1-D NDRange kernel dispatch with typed arguments

## API Overview

### Classes

- **OpenCL** — Static entry point for platform discovery and context creation.
- **OpenCLPlatform** — Represents an OpenCL platform on the device.
- **OpenCLDevice** — Represents an OpenCL-capable device (GPU/CPU).
- **OpenCLContext** — Owns a context and command queue for a device.
- **OpenCLBuildResult** — Result of an OpenCL C program compilation.
- **OpenCLProgram** — A compiled OpenCL program.
- **OpenCLKernel** — An executable kernel from a compiled program.
- **OpenCLArg** — Kernel argument factory.
- **OpenCLBuffer** — A device memory buffer.

---

| Method | Returns | Description |
|---|---|---|
| `OpenCL.getPlatformVersion()` | `Future<String>` | Linux kernel version string (channel connectivity check) |
| `OpenCL.getPlatforms()` | `Future<List<OpenCLPlatform>>` | All OpenCL platforms on the device; empty if unavailable |
| `OpenCL.getDevices(platform, {deviceType})` | `Future<List<OpenCLDevice>>` | Devices on a platform; `deviceType`: `"GPU"`, `"CPU"`, `"ALL"` (default) |
| `OpenCL.createContext(device)` | `Future<OpenCLContext>` | Create context + command queue for a device |

## OpenCLPlatform

| Field | Type | Description |
|---|---|---|
| `platformId` | `int` | Opaque native handle |
| `name` | `String` | Platform name |
| `vendor` | `String` | Platform vendor |
| `version` | `String` | OpenCL version string |
| `profile` | `String` | `"FULL_PROFILE"` or `"EMBEDDED_PROFILE"` |

## OpenCLDevice

| Field | Type | Description |
|---|---|---|
| `deviceId` | `int` | Opaque native handle |
| `name` | `String` | Device name |
| `vendor` | `String` | Device vendor |
| `version` | `String` | OpenCL version |
| `driverVersion` | `String` | Driver version |
| `deviceType` | `String` | `"GPU"`, `"CPU"`, etc. |
| `computeUnits` | `int` | Number of compute units |
| `maxWorkGroupSize` | `int` | Maximum work-group size |
| `globalMemBytes` | `int` | Global memory in bytes |
| `localMemBytes` | `int` | Local memory in bytes |
| `maxClockMhz` | `int` | Maximum clock frequency (MHz) |

## OpenCLContext

Owns a `cl_context` and `cl_command_queue`. Release with `release()`.

| Method | Returns | Description |
|---|---|---|
| `buildProgram(source, {buildOptions})` | `Future<OpenCLBuildResult>` | Compile OpenCL C source; never throws on compile failure |
| `createBuffer({sizeBytes, flags})` | `Future<OpenCLBuffer>` | Allocate device buffer; `flags`: `"read_write"` (default), `"read_only"`, `"write_only"` |
| `release()` | `Future<void>` | Release `cl_context` and `cl_command_queue` |

## OpenCLBuildResult

| Field | Type | Description |
|---|---|---|
| `success` | `bool` | `true` if compilation succeeded |
| `buildLog` | `String` | Compiler output (warnings/errors) |
| `program` | `OpenCLProgram?` | Compiled program; `null` on failure |
| `programOrThrow` | `OpenCLProgram` | Returns `program` or throws `PlatformException(BUILD_FAILED)` |

## OpenCLProgram

| Method | Returns | Description |
|---|---|---|
| `createKernel(kernelName)` | `Future<OpenCLKernel>` | Create executable kernel by function name |
| `release()` | `Future<void>` | Release `cl_program` |

## OpenCLKernel

| Method | Returns | Description |
|---|---|---|
| `execute({globalWorkSize, args, localWorkSize})` | `Future<void>` | Enqueue NDRange and wait for completion |
| `release()` | `Future<void>` | Release `cl_kernel` |

## OpenCLArg

Kernel argument factories:

| Factory | OpenCL C type |
|---|---|
| `OpenCLArg.buffer(buf)` | `__global float*` (`cl_mem`) |
| `OpenCLArg.int32(n)` | `int` / `uint` |
| `OpenCLArg.float(v)` | `float` |
| `OpenCLArg.int64(n)` | `long` / `ulong` |
| `OpenCLArg.localMem(bytes)` | `__local` (size only) |

## OpenCLBuffer

| Method | Returns | Description |
|---|---|---|
| `write(data, {offset})` | `Future<void>` | Upload `List<double>` as float32 |
| `read({count, offset})` | `Future<List<double>>` | Download float32 values |
| `release()` | `Future<void>` | Release `cl_mem` |
| `bufferId` | `int` | Opaque native handle |
| `sizeBytes` | `int` | Allocated size in bytes |

## Error codes

| Code | Meaning |
|---|---|
| `OPENCL_UNAVAILABLE` | `libOpenCL.so.1` not found on this TV |
| `CL_ERROR` | OpenCL API error; `message` contains the error name |
| `INVALID_ARG` | Invalid argument from Dart |
| `BUILD_FAILED` | Kernel compilation failed; `details` contains the build log |
| `NULL_RESULT` | Native method returned null unexpectedly |
