// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

/// webOS platform support for the [webcrypto] package.
/// Call [initWebcryptoWebos] in main() before runApp() and any webcrypto API.
library webcrypto_webos;

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'src/webcrypto_bindings.dart';

export 'package:webcrypto/webcrypto.dart';

// Version token — update each build to confirm new code is deployed.
const _kVersion = 'webcrypto_webos-v4-deferred';

class WebcryptoWebosPlugin {
  static void registerWith() {
    // Defer library load to initWebcryptoWebos() where logging is available.
    _deferLoad = true;
  }
}

bool _deferLoad = false;

/// Loads libwebcrypto.so and initialises BoringSSL bindings.
/// Must be called before runApp() and any webcrypto API.
void initWebcryptoWebos({
  void Function(String message)? logInfo,
  void Function(String message)? logError,
}) {
  logInfo?.call(
    'initWebcryptoWebos() called  version=$_kVersion  _loaded=$_loaded  _deferLoad=$_deferLoad',
  );
  _loadWebcryptoLibrary(logInfo: logInfo, logError: logError);
}

/// Probe an already-open [DynamicLibrary] for the 14 required webcrypto symbols.
/// Logs each symbol as [PROBE][FOUND] or [PROBE][MISSING] with a summary.
void probeSymbolExportsFromLib(
  DynamicLibrary lib, {
  required void Function(String) log,
}) {
  const probeSymbols = <String>[
    'webcrypto_OPENSSL_malloc',
    'webcrypto_EVP_MD_CTX_new',
    'webcrypto_RAND_bytes',
    'webcrypto_EVP_sha256',
    'webcrypto_EVP_DigestInit',
    'webcrypto_HMAC_Init_ex',
    'webcrypto_EVP_aes_128_cbc',
    'webcrypto_EVP_AEAD_CTX_new',
    'webcrypto_EC_KEY_generate_key',
    'webcrypto_RSA_generate_key_ex',
    'webcrypto_EVP_PKEY_new',
    'webcrypto_EVP_PKEY_free',
    'webcrypto_HKDF',
    'webcrypto_get_CBB_size',
  ];

  var found = 0;
  var missing = 0;

  for (final sym in probeSymbols) {
    try {
      final ptr = lib.lookup<NativeType>(sym);
      log('[PROBE][FOUND]   $sym   0x${ptr.address.toRadixString(16)}');
      found++;
    } catch (e) {
      log('[PROBE][MISSING] $sym   $e');
      missing++;
    }
  }

  final total = probeSymbols.length;
  log('[PROBE] ─────────────────────────────────────');
  log('[PROBE] RESULT: $found/$total symbols found, $missing missing');

  if (missing == 0) {
    log('[PROBE] ✅ All symbols exported — DynamicLibrary.lookup will work.');
    log(
      '[PROBE]    generated_bindings_webos.dart binding shim is safe to deploy.',
    );
  } else if (found == 0) {
    log(
      '[PROBE] ❌ NO symbols exported — C_VISIBILITY_PRESET=hidden hiding all symbols.',
    );
    log(
      '[PROBE]    Add BORINGSSL_SHARED_LIBRARY + BORINGSSL_IMPLEMENTATION to CMakeLists.txt.',
    );
  } else {
    log(
      '[PROBE] ⚠️  Partial export ($found/$total) — check individual [MISSING] lines.',
    );
    log(
      '[PROBE]    webcrypto_get_CBB_size missing? → symbols.generated.c not compiled in.',
    );
  }
}

// ── dlopen constants ──────────────────────────────────────────────────────────

const int _rtldLazy = 0x0001;
const int _rtldGlobal = 0x0100;

typedef _DlopenNative = Pointer<Void> Function(Pointer<Utf8>, Int32);
typedef _DlopenDart = Pointer<Void> Function(Pointer<Utf8>, int);
typedef _DlerrorNative = Pointer<Utf8> Function();
typedef _DlerrorDart = Pointer<Utf8> Function();

// ── Library loader ────────────────────────────────────────────────────────────

bool _loaded = false;

void _loadWebcryptoLibrary({
  void Function(String message)? logInfo,
  void Function(String message)? logError,
}) {
  logInfo?.call(
    '_loadWebcryptoLibrary ENTRY: _loaded=$_loaded  _deferLoad=$_deferLoad'
    '  caller=${StackTrace.current.toString().split('\n').take(3).join(' | ')}',
  );

  if (_loaded && !_deferLoad) {
    logInfo?.call('already loaded — skipping (symbols already in process)');
    return;
  }
  _deferLoad = false;

  final bundlePath =
      Platform.environment['FLUTTER_BUNDLE_PATH'] ??
      Directory(Platform.resolvedExecutable).parent.path;

  logInfo?.call('=== webcrypto_webos load start ===');
  logInfo?.call(
    'platform=${Platform.operatingSystem}'
    '  isAndroid=${Platform.isAndroid}'
    '  bundlePath=$bundlePath',
  );

  // Step 1: resolve dlopen / dlerror from libdl.so.2.
  _DlopenDart dlopen;
  _DlerrorDart dlerror;
  try {
    final libdl = DynamicLibrary.open('libdl.so.2');
    dlopen = libdl.lookupFunction<_DlopenNative, _DlopenDart>('dlopen');
    dlerror = libdl.lookupFunction<_DlerrorNative, _DlerrorDart>('dlerror');
    logInfo?.call('dlopen/dlerror resolved from libdl.so.2');
  } catch (e) {
    logError?.call('FATAL: cannot load libdl.so.2: $e');
    rethrow;
  }

  // Step 2: pre-load libatomic (ARM32 only).
  // BoringSSL's NEON paths call 64-bit atomic helpers; must be RTLD_GLOBAL before libwebcrypto.so.
  const atomicPath = '/usr/lib/libatomic.so.1';
  final atomicPtr = atomicPath.toNativeUtf8();
  dlerror();
  final atomicHandle = dlopen(atomicPtr, _rtldLazy | _rtldGlobal);
  calloc.free(atomicPtr);
  if (atomicHandle.address != 0) {
    logInfo?.call(
      'pre-loaded libatomic.so.1 handle=0x${atomicHandle.address.toRadixString(16)}',
    );
  } else {
    final errPtr = dlerror();
    final err = errPtr.address != 0 ? errPtr.toDartString() : '(null)';
    if (Abi.current() == Abi.linuxArm) {
      logError?.call('FATAL: libatomic.so.1 not found on ARM32: $err');
      throw StateError(
        'webcrypto_webos: failed to pre-load libatomic.so.1 on ARM32.\n'
        'Ensure libatomic.so.1 is at /usr/lib/ on the device.\n'
        'dlopen error: $err',
      );
    }
    logInfo?.call('libatomic.so.1 not found (non-fatal on this ABI): $err');
  }

  // Step 3: open libwebcrypto.so with RTLD_GLOBAL.
  // RTLD_GLOBAL places symbols in the process namespace for webcrypto @Native bindings.
  final candidatePaths = ['$bundlePath/lib/libwebcrypto.so', 'libwebcrypto.so'];

  Pointer<Void>? loadedHandle;
  String? loadedPath;
  for (final path in candidatePaths) {
    logInfo?.call(
      'trying: $path  flags=RTLD_LAZY|RTLD_GLOBAL'
      ' (0x${(_rtldLazy | _rtldGlobal).toRadixString(16)})',
    );
    final pathPtr = path.toNativeUtf8();
    dlerror();
    final handle = dlopen(pathPtr, _rtldLazy | _rtldGlobal);
    calloc.free(pathPtr);

    if (handle.address != 0) {
      logInfo?.call(
        'dlopen OK: $path  handle=0x${handle.address.toRadixString(16)}',
      );
      loadedHandle = handle;
      loadedPath = path;
      break;
    } else {
      final errPtr = dlerror();
      final err = errPtr.address != 0 ? errPtr.toDartString() : '(null)';
      logError?.call('dlopen FAILED: $path  error=$err');
    }
  }

  if (loadedHandle == null) {
    logError?.call('FATAL: libwebcrypto.so not found at any candidate path');
    throw StateError(
      'webcrypto_webos: failed to load libwebcrypto.so with RTLD_GLOBAL.\n'
      'bundlePath=$bundlePath\n'
      'candidates=$candidatePaths',
    );
  }

  // Step 4: open a single DynamicLibrary handle for probe + bindings.
  logInfo?.call('opening DynamicLibrary handle for $loadedPath ...');
  final DynamicLibrary dartLib;
  try {
    dartLib = DynamicLibrary.open(loadedPath!);
    logInfo?.call('DynamicLibrary.open OK: $loadedPath');
  } catch (e) {
    logError?.call('FATAL: DynamicLibrary.open failed: $e');
    rethrow;
  }

  // Step 4a: symbol probe — diagnostic only, does not modify state.
  if (logInfo != null) {
    probeSymbolExportsFromLib(dartLib, log: logInfo);
  }

  // Step 5: construct WebCryptoBindings — resolves all 135 function pointers.
  // A missing symbol throws immediately rather than crashing at first use.
  logInfo?.call('initialising WebCryptoBindings from open handle...');
  try {
    webcryptoBindings = WebCryptoBindings(dartLib);
    logInfo?.call('WebCryptoBindings initialised OK: $loadedPath');
  } catch (e) {
    logError?.call('FATAL: WebCryptoBindings init failed: $e');
    rethrow;
  }

  _loaded = true;
  logInfo?.call('=== webcrypto_webos load complete: $loadedPath ===');
}

/// The initialised WebCryptoBindings instance (null until initWebcryptoWebos succeeds).
/// All 135 BoringSSL function pointers are pre-resolved at construction time.
WebCryptoBindings? webcryptoBindings;
