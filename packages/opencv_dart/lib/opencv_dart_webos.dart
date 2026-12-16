// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

/// webOS platform support for dartcv4 / opencv_dart.
///
/// Call [initOpenCvDartWebos] in `main()` before `runApp()` and before any
/// `cv.*` API.
library opencv_dart_webos;

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

export 'package:dartcv4/dartcv.dart';

// Plugin registration ─────────────────────────────────────────────────────────

/// webOS plugin class — registered via dartPluginClass in pubspec.yaml.
///
/// `registerWith()` is intentionally empty: library load is deferred to
/// [initOpenCvDartWebos], which the app calls in `main()` before `runApp()`.
class OpenCvDartWebosPlugin {
  static void registerWith() {}
}

// Internal ────────────────────────────────────────────────────────────────────

// Log tag used as a prefix in all logInfo/logError messages.
// Using the bare plugin name keeps grep filters stable across releases.
const _kTag = 'opencv_dart_webos';

bool _loaded = false;

// Public API ──────────────────────────────────────────────────────────────────

/// Loads `libdartcv.so` from the app bundle on webOS TV.
///
/// Must be called in `main()` **before** `runApp()` and before any
/// `package:dartcv4` / `cv.*` API.
///
/// [logInfo] and [logError] receive structured messages suitable for forwarding
/// to pmlog. Both are optional.
///
/// Throws [StateError] if the library cannot be found or loaded.
void initOpenCvDartWebos({
  void Function(String message)? logInfo,
  void Function(String message)? logError,
}) {
  if (_loaded) {
    logInfo?.call('$_kTag: already loaded');
    return;
  }

  final bundlePath =
      Platform.environment['FLUTTER_BUNDLE_PATH'] ??
      Directory(Platform.resolvedExecutable).parent.path;

  logInfo?.call(
    '$_kTag start'
    '  platform=${Platform.operatingSystem}'
    '  bundlePath=$bundlePath',
  );

  // Step 1: pre-load libatomic.so.1 on ARM32.
  // __atomic_fetch_add_8 and friends live in libatomic on Cortex-A9 webOS TVs.
  // It is not on LD_LIBRARY_PATH, so load it explicitly before libdartcv.so.
  const atomicPath = '/usr/lib/libatomic.so.1';
  try {
    DynamicLibrary.open(atomicPath);
    logInfo?.call('pre-loaded $atomicPath');
  } catch (e) {
    if (Abi.current() == Abi.linuxArm) {
      logError?.call('FATAL: cannot pre-load $atomicPath: $e');
      throw StateError(
        'opencv_dart_webos: failed to pre-load libatomic.so.1 on ARM32.\n'
        'Ensure /usr/lib/libatomic.so.1 exists on the target device.\n'
        'Error: $e',
      );
    }
    logInfo?.call('libatomic.so.1 not present — non-fatal on ${Abi.current()}');
  }

  // Step 2: open libdartcv.so with RTLD_GLOBAL.
  //
  // webOS Flutter does not implement the native-asset registry, so the Dart
  // AOT runtime resolves @Native symbols via DynamicLibrary.process().
  // Dart's DynamicLibrary.open() always uses RTLD_LOCAL, which hides symbols
  // from process-wide lookup and causes "undefined symbol: getCvVersion".
  // Calling dlopen() directly with RTLD_GLOBAL makes the symbols visible.
  const int rtldNow = 0x2;
  const int rtldGlobal = 0x100;

  // Obtain a handle to dlopen via libdl; fall back to the process handle
  // (libc exports dlopen on glibc/musl).
  DynamicLibrary dl;
  try {
    dl = DynamicLibrary.open('libdl.so.2');
  } catch (_) {
    try {
      dl = DynamicLibrary.open('libdl.so');
    } catch (_) {
      dl = DynamicLibrary.process();
    }
  }

  final dlopen = dl
      .lookupFunction<
        Pointer<Void> Function(Pointer<Utf8>, Int32),
        Pointer<Void> Function(Pointer<Utf8>, int)
      >('dlopen');

  // dlerror() returns the last dynamic-linker error as a C string.
  // Call it after a null dlopen handle to surface the real failure reason.
  final dlerror = dl
      .lookupFunction<Pointer<Utf8> Function(), Pointer<Utf8> Function()>(
        'dlerror',
      );

  final candidates = [
    '$bundlePath/lib/libdartcv.so', // bundled path — most reliable
    'libdartcv.so', // rpath fallback
  ];

  final errors = <String>[];
  for (final path in candidates) {
    final pathPtr = path.toNativeUtf8();
    try {
      final handle = dlopen(pathPtr, rtldNow | rtldGlobal);
      if (handle == nullptr) {
        final errPtr = dlerror();
        final err = errPtr == nullptr ? 'unknown error' : errPtr.toDartString();
        errors.add('  $path → dlopen returned null: $err');
        logError?.call('$_kTag: skip $path → null: $err');
        continue;
      }
      logInfo?.call('$_kTag: loaded $path with RTLD_GLOBAL');
      _loaded = true;
      return;
    } catch (e) {
      errors.add('  $path → $e');
      logError?.call('$_kTag: skip $path → $e');
    } finally {
      calloc.free(pathPtr);
    }
  }

  final msg =
      'opencv_dart_webos: failed to load libdartcv.so.\n'
      'bundlePath=$bundlePath\n'
      '${errors.join('\n')}\n'
      'Verify the app was built with: flutter-webos build webos --release';
  logError?.call('$_kTag FATAL: $msg');
  throw StateError(msg);
}
