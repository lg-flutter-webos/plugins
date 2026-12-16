# API Reference — zstd_dart_webos

> **Note:** For standard API documentation, see [zstd_dart on pub.dev](https://pub.dev/documentation/zstd_dart/latest/).
> This document covers webOS-specific behavior only.

## Features

- One-shot compression and decompression via `ZstdCodec`
- Streaming compression via `ZstdStreamEncoder`
- Streaming decompression via `ZstdStreamDecoder`
- Library version query via `ZstdVersion`

## Overview

This package provides the webOS platform implementation of `zstd_dart`. It loads the zstd native library lazily on first use — no explicit initialisation call is required.

## Supported APIs

| API | Supported | Notes |
|-----|-----------|-------|
| `ZstdVersion.number` | Yes | Returns version as integer (major×10000 + minor×100 + patch) |
| `ZstdVersion.string` | Yes | Returns dotted version string e.g. `"1.5.5"` |
| `ZstdCodec.compress(Uint8List, {level})` | Yes | Default level: 3 |
| `ZstdCodec.decompress(Uint8List, {maxOutputBytes})` | Yes | Default max: 64 MiB |
| `ZstdStreamEncoder({level})` | Yes | |
| `ZstdStreamEncoder.compress(Uint8List)` | Yes | |
| `ZstdStreamEncoder.end()` | Yes | Flushes and finalises the frame |
| `ZstdStreamEncoder.reset()` | Yes | Starts a new stream on the same encoder |
| `ZstdStreamEncoder.dispose()` | Yes | Frees native resources |
| `ZstdStreamDecoder()` | Yes | |
| `ZstdStreamDecoder.feed(Uint8List)` | Yes | |
| `ZstdStreamDecoder.finish()` | Yes | Validates frame completion |
| `ZstdStreamDecoder.reset()` | Yes | |
| `ZstdStreamDecoder.dispose()` | Yes | Frees native resources |
| `ZstdStreamDecoder.isFrameComplete` | Yes | `true` after a complete frame is decoded |
| `ZstdException` | Yes | Thrown on corrupt or invalid data |
| `ZstdStreamException` | Yes | Thrown on streaming errors or use after dispose |

## webOS-Specific Behavior

- Library resolution order (first success wins):
  1. `/usr/lib/libzstd.so.1` — system library shipped with webOS TV firmware (preferred)
  2. `$FLUTTER_BUNDLE_PATH/lib/libzstd.so` — bundled fallback compiled from zstd C sources
  3. `libzstd.so` — bare name via `LD_LIBRARY_PATH` or rpath
- On ARM32 devices, NEON SIMD is disabled in the bundled library to prevent heap corruption under `-mfloat-abi=softfp`.
- webOS reports `Platform.operatingSystem` as `"android"` — `Platform.isLinux` is not used for platform detection.
