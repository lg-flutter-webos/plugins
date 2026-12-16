# opencv_dart_webos

webOS platform support for dartcv4 / opencv_dart. Compiles libdartcv.so from vendored dartcv4 2.3.1 C++ sources, links it against the OpenCV 4.9 shared libraries already present on webOS TVs, and loads it with RTLD_GLOBAL so all dartcv4 Dart APIs work without modification.

## Supported platforms

This plugin is supported on webOS 26 media or above (requires webOS NDK 11.4.0 or above).

## Usage

**pubspec.yaml:**

```yaml
dependencies:
  opencv_dart_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/opencv_dart
      ref: main
```

**Import:**

```dart
import 'package:opencv_dart_webos/opencv_dart_webos.dart' as cv;
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for detailed documentation of all classes, methods, and parameters.

## Limitations

- `highgui` APIs (`namedWindow`, `imshow`, `waitKey`) are visible in Dart but will crash at runtime — do not call them on webOS.
- `gapi`, `freetype`, and `ml` modules are not compiled into `libdartcv.so`.

## Notes

- Call `initOpenCvDartWebos()` in `main()` before `runApp()` and before any `cv.*` API.
- The webOS NDK environment must be sourced before building the app.
