# Third-Party Notice — dartcv4 C++ Sources

The files in this directory (`src/dartcv/dartcv/`) are C++ source files
vendored from the **dartcv4** package, version **2.3.1**.

## Origin

- **Package:** `dartcv4`
- **Version:** `2.3.1`
- **Repository:** <https://github.com/rainyl/opencv_dart>
- **Sub-path:** `packages/dartcv/src/dartcv/`
- **Tag:** `v2.3.1`

## Copyright

Copyright (c) 2024 Rainyl and all contributors.

## License

Licensed under the Apache License, Version 2.0.
A copy of the full licence text is available at:
<http://www.apache.org/licenses/LICENSE-2.0>

## Modifications

No modifications have been made to these files.
The four OpenCV 4.9 compatibility shims are implemented separately in
`../compat/` (also Apache-2.0, Copyright 2024 LG Electronics Inc.).

## Why vendored

The `dartcv4` package uses Dart native-assets build hooks
(`hook/build.dart`) to compile its C++ sources via `native_toolchain_cmake`.
The webOS Flutter engine does not support native assets, so this plugin
compiles `libdartcv.so` directly from these vendored sources using the
plugin's own `webos/CMakeLists.txt` and the standard webOS NDK toolchain.
