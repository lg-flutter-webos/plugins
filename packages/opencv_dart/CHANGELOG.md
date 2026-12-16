## 1.0.0

Production-readiness audit fixes (no API change):

- `webos/CMakeLists.txt`: added `ml` to `_opencv_modules` stub-generation list (was missing; `libopencv_ml.so.409` is a runtime dependency of `libopencv_quality.so.409`).
- `webos/CMakeLists.txt`: clarified `DARTCV_WEBOS_COMPAT` define comment — it is a grep-visible marker; compat is achieved via file substitution, not `#ifdef`.
- `lib/opencv_dart_webos.dart`: look up and call `dlerror()` after a null `dlopen` handle so the real loader error (missing symbol, wrong architecture, missing dependency) appears in `logError` output instead of `"null handle"`.
- `src/compat/imgproc.cpp`: clarified `cv_approxPolyN` / `cv_approxPolyN2f` comments to explicitly state that `nsides` is not honoured in the fallback.
- `NOTICE.md`: added at plugin root to attribute the bundled OpenCV 4.9.0 headers.
- `README.md`: documented that `ml` is a transitive header dependency only, not a supported API.


Build system: replace committed binary OpenCV linker stubs with build-time generation (no API or runtime change).

- `webos/opencv_stubs/libopencv_*.so` (18 ARM32 ELF binary blobs, 150 KB) removed from the repository.
- `webos/opencv_stubs/stub.c` is now compiled 18 times at build time by CMake, once per OpenCV module, each with the correct `SONAME=libopencv_<module>.so.409`. The generated stubs are link-time only and are never packaged into the IPK.
- `libdartcv.so` `DT_NEEDED` output is identical to previous releases: 18 `libopencv_*.so.409` entries + 5 system entries = 23 total.
- `webos/CMakeLists.txt`: replaced 18-path `OpenCV_LIBS` list with a `foreach` loop using `add_custom_command`; added `add_custom_target(opencv_dart_webos_stubs)` and `add_dependencies(dartcv ...)` for correct build ordering.
- `README.md`: updated artefact table to reflect `stub.c` source rather than committed `.so` files.

## 0.1.0+1

Productisation fixes (no API change):

- `lib/opencv_dart_webos.dart`: moved `calloc.free(pathPtr)` into `finally` block to eliminate the rare leak on a null dlopen handle; renamed internal variables to match Dart style (`dl`, `rtldNow`, `rtldGlobal`); trimmed long inline comments.
- `src/compat/calib3d_full.cpp`: fixed `Kundistorted` parameter type from `MatInOut` to `MatIn` (value is read, never written back); trimmed 50-line comment block to 15 lines.
- `src/compat/logging.cpp`: removed duplicate `NOTE:` comments from both `replaceWriteLogMessage[Ex]` implementations.
- `src/compat/imgproc.cpp`: removed stale `// std::cout` debug comment from `cv_cornerSubPix`.
- `example/lib/main.dart`: added Diagnostics section (10th tab) showing pass/fail totals, total elapsed time, and per-failure expandable cards; bumped build stamp to `v4`; fixed test name `'Platform is Linux'` → `'Platform check (android/linux)'` (webOS Flutter reports `android` as the OS).
- Added `.gitignore` files at plugin root and `example/` to exclude build artefacts and generated flutter-webos files.
- `README.md`: added build host requirement (glibc ≥ 2.32), log monitoring section, and Troubleshooting section covering NDK sourcing, `libdartcv.so not found`, `meta` version conflict, and `libatomic` pre-load.

## 0.1.0

Initial release.

- webOS platform support for `dartcv4` / `opencv_dart`.
- Compiles `libdartcv.so` from vendored `dartcv4 2.3.1` C++ sources at build time.
- Links against the OpenCV 4.9 shared libraries already present on webOS TVs (`/usr/lib/libopencv_*.so.409`). No prebuilt OpenCV download or Yocto build required.
- Bundles OpenCV 4.9.0 headers (`webos/opencv_include/`) and ARM32 ELF linker stubs (`webos/opencv_stubs/`) — the standard webOS NDK is sufficient; no SDK modification required.
- Loads `libdartcv.so` with `RTLD_GLOBAL` via `libdl` so `@ffi.Native` symbol resolution through `DynamicLibrary.process()` works correctly on webOS.
- Pre-loads `libatomic.so.1` on ARM32 (Cortex-A9) before opening `libdartcv.so`.
- Compatibility shims for four OpenCV APIs added after 4.9:
  - `cv::Mat::reinterpret` (added 4.12) — `src/compat/mat.cpp`
  - `replaceWriteLogMessage[Ex]` (changed 4.10) — `src/compat/logging.cpp`
  - `thresholdWithMask`, `getClosestEllipsePoints` (added 4.12) — `src/compat/imgproc.cpp`
  - `fisheye::solvePnP`, `fisheye::solvePnPRansac`, `fisheye::distortPoints` 6-arg (added 4.10) — `src/compat/calib3d_full.cpp`
- Validation example app with 48 tests across 9 OpenCV modules (System, Core, ImgProc, Features2D, Calib3D, ObjDetect, Photo, DNN, Contrib) plus a Diagnostics summary tab.
- Tested on webOS TV with OpenCV 4.9.0; all modules load and `openCvVersion()` returns `"4.9.0"`.
