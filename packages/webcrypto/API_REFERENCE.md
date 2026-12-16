# API Reference — webcrypto_webos

> **Note:** For standard API documentation, see [webcrypto on pub.dev](https://pub.dev/documentation/webcrypto/latest/).
> This document covers webOS-specific behavior only.

## Features

- AES-CBC, AES-CTR, AES-GCM (128/256-bit) symmetric encryption
- HMAC, HKDF, PBKDF2 key derivation and MAC
- ECDSA (P-256/P-384/P-521) digital signatures
- ECDH (P-256/P-384) key agreement
- SHA-1/256/384/512 hashing and `fillRandomBytes`
- BoringSSL bundled as `libwebcrypto.so` — no firmware dependency

## Overview

This plugin provides the webOS platform support for `webcrypto`. After calling `initWebcryptoWebos()`, all standard `webcrypto` APIs are available. Users interact with the standard `webcrypto` API — this package handles the native library loading.

## Initialisation (required)

```dart
void initWebcryptoWebos({
  void Function(String message)? logInfo,
  void Function(String message)? logError,
})
```

Must be called in `main()` before `runApp()` and before any `webcrypto` API call.
Loads `libwebcrypto.so` with `RTLD_GLOBAL` and initialises BoringSSL bindings.
Throws `StateError` if the library cannot be loaded.

## Random

| Function | Description |
|---|---|
| `fillRandomBytes(TypedData destination)` | Fill buffer with cryptographically secure random bytes |

## Hash / Digest

```dart
Hash.sha1 / Hash.sha256 / Hash.sha384 / Hash.sha512
```

| Method | Description |
|---|---|
| `digestBytes(List<int> data)` | Hash a byte list; returns `Future<Uint8List>` |
| `digestStream(Stream<List<int>> data)` | Hash a stream; returns `Future<Uint8List>` |

## AES-CBC

| Method | Description |
|---|---|
| `AesCbcSecretKey.generateKey(int length)` | Generate 128 or 256-bit key |
| `AesCbcSecretKey.importRawKey(List<int> keyData)` | Import raw key bytes |
| `key.encryptBytes(List<int> data, List<int> iv)` | Encrypt |
| `key.decryptBytes(List<int> data, List<int> iv)` | Decrypt |
| `key.exportRawKey()` | Export raw key bytes |
| `key.exportJsonWebKey()` | Export as JWK map |

## AES-CTR

| Method | Description |
|---|---|
| `AesCtrSecretKey.generateKey(int length)` | Generate 128 or 256-bit key |
| `key.encryptBytes(List<int> data, List<int> counter, int length)` | Encrypt |
| `key.decryptBytes(List<int> data, List<int> counter, int length)` | Decrypt |

## AES-GCM

| Method | Description |
|---|---|
| `AesGcmSecretKey.generateKey(int length)` | Generate 128 or 256-bit key |
| `key.encryptBytes(List<int> data, List<int> iv, {List<int>? additionalData, int tagLength})` | Encrypt with authentication |
| `key.decryptBytes(List<int> data, List<int> iv, {List<int>? additionalData, int tagLength})` | Decrypt and verify tag |
| `key.exportJsonWebKey()` | Export as JWK map |

## HMAC

| Method | Description |
|---|---|
| `HmacSecretKey.generateKey(Hash hash)` | Generate HMAC key |
| `HmacSecretKey.importRawKey(List<int> keyData, Hash hash)` | Import raw key |
| `key.signBytes(List<int> data)` | Sign; returns `Future<Uint8List>` |
| `key.verifyBytes(List<int> signature, List<int> data)` | Verify; returns `Future<bool>` |
| `key.exportRawKey()` | Export raw key bytes |
| `key.exportJsonWebKey()` | Export as JWK map |

## ECDSA

| Method | Description |
|---|---|
| `EcdsaPrivateKey.generateKey(EllipticCurve curve)` | Generate key pair (P-256/P-384/P-521) |
| `EcdsaPrivateKey.importPkcs8Key(List<int> keyData, EllipticCurve curve)` | Import private key |
| `EcdsaPublicKey.importSpkiKey(List<int> keyData, EllipticCurve curve)` | Import public key |
| `privateKey.signBytes(List<int> data, Hash hash)` | Sign |
| `publicKey.verifyBytes(List<int> sig, List<int> data, Hash hash)` | Verify |
| `privateKey.exportPkcs8Key()` | Export private key |
| `publicKey.exportSpkiKey()` | Export public key |

## ECDH

| Method | Description |
|---|---|
| `EcdhPrivateKey.generateKey(EllipticCurve curve)` | Generate key pair (P-256/P-384) |
| `privateKey.deriveBits(int length, EcdhPublicKey publicKey)` | Derive shared secret |
| `publicKey.exportRawKey()` | Export raw public key |
| `EcdhPublicKey.importRawKey(List<int> keyData, EllipticCurve curve)` | Import raw public key |

## HKDF

| Method | Description |
|---|---|
| `HkdfSecretKey.importRawKey(List<int> keyData)` | Import IKM |
| `key.deriveBits(int length, Hash hash, List<int> salt, List<int> info)` | Derive key material |

## PBKDF2

| Method | Description |
|---|---|
| `Pbkdf2SecretKey.importRawKey(List<int> keyData)` | Import password bytes |
| `key.deriveBits(int length, Hash hash, List<int> salt, int iterations)` | Derive key material |

## Diagnostic

```dart
void probeSymbolExportsFromLib(DynamicLibrary lib, {required void Function(String) log})
```

Probes 14 required BoringSSL symbols in an open `DynamicLibrary`. Logs each as
`[PROBE][FOUND]` or `[PROBE][MISSING]` with a summary. Useful for diagnosing
build issues.

## Known limitations

- RSA (`RsaOaepPrivateKey`, `RsaPssPrivateKey`, `RsassaPkcs1V15PrivateKey`) is not supported on webOS.
- All webcrypto API calls must be made from the main isolate.
