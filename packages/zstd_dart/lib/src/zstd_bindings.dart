// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// zstd_bindings.dart — FFI bindings to the zstd C API.
// Uses explicit DynamicLibrary.lookup() (compatible with webOS Flutter fork).
//
// @IntPtr() is used for size_t: maps to 4 bytes on ARM32, 8 bytes on ARM64.
// ZSTD_getFrameContentSize returns unsigned long long → Uint64 (always 8 bytes).

import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'zstd_loader.dart';

// ── Opaque context types ──────────────────────────────────────────────────────

final class ZSTD_DCtx extends Opaque {}

final class ZSTD_CCtx extends Opaque {}

// ── Streaming buffer structs ──────────────────────────────────────────────────
// ARM32: void*(4) + size_t(4) + size_t(4) = 12 bytes
// ARM64: void*(8) + size_t(8) + size_t(8) = 24 bytes

final class ZSTD_inBuffer extends Struct {
  external Pointer<Void> src;
  @IntPtr()
  external int size;
  @IntPtr()
  external int pos;
}

final class ZSTD_outBuffer extends Struct {
  external Pointer<Void> dst;
  @IntPtr()
  external int size;
  @IntPtr()
  external int pos;
}

// ── Constants ─────────────────────────────────────────────────────────────────

const int zstdEContinue = 0;
const int zstdEFlush = 1;
const int zstdEEnd = 2;

/// Parameter id for ZSTD_CCtx_setParameter to set compression level.
const int zstdCCompressionLevel = 100;

// ── Typedefs ──────────────────────────────────────────────────────────────────

typedef _ZSTD_versionNumber_native = Uint32 Function();
typedef _ZSTD_versionNumber_dart = int Function();

typedef _ZSTD_versionString_native = Pointer<Utf8> Function();
typedef _ZSTD_versionString_dart = Pointer<Utf8> Function();

typedef _ZSTD_minCLevel_native = Int32 Function();
typedef _ZSTD_minCLevel_dart = int Function();

typedef _ZSTD_maxCLevel_native = Int32 Function();
typedef _ZSTD_maxCLevel_dart = int Function();

typedef _ZSTD_compressBound_native = IntPtr Function(IntPtr srcSize);
typedef _ZSTD_compressBound_dart = int Function(int srcSize);

typedef _ZSTD_compress_native = IntPtr Function(
  Pointer<Void> dst,
  IntPtr dstCap,
  Pointer<Void> src,
  IntPtr srcSize,
  Int32 level,
);
typedef _ZSTD_compress_dart = int Function(
  Pointer<Void> dst,
  int dstCap,
  Pointer<Void> src,
  int srcSize,
  int level,
);

typedef _ZSTD_getFrameContentSize_native = Uint64 Function(
  Pointer<Void> src,
  IntPtr srcSize,
);
typedef _ZSTD_getFrameContentSize_dart = int Function(
  Pointer<Void> src,
  int srcSize,
);

typedef _ZSTD_decompress_native = IntPtr Function(
  Pointer<Void> dst,
  IntPtr dstCap,
  Pointer<Void> src,
  IntPtr srcSize,
);
typedef _ZSTD_decompress_dart = int Function(
  Pointer<Void> dst,
  int dstCap,
  Pointer<Void> src,
  int srcSize,
);

typedef _ZSTD_isError_native = Uint32 Function(IntPtr code);
typedef _ZSTD_isError_dart = int Function(int code);

typedef _ZSTD_getErrorName_native = Pointer<Utf8> Function(IntPtr code);
typedef _ZSTD_getErrorName_dart = Pointer<Utf8> Function(int code);

typedef _ZSTD_createDCtx_native = Pointer<ZSTD_DCtx> Function();
typedef _ZSTD_createDCtx_dart = Pointer<ZSTD_DCtx> Function();

typedef _ZSTD_freeDCtx_native = IntPtr Function(Pointer<ZSTD_DCtx> dctx);
typedef _ZSTD_freeDCtx_dart = int Function(Pointer<ZSTD_DCtx> dctx);

typedef _ZSTD_decompressStream_native = IntPtr Function(
  Pointer<ZSTD_DCtx> dctx,
  Pointer<ZSTD_outBuffer> output,
  Pointer<ZSTD_inBuffer> input,
);
typedef _ZSTD_decompressStream_dart = int Function(
  Pointer<ZSTD_DCtx> dctx,
  Pointer<ZSTD_outBuffer> output,
  Pointer<ZSTD_inBuffer> input,
);

typedef _ZSTD_createCCtx_native = Pointer<ZSTD_CCtx> Function();
typedef _ZSTD_createCCtx_dart = Pointer<ZSTD_CCtx> Function();

typedef _ZSTD_freeCCtx_native = IntPtr Function(Pointer<ZSTD_CCtx> cctx);
typedef _ZSTD_freeCCtx_dart = int Function(Pointer<ZSTD_CCtx> cctx);

typedef _ZSTD_CCtx_setParameter_native = IntPtr Function(
  Pointer<ZSTD_CCtx> cctx,
  Int32 param,
  Int32 value,
);
typedef _ZSTD_CCtx_setParameter_dart = int Function(
  Pointer<ZSTD_CCtx> cctx,
  int param,
  int value,
);

typedef _ZSTD_compressStream2_native = IntPtr Function(
  Pointer<ZSTD_CCtx> cctx,
  Pointer<ZSTD_outBuffer> output,
  Pointer<ZSTD_inBuffer> input,
  Int32 endOp,
);
typedef _ZSTD_compressStream2_dart = int Function(
  Pointer<ZSTD_CCtx> cctx,
  Pointer<ZSTD_outBuffer> output,
  Pointer<ZSTD_inBuffer> input,
  int endOp,
);

// ── Bound functions ───────────────────────────────────────────────────────────

final ZSTD_versionNumber = zstdLib
    .lookupFunction<_ZSTD_versionNumber_native, _ZSTD_versionNumber_dart>(
      'ZSTD_versionNumber',
    );

final ZSTD_versionString = zstdLib
    .lookupFunction<_ZSTD_versionString_native, _ZSTD_versionString_dart>(
      'ZSTD_versionString',
    );

final ZSTD_minCLevel = zstdLib
    .lookupFunction<_ZSTD_minCLevel_native, _ZSTD_minCLevel_dart>(
      'ZSTD_minCLevel',
    );

final ZSTD_maxCLevel = zstdLib
    .lookupFunction<_ZSTD_maxCLevel_native, _ZSTD_maxCLevel_dart>(
      'ZSTD_maxCLevel',
    );

final ZSTD_compressBound = zstdLib
    .lookupFunction<_ZSTD_compressBound_native, _ZSTD_compressBound_dart>(
      'ZSTD_compressBound',
    );

final ZSTD_compress = zstdLib
    .lookupFunction<_ZSTD_compress_native, _ZSTD_compress_dart>(
      'ZSTD_compress',
    );

final ZSTD_getFrameContentSize = zstdLib
    .lookupFunction<
      _ZSTD_getFrameContentSize_native,
      _ZSTD_getFrameContentSize_dart
    >('ZSTD_getFrameContentSize');

final ZSTD_decompress = zstdLib
    .lookupFunction<_ZSTD_decompress_native, _ZSTD_decompress_dart>(
      'ZSTD_decompress',
    );

final ZSTD_isError = zstdLib
    .lookupFunction<_ZSTD_isError_native, _ZSTD_isError_dart>('ZSTD_isError');

final ZSTD_getErrorName = zstdLib
    .lookupFunction<_ZSTD_getErrorName_native, _ZSTD_getErrorName_dart>(
      'ZSTD_getErrorName',
    );

final ZSTD_createDCtx = zstdLib
    .lookupFunction<_ZSTD_createDCtx_native, _ZSTD_createDCtx_dart>(
      'ZSTD_createDCtx',
    );

final ZSTD_freeDCtx = zstdLib
    .lookupFunction<_ZSTD_freeDCtx_native, _ZSTD_freeDCtx_dart>(
      'ZSTD_freeDCtx',
    );

final ZSTD_decompressStream = zstdLib
    .lookupFunction<_ZSTD_decompressStream_native, _ZSTD_decompressStream_dart>(
      'ZSTD_decompressStream',
    );

final ZSTD_createCCtx = zstdLib
    .lookupFunction<_ZSTD_createCCtx_native, _ZSTD_createCCtx_dart>(
      'ZSTD_createCCtx',
    );

final ZSTD_freeCCtx = zstdLib
    .lookupFunction<_ZSTD_freeCCtx_native, _ZSTD_freeCCtx_dart>(
      'ZSTD_freeCCtx',
    );

final ZSTD_CCtx_setParameter = zstdLib
    .lookupFunction<
      _ZSTD_CCtx_setParameter_native,
      _ZSTD_CCtx_setParameter_dart
    >('ZSTD_CCtx_setParameter');

final ZSTD_compressStream2 = zstdLib
    .lookupFunction<_ZSTD_compressStream2_native, _ZSTD_compressStream2_dart>(
      'ZSTD_compressStream2',
    );
