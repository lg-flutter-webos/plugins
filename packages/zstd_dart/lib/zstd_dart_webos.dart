// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// zstd_dart_webos — webOS implementation of the zstd_dart package.
// Exposes the same public API: ZstdCodec, ZstdVersion, ZstdException,
// ZstdStreamEncoder, ZstdStreamDecoder, ZstdStreamException.

library zstd_dart_webos;

export 'src/zstd_api.dart'
    show
        ZstdCodec,
        ZstdVersion,
        ZstdException,
        ZstdStreamException,
        ZstdStreamEncoder,
        ZstdStreamDecoder;

/// Flutter plugin registration class.
/// Declared as dartPluginClass in pubspec.yaml — registerWith() is intentionally
/// a no-op because this is a pure-FFI plugin (no method channel to install).
class ZstdDartWebos {
  static void registerWith() {
    // Nothing to register — DynamicLibrary is opened lazily on first use.
  }
}
