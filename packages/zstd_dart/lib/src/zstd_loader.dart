// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// zstd_loader.dart — opens libzstd as a singleton DynamicLibrary.
//
// Resolution order (first success wins):
//   1. /usr/lib/libzstd.so.1  — system library shipped on webOS (preferred).
//   2. $FLUTTER_BUNDLE_PATH/lib/libzstd.so — bundled fallback.
//   3. libzstd.so             — bare name (LD_LIBRARY_PATH / rpath).
//
// Note: Platform.isLinux is NOT used — webOS reports operatingSystem as "android".

import 'dart:ffi';
import 'dart:io' show Platform;

const _kTag = 'ZSTD_LOADER';

/// Singleton zstd shared library handle.
final DynamicLibrary zstdLib = _openZstd();

DynamicLibrary _openZstd() {
  // 1. System library — built by LG for this exact hardware; no ABI issues.
  const systemPath = '/usr/lib/libzstd.so.1';
  try {
    final lib = DynamicLibrary.open(systemPath);
    return lib;
  } catch (_) {}

  final bundlePath = Platform.environment['FLUTTER_BUNDLE_PATH'] ?? '';
  if (bundlePath.isNotEmpty) {
    final bundledPath = '$bundlePath/lib/libzstd.so';
    try {
      return DynamicLibrary.open(bundledPath);
    } catch (_) {}
  }

  return DynamicLibrary.open('libzstd.so');
}
