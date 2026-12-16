// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

/// opencl_webos — GPU compute for Flutter on webOS TV.
/// Uses the Mali OpenCL runtime already present on the TV; no installation needed.
library opencl_webos;

import 'package:flutter/services.dart';

// ── Channel ───────────────────────────────────────────────────────────────────

const MethodChannel _channel = MethodChannel('opencl_webos');

// ── Top-level API ─────────────────────────────────────────────────────────────

/// Entry point for the opencl_webos plugin.
abstract final class OpenCL {
  OpenCL._();

  /// Returns the Linux kernel version string.
  /// Use this as a quick channel connectivity check before calling OpenCL APIs.
  static Future<String> getPlatformVersion() async {
    final v = await _channel.invokeMethod<String>('getPlatformVersion');
    return v ?? 'unknown';
  }

  /// Returns all OpenCL platforms found on the device.
  /// Returns an empty list when no ICD is registered (OpenCL unavailable).
  static Future<List<OpenCLPlatform>> getPlatforms() async {
    final raw = await _channel.invokeListMethod<Map>('getPlatforms');
    if (raw == null) return const [];
    return raw
        .map((m) => OpenCLPlatform._fromMap(Map<String, Object?>.from(m)))
        .toList(growable: false);
  }

  /// Returns OpenCL devices on [platform] matching [deviceType].
  /// [deviceType] must be one of: `"GPU"`, `"CPU"`, `"ACCELERATOR"`,
  /// `"DEFAULT"`, or `"ALL"` (default).
  static Future<List<OpenCLDevice>> getDevices(
    OpenCLPlatform platform, {
    String deviceType = 'ALL',
  }) async {
    final raw = await _channel.invokeListMethod<Map>('getDevices', {
      'platformId': platform.platformId,
      'deviceType': deviceType,
    });
    if (raw == null) return const [];
    return raw
        .map((m) => OpenCLDevice._fromMap(Map<String, Object?>.from(m)))
        .toList(growable: false);
  }

  /// Creates an OpenCL context and command queue for [device].
  /// Call [OpenCLContext.release] when done.
  static Future<OpenCLContext> createContext(OpenCLDevice device) async {
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'createContext',
      {'deviceId': device.deviceId},
    );
    if (raw == null) throw _noResult('createContext');
    final id = raw['contextId'];
    if (id == null) throw _noResult('createContext.contextId');
    return OpenCLContext._(id as int, device);
  }
}

// ── OpenCLPlatform ────────────────────────────────────────────────────────────

/// Represents one OpenCL platform (ICD entry) on the device.
class OpenCLPlatform {
  /// Opaque handle used internally. Do not persist across app restarts.
  final int platformId;
  final String name;
  final String vendor;

  /// Full OpenCL version string, e.g. `"OpenCL 3.0"`.
  final String version;

  /// `"FULL_PROFILE"` or `"EMBEDDED_PROFILE"`.
  final String profile;

  const OpenCLPlatform._({
    required this.platformId,
    required this.name,
    required this.vendor,
    required this.version,
    required this.profile,
  });

  factory OpenCLPlatform._fromMap(Map<String, Object?> m) {
    return OpenCLPlatform._(
      platformId: (m['platformId'] as num).toInt(),
      name: (m['name'] as String?) ?? '',
      vendor: (m['vendor'] as String?) ?? '',
      version: (m['version'] as String?) ?? '',
      profile: (m['profile'] as String?) ?? '',
    );
  }

  @override
  String toString() =>
      'OpenCLPlatform(id=$platformId, name=$name, vendor=$vendor, '
      'version=$version)';
}

// ── OpenCLDevice ──────────────────────────────────────────────────────────────

/// Represents one OpenCL compute device (e.g. the Mali GPU).
class OpenCLDevice {
  /// Opaque handle used internally.
  final int deviceId;
  final String name;
  final String vendor;
  final String version;
  final String driverVersion;

  /// `"GPU"`, `"CPU"`, `"ACCELERATOR"`, `"CUSTOM"`, or `"DEFAULT"`.
  final String deviceType;

  final int computeUnits;
  final int maxWorkGroupSize;
  final int globalMemBytes;
  final int localMemBytes;
  final int maxClockMhz;

  const OpenCLDevice._({
    required this.deviceId,
    required this.name,
    required this.vendor,
    required this.version,
    required this.driverVersion,
    required this.deviceType,
    required this.computeUnits,
    required this.maxWorkGroupSize,
    required this.globalMemBytes,
    required this.localMemBytes,
    required this.maxClockMhz,
  });

  factory OpenCLDevice._fromMap(Map<String, Object?> m) {
    return OpenCLDevice._(
      deviceId: (m['deviceId'] as num).toInt(),
      name: (m['name'] as String?) ?? '',
      vendor: (m['vendor'] as String?) ?? '',
      version: (m['version'] as String?) ?? '',
      driverVersion: (m['driverVersion'] as String?) ?? '',
      deviceType: (m['deviceType'] as String?) ?? '',
      computeUnits: (m['computeUnits'] as num?)?.toInt() ?? 0,
      maxWorkGroupSize: (m['maxWorkGroupSize'] as num?)?.toInt() ?? 0,
      globalMemBytes: (m['globalMemBytes'] as num?)?.toInt() ?? 0,
      localMemBytes: (m['localMemBytes'] as num?)?.toInt() ?? 0,
      maxClockMhz: (m['maxClockMhz'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  String toString() =>
      'OpenCLDevice(id=$deviceId, name=$name, type=$deviceType, '
      'CUs=$computeUnits, version=$version)';
}

// ── OpenCLContext ─────────────────────────────────────────────────────────────

/// Owns a `cl_context` and `cl_command_queue` for one device.
/// Must be released with [release] after all dependent objects are released.
class OpenCLContext {
  final int contextId;
  final OpenCLDevice device;

  bool _released = false;

  OpenCLContext._(this.contextId, this.device);

  /// Compiles [source] as an OpenCL C program.
  /// Returns an [OpenCLBuildResult] containing the program and build log.
  /// On failure [OpenCLBuildResult.success] is `false`; no exception is thrown.
  Future<OpenCLBuildResult> buildProgram(
    String source, {
    String buildOptions = '',
  }) async {
    _assertNotReleased('buildProgram');
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'buildProgram',
      {'contextId': contextId, 'source': source, 'buildOptions': buildOptions},
    );
    if (raw == null) throw _noResult('buildProgram');

    final status = raw['buildStatus'] as String? ?? 'error';
    final log = raw['buildLog'] as String? ?? '';
    final errStr = raw['error'] as String? ?? '';
    final progIdRaw = raw['programId'];

    if (status != 'success' || progIdRaw == null) {
      return OpenCLBuildResult._(
        success: false,
        buildLog: log.isEmpty ? errStr : log,
        program: null,
      );
    }
    return OpenCLBuildResult._(
      success: true,
      buildLog: log,
      program: OpenCLProgram._((progIdRaw as num).toInt(), this),
    );
  }

  /// Allocates a device-side buffer of [sizeBytes] bytes.
  /// [flags] must be `"read_write"` (default), `"read_only"`, or `"write_only"`.
  Future<OpenCLBuffer> createBuffer({
    required int sizeBytes,
    String flags = 'read_write',
  }) async {
    _assertNotReleased('createBuffer');
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'createBuffer',
      {'contextId': contextId, 'sizeBytes': sizeBytes, 'flags': flags},
    );
    if (raw == null) throw _noResult('createBuffer');
    final id = raw['bufferId'];
    if (id == null) throw _noResult('createBuffer.bufferId');
    return OpenCLBuffer._((id as num).toInt(), this, sizeBytes);
  }

  /// Releases the underlying `cl_context` and `cl_command_queue`.
  Future<void> release() async {
    if (_released) return;
    _released = true;
    await _channel.invokeMethod<void>('releaseContext', {
      'contextId': contextId,
    });
  }

  void _assertNotReleased(String method) {
    if (_released) {
      throw StateError(
        'OpenCLContext($contextId): cannot call $method after release()',
      );
    }
  }

  @override
  String toString() => 'OpenCLContext(id=$contextId, device=${device.name})';
}

// ── OpenCLBuildResult ─────────────────────────────────────────────────────────

/// Result of [OpenCLContext.buildProgram].
class OpenCLBuildResult {
  final bool success;

  /// Compiler output (warnings and errors from `clBuildProgram`).
  final String buildLog;

  /// The compiled program. `null` when [success] is `false`.
  final OpenCLProgram? program;

  const OpenCLBuildResult._({
    required this.success,
    required this.buildLog,
    required this.program,
  });

  /// Returns [program] or throws [PlatformException] when [success] is `false`.
  OpenCLProgram get programOrThrow {
    if (!success) {
      throw PlatformException(
        code: 'BUILD_FAILED',
        message: 'OpenCL build failed',
        details: buildLog,
      );
    }
    return program!;
  }

  @override
  String toString() =>
      'OpenCLBuildResult(success=$success, log=${buildLog.length} chars)';
}

// ── OpenCLProgram ─────────────────────────────────────────────────────────────

/// A compiled OpenCL program. Obtained from [OpenCLContext.buildProgram].
/// Call [release] when done.
class OpenCLProgram {
  final int programId;

  final OpenCLContext _ctx;
  bool _released = false;

  OpenCLProgram._(this.programId, this._ctx);

  /// Creates an executable kernel from the function named [kernelName].
  Future<OpenCLKernel> createKernel(String kernelName) async {
    _assertNotReleased('createKernel');
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'createKernel',
      {'programId': programId, 'kernelName': kernelName},
    );
    if (raw == null) throw _noResult('createKernel');
    final id = raw['kernelId'];
    if (id == null) throw _noResult('createKernel.kernelId');
    return OpenCLKernel._((id as num).toInt(), _ctx);
  }

  /// Releases the underlying `cl_program`.
  Future<void> release() async {
    if (_released) return;
    _released = true;
    await _channel.invokeMethod<void>('releaseProgram', {
      'programId': programId,
    });
  }

  void _assertNotReleased(String method) {
    if (_released) {
      throw StateError(
        'OpenCLProgram($programId): cannot call $method after release()',
      );
    }
  }

  @override
  String toString() => 'OpenCLProgram(id=$programId)';
}

// ── OpenCLKernel ──────────────────────────────────────────────────────────────

/// A ready-to-execute OpenCL kernel. Obtained from [OpenCLProgram.createKernel].
/// Call [release] when done.
class OpenCLKernel {
  final int kernelId;

  final OpenCLContext _ctx;
  bool _released = false;

  OpenCLKernel._(this.kernelId, this._ctx);

  /// Executes the kernel over [globalWorkSize] work items and waits for completion.
  /// Pass [localWorkSize] to fix the work-group size; `0` lets the driver choose.
  Future<void> execute({
    required int globalWorkSize,
    required List<OpenCLArg> args,
    int localWorkSize = 0,
  }) async {
    _assertNotReleased('execute');
    await _channel.invokeMethod<void>('executeKernel', {
      'contextId': _ctx.contextId,
      'kernelId': kernelId,
      'globalWorkSize': globalWorkSize,
      'localWorkSize': localWorkSize,
      'args': args.map((a) => a._toMap()).toList(growable: false),
    });
  }

  /// Releases the underlying `cl_kernel`.
  Future<void> release() async {
    if (_released) return;
    _released = true;
    await _channel.invokeMethod<void>('releaseKernel', {'kernelId': kernelId});
  }

  void _assertNotReleased(String method) {
    if (_released) {
      throw StateError(
        'OpenCLKernel($kernelId): cannot call $method after release()',
      );
    }
  }

  @override
  String toString() => 'OpenCLKernel(id=$kernelId)';
}

// ── OpenCLArg ─────────────────────────────────────────────────────────────────

/// A single argument passed to [OpenCLKernel.execute].
///
/// Use the named constructors:
/// - [OpenCLArg.buffer]   — `__global` buffer (`cl_mem`)
/// - [OpenCLArg.int32]    — 32-bit integer scalar
/// - [OpenCLArg.float]    — 32-bit float scalar
/// - [OpenCLArg.int64]    — 64-bit integer scalar
/// - [OpenCLArg.localMem] — `__local` memory allocation (size in bytes)
sealed class OpenCLArg {
  const OpenCLArg._();

  factory OpenCLArg.buffer(OpenCLBuffer buf) = _BufArg;
  factory OpenCLArg.int32(int value) = _Int32Arg;
  factory OpenCLArg.float(double value) = _FloatArg;
  factory OpenCLArg.int64(int value) = _Int64Arg;
  factory OpenCLArg.localMem(int sizeBytes) = _LocalArg;

  Map<String, Object?> _toMap();
}

final class _BufArg extends OpenCLArg {
  final OpenCLBuffer _buf;
  const _BufArg(this._buf) : super._();
  @override
  Map<String, Object?> _toMap() => {'bufferId': _buf.bufferId};
}

final class _Int32Arg extends OpenCLArg {
  final int _v;
  const _Int32Arg(this._v) : super._();
  @override
  Map<String, Object?> _toMap() => {'int32': _v};
}

final class _FloatArg extends OpenCLArg {
  final double _v;
  const _FloatArg(this._v) : super._();
  @override
  Map<String, Object?> _toMap() => {'float': _v};
}

final class _Int64Arg extends OpenCLArg {
  final int _v;
  const _Int64Arg(this._v) : super._();
  @override
  Map<String, Object?> _toMap() => {'int64': _v};
}

final class _LocalArg extends OpenCLArg {
  final int _bytes;
  const _LocalArg(this._bytes) : super._();
  @override
  Map<String, Object?> _toMap() => {'localBytes': _bytes};
}

// ── OpenCLBuffer ──────────────────────────────────────────────────────────────

/// A device-side buffer. Obtained from [OpenCLContext.createBuffer].
/// Call [release] when done.
class OpenCLBuffer {
  final int bufferId;

  /// Buffer capacity in bytes as allocated.
  final int sizeBytes;

  final OpenCLContext _ctx;
  bool _released = false;

  OpenCLBuffer._(this.bufferId, this._ctx, this.sizeBytes);

  /// Uploads [data] (float32 values) to the buffer.
  /// Each element in [data] must be a [double]; non-double values are treated as 0.0.
  Future<void> write(List<double> data, {int offset = 0}) async {
    _assertNotReleased('write');
    await _channel.invokeMethod<void>('writeBuffer', {
      'contextId': _ctx.contextId,
      'bufferId': bufferId,
      'data': data,
      'offset': offset,
    });
  }

  /// Downloads [count] float32 values from the buffer as [double]s.
  Future<List<double>> read({required int count, int offset = 0}) async {
    _assertNotReleased('read');
    final raw = await _channel.invokeListMethod<double>('readBuffer', {
      'contextId': _ctx.contextId,
      'bufferId': bufferId,
      'count': count,
      'offset': offset,
    });
    return raw ?? const [];
  }

  /// Releases the underlying `cl_mem` object.
  Future<void> release() async {
    if (_released) return;
    _released = true;
    await _channel.invokeMethod<void>('releaseBuffer', {'bufferId': bufferId});
  }

  void _assertNotReleased(String method) {
    if (_released) {
      throw StateError(
        'OpenCLBuffer($bufferId): cannot call $method after release()',
      );
    }
  }

  @override
  String toString() => 'OpenCLBuffer(id=$bufferId, sizeBytes=$sizeBytes)';
}

// ── Internal helpers ──────────────────────────────────────────────────────────

PlatformException _noResult(String method) => PlatformException(
  code: 'NULL_RESULT',
  message: 'opencl_webos: $method returned null',
);
