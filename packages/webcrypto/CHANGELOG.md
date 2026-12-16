## 1.0.0

* Initial release.
* webOS platform support for the webcrypto package.
* Compiles BoringSSL from the webcrypto.dart source tree via the webOS
  cross-toolchain and bundles libwebcrypto.so with the app.
* Full webcrypto API supported: AES-CBC/CTR/GCM, HMAC, HKDF, PBKDF2,
  ECDSA, ECDH, SHA-1/256/384/512, fillRandomBytes.
* RSA (RSA-OAEP/PSS/PKCS1-v1_5) is not supported on webOS — see README for details.
* BoringSSL symbols prefixed with "webcrypto_" to avoid system OpenSSL conflicts.
* ARM32: NEON + softfp ABI support; libatomic pre-loaded at runtime.
* libwebcrypto.so loaded via dlopen(RTLD_GLOBAL) so Dart @Native bindings resolve.
* No Luna dependency.
