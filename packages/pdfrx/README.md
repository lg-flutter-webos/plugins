# pdfrx_webos

webOS platform support for PDF viewing. Loads the system-resident /usr/lib/libpdfium.so.1 via dart:ffi — no bundling required.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  pdfrx_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/pdfrx
      ref: main
```

**Import:**

```dart
import 'package:pdfrx_webos/pdfrx_webos.dart';
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Limitations

- Only in-memory loading (`PdfiumDocument.load(Uint8List)`) is supported; file-path loading is not provided.
- Rendering is synchronous on the calling isolate — run in a background isolate for large pages to avoid UI jank.

## Notes

- webOS reports `Platform.operatingSystem` as `"android"` — `Platform.isLinux` is not reliable for platform detection on webOS.
- Library search order: `/usr/lib/libpdfium.so.1` → `/usr/lib/libpdfium.so.1.0.0` → `/usr/lib/libpdfium.so`.
- `initPdfrxWebos()` is idempotent — safe to call multiple times.
