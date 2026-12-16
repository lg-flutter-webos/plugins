// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// zstd_api.dart — public API: ZstdVersion, ZstdCodec, ZstdStreamEncoder,
// ZstdStreamDecoder, ZstdException, ZstdStreamException.
// Uses zstd_bindings.dart (explicit DynamicLibrary.open) instead of @Native.

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'zstd_bindings.dart';

// ── Compression level validation (cached) ────────────────────────────────────
// ZSTD_minCLevel / ZSTD_maxCLevel return compile-time constants. Cache them so
// we avoid two FFI round-trips on every compress call.

int? _minLevel;
int? _maxLevel;

void _validateCompressionLevel(int level) {
  if (_minLevel == null) {
    _minLevel = ZSTD_minCLevel();
    _maxLevel = ZSTD_maxCLevel();
  }
  if (level < _minLevel! || level > _maxLevel!) {
    throw ArgumentError.value(
      level,
      'level',
      'must be between $_minLevel and $_maxLevel',
    );
  }
}

// ── Internal helpers ──────────────────────────────────────────────────────────

// Sentinels returned by ZSTD_getFrameContentSize (interpreted as signed int64).
const _contentSizeUnknown = -1; // 0xFFFFFFFFFFFFFFFF
const _contentSizeError = -2; // 0xFFFFFFFFFFFFFFFE

Uint8List _growOutputBuffer(
  Uint8List buffer,
  int usedLength,
  int requiredLength,
  int maximumLength,
) {
  var nextLength = buffer.isEmpty ? 1 : buffer.length;
  while (nextLength < requiredLength) {
    nextLength = nextLength > maximumLength ~/ 2
        ? maximumLength
        : nextLength * 2;
  }
  final grown = Uint8List(nextLength);
  grown.setRange(0, usedLength, buffer);
  return grown;
}

// ── Exceptions ────────────────────────────────────────────────────────────────

/// Thrown when a zstd operation fails.
class ZstdException implements Exception {
  final String message;
  const ZstdException(this.message);
  @override
  String toString() => 'ZstdException: $message';
}

/// Thrown when a streaming zstd operation fails.
class ZstdStreamException extends ZstdException {
  const ZstdStreamException(super.message);
  @override
  String toString() => 'ZstdStreamException: $message';
}

// ── Version ───────────────────────────────────────────────────────────────────

/// Information about the loaded zstd library.
abstract final class ZstdVersion {
  /// Version as integer: major*10000 + minor*100 + patch.
  static int get number {
    final n = ZSTD_versionNumber();
    return n;
  }

  /// Version as dotted string, e.g. "1.5.5".
  static String get string {
    // ZSTD_versionString returns a static C string — safe to toDartString().
    final s = ZSTD_versionString().toDartString();
    return s;
  }
}

// ── One-shot codec ────────────────────────────────────────────────────────────

/// One-shot zstd compression and decompression.
class ZstdCodec {
  /// Compresses [input] at [level] (default 3).
  static Uint8List compress(Uint8List input, {int level = 3}) {
    _validateCompressionLevel(level);

    final srcSize = input.length;
    final bound = ZSTD_compressBound(srcSize);

    final src = calloc<Uint8>(srcSize);
    final dst = calloc<Uint8>(bound);
    try {
      if (srcSize > 0) src.asTypedList(srcSize).setAll(0, input);

      final result = ZSTD_compress(
        dst.cast(),
        bound,
        src.cast(),
        srcSize,
        level,
      );

      if (ZSTD_isError(result) != 0) {
        final msg = ZSTD_getErrorName(result).toDartString();
        throw ZstdException(msg);
      }
      return Uint8List.fromList(dst.asTypedList(result));
    } finally {
      calloc.free(src);
      calloc.free(dst);
    }
  }

  /// Decompresses [input]. [maxOutputBytes] caps output size (default 64 MiB).
  /// Throws [ZstdException] on corrupt or oversized data.
  static Uint8List decompress(
    Uint8List input, {
    int maxOutputBytes = ZstdStreamDecoder.defaultMaxDecompressedMessageSize,
  }) {
    if (maxOutputBytes <= 0) {
      throw ArgumentError.value(
        maxOutputBytes,
        'maxOutputBytes',
        'must be greater than zero',
      );
    }
    if (input.isEmpty) {
      return Uint8List(0);
    }

    final srcSize = input.length;
    final src = calloc<Uint8>(srcSize);
    try {
      src.asTypedList(srcSize).setAll(0, input);

      final contentSize = ZSTD_getFrameContentSize(src.cast(), srcSize);

      if (contentSize == _contentSizeError) {
        throw const ZstdException('Not valid zstd data');
      }
      if (contentSize == _contentSizeUnknown) {
        return _decompressUnknownSize(src, srcSize, maxOutputBytes);
      }
      if (contentSize > maxOutputBytes) {
        throw ZstdException(
          'Decompressed output exceeds the $maxOutputBytes byte limit',
        );
      }

      final dst = calloc<Uint8>(contentSize);
      try {
        final result = ZSTD_decompress(
          dst.cast(),
          contentSize,
          src.cast(),
          srcSize,
        );

        if (ZSTD_isError(result) != 0) {
          final msg = ZSTD_getErrorName(result).toDartString();
          throw ZstdException(msg);
        }
        return Uint8List.fromList(dst.asTypedList(result));
      } finally {
        calloc.free(dst);
      }
    } finally {
      calloc.free(src);
    }
  }

  static Uint8List _decompressUnknownSize(
    Pointer<Uint8> source,
    int sourceLength,
    int maxOutputBytes,
  ) {
    final context = ZSTD_createDCtx();

    if (context == nullptr) {
      throw const ZstdException('Failed to create decompression context');
    }

    const nativeOutputSize = ZstdStreamDecoder._nativeOutputSize;
    // Cap native output buffer at maxOutputBytes so we don't over-allocate
    // for small limits (matches upstream zstd_dart behaviour).
    final actualOutputSize = maxOutputBytes < nativeOutputSize
        ? maxOutputBytes
        : nativeOutputSize;
    final nativeOutput = calloc<Uint8>(actualOutputSize);
    final input = calloc<ZSTD_inBuffer>();
    final output = calloc<ZSTD_outBuffer>();
    try {
      input.ref
        ..src = source.cast()
        ..size = sourceLength
        ..pos = 0;
      output.ref
        ..dst = nativeOutput.cast()
        ..size = actualOutputSize
        ..pos = 0;

      var decoded = Uint8List(actualOutputSize);
      var decodedLength = 0;
      var result = 1;
      var iteration = 0;

      while (true) {
        iteration++;
        final inputPosition = input.ref.pos;
        output.ref.pos = 0;

        result = ZSTD_decompressStream(context, output, input);

        if (ZSTD_isError(result) != 0) {
          final msg = ZSTD_getErrorName(result).toDartString();
          throw ZstdException(msg);
        }
        final produced = output.ref.pos;
        if (decodedLength + produced > maxOutputBytes) {
          throw ZstdException(
            'Decompressed output exceeds the $maxOutputBytes byte limit',
          );
        }
        final requiredLength = decodedLength + produced;
        if (requiredLength > decoded.length) {
          decoded = _growOutputBuffer(
            decoded,
            decodedLength,
            requiredLength,
            maxOutputBytes,
          );
        }
        if (produced > 0) {
          decoded.setRange(
            decodedLength,
            requiredLength,
            nativeOutput.asTypedList(produced),
          );
          decodedLength = requiredLength;
        }
        if (result == 0 && input.ref.pos == input.ref.size) break;
        if (input.ref.pos == input.ref.size && produced < actualOutputSize) {
          break;
        }
        if (input.ref.pos == inputPosition && produced == 0) {
          throw const ZstdException('Decoder made no progress');
        }
      }
      if (result != 0) throw const ZstdException('Truncated zstd frame');
      return Uint8List.sublistView(decoded, 0, decodedLength);
    } finally {
      calloc.free(output);
      calloc.free(input);
      calloc.free(nativeOutput);
      ZSTD_freeDCtx(context);
    }
  }
}

// ── Streaming encoder ─────────────────────────────────────────────────────────

/// Stateful zstd stream encoder. Call [dispose] when done.
class ZstdStreamEncoder {
  static const int defaultMaxCompressedMessageSize = 64 * 1024 * 1024;
  static const int _nativeOutputSize = 64 * 1024;

  final int _level;
  final int maxCompressedMessageSize;

  Pointer<ZSTD_CCtx> _context = nullptr;
  bool _disposed = false;
  bool _poisoned = false;
  bool _ended = false;

  ZstdStreamEncoder({
    int level = 3,
    this.maxCompressedMessageSize = defaultMaxCompressedMessageSize,
  }) : _level = level {
    if (maxCompressedMessageSize <= 0) {
      throw ArgumentError.value(
        maxCompressedMessageSize,
        'maxCompressedMessageSize',
        'must be greater than zero',
      );
    }
    _validateCompressionLevel(level);
    _context = _createContext(level);
  }

  Uint8List compress(Uint8List chunk) {
    _ensureUsable();
    return _compress(chunk, zstdEFlush);
  }

  Uint8List end() {
    _ensureUsable();
    final result = _compress(Uint8List(0), zstdEEnd);
    _ended = true;
    return result;
  }

  void reset() {
    if (_disposed) throw const ZstdStreamException('Encoder has been disposed');
    final replacement = _createContext(_level);
    ZSTD_freeCCtx(_context);
    _context = replacement;
    _poisoned = false;
    _ended = false;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ZSTD_freeCCtx(_context);
    _context = nullptr;
  }

  Uint8List _compress(Uint8List chunk, int endDirective) {
    final dir = endDirective == zstdEFlush
        ? 'FLUSH'
        : endDirective == zstdEEnd
        ? 'END'
        : 'CONTINUE';

    // Allocate at least 1 byte so calloc never receives 0 on platforms that
    // treat calloc(0) as implementation-defined (not an issue in practice,
    // but avoids a potential null pointer in older libc builds).
    final source = calloc<Uint8>(chunk.isEmpty ? 1 : chunk.length);
    final nativeOutput = calloc<Uint8>(_nativeOutputSize);
    final input = calloc<ZSTD_inBuffer>();
    final output = calloc<ZSTD_outBuffer>();
    try {
      if (chunk.isNotEmpty) source.asTypedList(chunk.length).setAll(0, chunk);
      input.ref
        ..src = source.cast()
        ..size = chunk.length
        ..pos = 0;
      output.ref
        ..dst = nativeOutput.cast()
        ..size = _nativeOutputSize
        ..pos = 0;

      var compressed = Uint8List(_nativeOutputSize);
      var compressedLength = 0;
      var remaining = 1;
      var iteration = 0;

      while (input.ref.pos < input.ref.size || remaining != 0) {
        iteration++;
        final inputPosition = input.ref.pos;
        output.ref.pos = 0;

        remaining = ZSTD_compressStream2(_context, output, input, endDirective);

        if (ZSTD_isError(remaining) != 0) {
          _poisoned = true;
          final msg = ZSTD_getErrorName(remaining).toDartString();
          throw ZstdStreamException(msg);
        }
        final produced = output.ref.pos;
        if (compressedLength + produced > maxCompressedMessageSize) {
          _poisoned = true;
          throw ZstdStreamException(
            'Compressed message exceeds the $maxCompressedMessageSize byte limit',
          );
        }
        final requiredLength = compressedLength + produced;
        if (requiredLength > compressed.length) {
          var nextLength = compressed.length * 2;
          while (nextLength < requiredLength) nextLength *= 2;
          if (nextLength > maxCompressedMessageSize) {
            nextLength = maxCompressedMessageSize;
          }
          final grown = Uint8List(nextLength);
          grown.setRange(0, compressedLength, compressed);
          compressed = grown;
        }
        if (produced > 0) {
          compressed.setRange(
            compressedLength,
            requiredLength,
            nativeOutput.asTypedList(produced),
          );
          compressedLength = requiredLength;
        }
        if (input.ref.pos == inputPosition &&
            produced == 0 &&
            (input.ref.pos < input.ref.size || remaining != 0)) {
          _poisoned = true;
          throw const ZstdStreamException('Encoder made no progress');
        }
      }
      return Uint8List.sublistView(compressed, 0, compressedLength);
    } finally {
      calloc.free(output);
      calloc.free(input);
      calloc.free(nativeOutput);
      calloc.free(source);
    }
  }

  static Pointer<ZSTD_CCtx> _createContext(int level) {
    final context = ZSTD_createCCtx();

    if (context == nullptr) {
      throw const ZstdStreamException('Failed to create compression context');
    }

    final result = ZSTD_CCtx_setParameter(
      context,
      zstdCCompressionLevel,
      level,
    );

    if (ZSTD_isError(result) != 0) {
      final message = ZSTD_getErrorName(result).toDartString();
      ZSTD_freeCCtx(context);
      throw ZstdStreamException(message);
    }
    return context;
  }

  void _ensureUsable() {
    if (_disposed) throw const ZstdStreamException('Encoder has been disposed');
    if (_poisoned) {
      throw StateError(
        'ZstdStreamEncoder is poisoned; call reset() to start a new stream',
      );
    }
    if (_ended) {
      throw StateError(
        'ZstdStreamEncoder has ended; call reset() to start a new stream',
      );
    }
  }
}

// ── Streaming decoder ─────────────────────────────────────────────────────────

/// Stateful zstd stream decoder. Call [dispose] when done.
class ZstdStreamDecoder {
  static const int defaultMaxDecompressedMessageSize = 64 * 1024 * 1024;
  static const int _nativeOutputSize = 64 * 1024;

  final int maxDecompressedMessageSize;

  Pointer<ZSTD_DCtx> _context = nullptr;
  bool _disposed = false;
  bool _poisoned = false;
  bool _ended = false;
  int _lastResultHint = 0;

  ZstdStreamDecoder({
    this.maxDecompressedMessageSize = defaultMaxDecompressedMessageSize,
  }) {
    if (maxDecompressedMessageSize <= 0) {
      throw ArgumentError.value(
        maxDecompressedMessageSize,
        'maxDecompressedMessageSize',
        'must be greater than zero',
      );
    }
    _context = _createContext();
  }

  bool get isFrameComplete => _lastResultHint == 0;

  Uint8List feed(Uint8List chunk) {
    _ensureUsable();
    if (chunk.isEmpty) return Uint8List(0);

    final source = calloc<Uint8>(chunk.length);
    final nativeOutput = calloc<Uint8>(_nativeOutputSize);
    final input = calloc<ZSTD_inBuffer>();
    final output = calloc<ZSTD_outBuffer>();
    try {
      source.asTypedList(chunk.length).setAll(0, chunk);
      input.ref
        ..src = source.cast()
        ..size = chunk.length
        ..pos = 0;
      output.ref
        ..dst = nativeOutput.cast()
        ..size = _nativeOutputSize
        ..pos = 0;

      var decoded = Uint8List(_nativeOutputSize);
      var decodedLength = 0;
      var iteration = 0;

      while (input.ref.pos < input.ref.size ||
          output.ref.pos == _nativeOutputSize) {
        iteration++;
        final inputPosition = input.ref.pos;
        output.ref.pos = 0;

        final result = ZSTD_decompressStream(_context, output, input);

        if (ZSTD_isError(result) != 0) {
          _poisoned = true;
          final msg = ZSTD_getErrorName(result).toDartString();
          throw ZstdStreamException(msg);
        }
        _lastResultHint = result;
        final produced = output.ref.pos;
        if (decodedLength + produced > maxDecompressedMessageSize) {
          _poisoned = true;
          throw ZstdStreamException(
            'Decompressed message exceeds the $maxDecompressedMessageSize byte limit',
          );
        }
        final requiredLength = decodedLength + produced;
        if (requiredLength > decoded.length) {
          decoded = _growOutputBuffer(
            decoded,
            decodedLength,
            requiredLength,
            maxDecompressedMessageSize,
          );
        }
        if (produced > 0) {
          decoded.setRange(
            decodedLength,
            requiredLength,
            nativeOutput.asTypedList(produced),
          );
          decodedLength = requiredLength;
        }
        if (result == 0 && input.ref.pos == input.ref.size) break;
        if (input.ref.pos == inputPosition &&
            produced == 0 &&
            input.ref.pos < input.ref.size) {
          _poisoned = true;
          throw const ZstdStreamException('Decoder made no progress');
        }
      }
      return Uint8List.sublistView(decoded, 0, decodedLength);
    } finally {
      calloc.free(output);
      calloc.free(input);
      calloc.free(nativeOutput);
      calloc.free(source);
    }
  }

  void finish() {
    _ensureUsable();
    if (!isFrameComplete) {
      _poisoned = true;
      throw const ZstdStreamException('Truncated zstd stream');
    }
    _ended = true;
  }

  void reset() {
    if (_disposed) throw const ZstdStreamException('Decoder has been disposed');
    final replacement = _createContext();
    ZSTD_freeDCtx(_context);
    _context = replacement;
    _poisoned = false;
    _ended = false;
    _lastResultHint = 0;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ZSTD_freeDCtx(_context);
    _context = nullptr;
  }

  static Pointer<ZSTD_DCtx> _createContext() {
    final context = ZSTD_createDCtx();
    if (context == nullptr) {
      throw const ZstdStreamException('Failed to create decompression context');
    }
    return context;
  }

  void _ensureUsable() {
    if (_disposed) throw const ZstdStreamException('Decoder has been disposed');
    if (_poisoned) {
      throw StateError(
        'ZstdStreamDecoder is poisoned; call reset() to start a new stream',
      );
    }
    if (_ended) {
      throw StateError(
        'ZstdStreamDecoder has finished; call reset() to start a new stream',
      );
    }
  }
}
