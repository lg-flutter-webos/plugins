# webcrypto_webos

webOS platform support for the webcrypto package. Compiles BoringSSL from source and bundles libwebcrypto.so with the app, enabling AES-CBC/CTR/GCM, HMAC, HKDF, PBKDF2, ECDSA, ECDH, SHA-1/256/384/512, and fillRandomBytes on webOS TV targets.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

This package is not an _endorsed_ implementation of `webcrypto`.
Therefore, you have to include `webcrypto_webos` alongside `webcrypto` as dependencies in your `pubspec.yaml` file.

**pubspec.yaml:**

```yaml
dependencies:
  webcrypto: ^0.6.1
  webcrypto_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/webcrypto
      ref: main
```

**Import:**

```dart
import 'package:webcrypto/webcrypto.dart';
import 'package:webcrypto_webos/webcrypto_webos.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Limitations

- RSA (`RsaOaepPrivateKey`, `RsaPssPrivateKey`, `RsassaPkcs1V15PrivateKey`) is not supported on webOS.
- All webcrypto API calls must be made from the main isolate.

## Notes

- Call `initWebcryptoWebos()` in `main()` before `runApp()` and before any `webcrypto` API call.
