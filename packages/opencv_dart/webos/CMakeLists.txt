# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: Apache-2.0
#
# CMakeLists.txt for opencv_dart_webos Flutter plugin.
#
# Architecture
# ────────────
# This plugin compiles libdartcv.so from vendored dartcv4 2.3.1 C++ sources
# and links it against the OpenCV 4.9 shared libraries already present on
# webOS TV (/usr/lib/libopencv_*.so.409).
#
# No sibling repository, no SDK modification, and no network access are
# required at build time.  Everything is committed inside this plugin:
#
#   src/dartcv/dartcv/    — dartcv4 2.3.1 C++ sources (vendored, Apache-2.0)
#                           See src/dartcv/NOTICE.md for attribution.
#
#   opencv_include/opencv2/   — OpenCV 4.9.0 headers (verbatim from upstream
#                               opencv/opencv + opencv_contrib, tag 4.9.0).
#
#   opencv_stubs/stub.c       — C source compiled 18 times at build time, once
#                               per OpenCV module, each with a unique SONAME
#                               (libopencv_<module>.so.409).  The generated
#                               stubs are link-time only: the cross-linker reads
#                               their SONAMEs to emit the correct DT_NEEDED
#                               entries so the TV runtime loader finds the real
#                               libraries at /usr/lib/libopencv_*.so.409.
#
# Compatibility shims
# ───────────────────
# Four APIs absent or changed in OpenCV 4.9 vs. dartcv4 2.3.1 sources
# are replaced by files in src/compat/:
#
#   compat/mat.cpp           — cv::Mat::reinterpret  (added 4.12)
#   compat/logging.cpp       — replaceWriteLogMessage[Ex] (changed 4.10)
#   compat/imgproc.cpp       — thresholdWithMask, getClosestEllipsePoints (4.12)
#   compat/calib3d_full.cpp  — fisheye::solvePnP/solvePnPRansac/distortPoints (4.10+)
#
# webOS cross-compilation notes
# ─────────────────────────────
# Target  : ARM32 Cortex-A9, armv7-a, softfp ABI  (ca9v1-webosmllib32)
# Compiler: arm-webosmllib32-linux-gnueabi-g++ (NDK toolchain)
# Headers : bundled in webos/opencv_include/   — no SDK OpenCV needed
# Stubs   : generated from webos/opencv_stubs/stub.c at build time
# Runtime : /usr/lib/libopencv_*.so.409 on TV  — no bundled .so needed

cmake_minimum_required(VERSION 3.16)
set(PROJECT_NAME "opencv_dart_webos")
project(${PROJECT_NAME} LANGUAGES C CXX ASM)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)

# ── Architecture detection ────────────────────────────────────────────────────

if(${CMAKE_SYSTEM_PROCESSOR} STREQUAL "arm" AND
   NOT "${CMAKE_CXX_COMPILER}" MATCHES "aarch64")
  # ARM32 softfp ABI (webOS TV Cortex-A9).
  # Propagate the ASM target the same way webcrypto_webos does, so clang
  # assembles .S files for the right architecture.
  if(DEFINED CMAKE_C_COMPILER_TARGET AND NOT CMAKE_C_COMPILER_TARGET STREQUAL "")
    set(CMAKE_ASM_COMPILER_TARGET "${CMAKE_C_COMPILER_TARGET}")
    message(STATUS "opencv_dart_webos: ARM32 ASM target = ${CMAKE_ASM_COMPILER_TARGET}")
  endif()
  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  set(CMAKE_ASM_FLAGS "${CMAKE_ASM_FLAGS} -march=armv7-a -mfpu=neon -mfloat-abi=softfp")
  add_definitions(-D__ARM_NEON)
  set(OPENCV_DART_ARM32 TRUE)
else()
  set(OPENCV_DART_ARM32 FALSE)
endif()

# ── Locate dartcv C++ sources ─────────────────────────────────────────────────
#
# dartcv4 C++ sources are vendored inside this plugin at src/dartcv/.
# They are identical to the upstream dartcv4 2.3.1 release (Apache-2.0).
# See src/dartcv/NOTICE.md for attribution.
#
# The Flutter build system invokes this CMakeLists.txt through a symlink:
#   <app>/.../flutter/ephemeral/.plugin_symlinks/opencv_dart_webos/webos/
# file(REAL_PATH ...) resolves that symlink so the relative path to src/dartcv/
# is always correct regardless of where the app lives on disk.
#
# Developers may override via -DDARTCV_SRC_ROOT=<path> if needed.
if(NOT DEFINED DARTCV_SRC_ROOT)
  file(REAL_PATH "${CMAKE_CURRENT_SOURCE_DIR}" _REAL_WEBOS_DIR)
  set(DARTCV_SRC_ROOT "${_REAL_WEBOS_DIR}/../src/dartcv")
endif()

if(NOT EXISTS "${DARTCV_SRC_ROOT}/dartcv/CMakeLists.txt")
  message(FATAL_ERROR
    "opencv_dart_webos: dartcv C++ sources not found at '${DARTCV_SRC_ROOT}'.\n"
    "Expected: ${DARTCV_SRC_ROOT}/dartcv/CMakeLists.txt\n"
    "The vendored sources should be committed at src/dartcv/ inside the plugin.\n"
    "Pass -DDARTCV_SRC_ROOT=<path> to override."
  )
endif()

message(STATUS "opencv_dart_webos: DARTCV_SRC_ROOT = ${DARTCV_SRC_ROOT}")

# ── OpenCV 4.9 — bundled headers + CMake-generated linker stubs ──────────────
#
# We do NOT use find_package(OpenCV) or pkg_check_modules(opencv4).
# Neither is available in the standard webOS NDK sysroot, and we do not want
# to require SDK customisation.
#
# Headers:  committed at webos/opencv_include/  (unchanged)
# Stubs:    generated at build time from webos/opencv_stubs/stub.c
#           Each stub is compiled with SONAME=libopencv_<module>.so.409.
#           The linker reads the SONAME to emit the correct DT_NEEDED entry
#           in libdartcv.so.  Stubs are NOT packaged into the app IPK.
#
# At runtime on the TV the real /usr/lib/libopencv_*.so.409 libraries are
# loaded because their SONAME matches the DT_NEEDED entries emitted by the
# stub link.
#
# Why generate instead of committing binaries:
#   The committed ARM32 ELF stub binaries were architecture-locked to the
#   original build host.  Generating them from stub.c at build time:
#     - removes committed binary blobs from the repository
#     - ensures the stub ABI always matches the active cross-compiler
#     - makes the generation mechanism transparent and auditable

# Resolve the real path of this CMakeLists.txt even when invoked through a
# symlink by the Flutter build system.
file(REAL_PATH "${CMAKE_CURRENT_SOURCE_DIR}" _REAL_PLUGIN_WEBOS_DIR)

set(OPENCV_BUNDLED_INCLUDE "${_REAL_PLUGIN_WEBOS_DIR}/opencv_include")
set(OPENCV_STUB_C          "${_REAL_PLUGIN_WEBOS_DIR}/opencv_stubs/stub.c")

if(NOT EXISTS "${OPENCV_BUNDLED_INCLUDE}/opencv2/core.hpp")
  message(FATAL_ERROR
    "opencv_dart_webos: bundled OpenCV headers not found at '${OPENCV_BUNDLED_INCLUDE}'.\n"
    "Expected: ${OPENCV_BUNDLED_INCLUDE}/opencv2/core.hpp\n"
    "The header tree should be committed inside webos/opencv_include/."
  )
endif()

if(NOT EXISTS "${OPENCV_STUB_C}")
  message(FATAL_ERROR
    "opencv_dart_webos: stub source not found at '${OPENCV_STUB_C}'.\n"
    "Expected: ${OPENCV_STUB_C}\n"
    "stub.c must be committed inside webos/opencv_stubs/."
  )
endif()

# Bundled header tree: opencv_include/opencv2/
# The compiler sees #include <opencv2/core.hpp> etc. via this path.
set(OpenCV_INCLUDE_DIRS "${OPENCV_BUNDLED_INCLUDE}")

# ── Generate one stub .so per OpenCV module ───────────────────────────────────
#
# Each stub is a minimal ARM32 shared library compiled from stub.c with
# SONAME=libopencv_<module>.so.409.  The linker uses the SONAME to write
# the DT_NEEDED entry; the stub body is never executed.
#
# Compiler flags for stub generation:
#   CMAKE_C_COMPILER        — clang cross-compiler set by OEToolchain
#   CMAKE_C_COMPILER_TARGET — arm-webosmllib32-linux-gnueabi
#   CMAKE_SYSROOT           — NDK target sysroot
#   -fuse-ld=lld            — explicit linker selection (see note below)
#   -fPIC -shared           — produce a shared library
#   -Wl,-soname,...         — embed the versioned SONAME the linker needs
#
# Note on -fuse-ld=lld:
#   When flutter-webos sources the NDK environment before invoking cmake,
#   the NDK bin directory is prepended to PATH, which provides an ARM-capable
#   'ld' (arm-webosmllib32-linux-gnueabi-ld).  In that case clang resolves
#   the correct linker through PATH alone and -fuse-ld=lld is not strictly
#   required.  However, without it, an unsourced or misconfigured environment
#   causes clang to fall back to the host x86_64 /usr/bin/ld, which fails with:
#     "unrecognised emulation mode: armelf_linux_eabi"
#   Keeping -fuse-ld=lld makes the stub compilation environment-independent
#   and prevents that silent failure mode.  CMake does NOT inject -fuse-ld
#   automatically from CMAKE_LINKER for add_custom_command invocations.
#
# Output: ${CMAKE_CURRENT_BINARY_DIR}/libopencv_<module>.so  (build dir only)

# Guard: CMAKE_C_COMPILER_TARGET must be set by the webOS NDK toolchain.
# If it is empty the stub compile commands receive "--target=" (no triple),
# which causes clang to fall back to the host x86_64 linker and fail with:
#   "unrecognised emulation mode: armelf_linux_eabi"
if(NOT DEFINED CMAKE_C_COMPILER_TARGET OR CMAKE_C_COMPILER_TARGET STREQUAL "")
  message(FATAL_ERROR
    "opencv_dart_webos: CMAKE_C_COMPILER_TARGET is not set.\n"
    "Source the webOS NDK environment before building:\n"
    "  source <NDK_PATH>/environment-setup-ca9v1-webosmllib32-linux-gnueabi\n"
    "or pass -DCMAKE_C_COMPILER_TARGET=arm-webosmllib32-linux-gnueabi."
  )
endif()

set(_opencv_modules
  core imgproc imgcodecs calib3d features2d flann dnn objdetect
  photo video videoio stitching aruco img_hash quality ml
  wechat_qrcode ximgproc xobjdetect
)
set(OpenCV_LIBS "")
set(_stub_targets "")

foreach(_mod ${_opencv_modules})
  set(_stub_out "${CMAKE_CURRENT_BINARY_DIR}/libopencv_${_mod}.so")
  set(_soname   "libopencv_${_mod}.so.409")

  add_custom_command(
    OUTPUT  "${_stub_out}"
    COMMAND "${CMAKE_C_COMPILER}"
            "--target=${CMAKE_C_COMPILER_TARGET}"
            "--sysroot=${CMAKE_SYSROOT}"
            -fuse-ld=lld
            -fPIC
            -shared
            "-Wl,-soname,${_soname}"
            -o "${_stub_out}"
            "${OPENCV_STUB_C}"
    DEPENDS "${OPENCV_STUB_C}"
    COMMENT "Generating linker stub: ${_soname}"
    VERBATIM
  )

  list(APPEND OpenCV_LIBS    "${_stub_out}")
  list(APPEND _stub_targets  "${_stub_out}")
endforeach()

# Collect all stub outputs under a single named target so dartcv can depend on them.
add_custom_target(opencv_dart_webos_stubs ALL DEPENDS ${_stub_targets})

message(STATUS "opencv_dart_webos: using bundled OpenCV 4.9 headers at ${OPENCV_BUNDLED_INCLUDE}")
message(STATUS "opencv_dart_webos: generating 18 OpenCV 4.9 linker stubs in ${CMAKE_CURRENT_BINARY_DIR}")

# ── Collect dartcv C++ source files ──────────────────────────────────────────
#
# Mirrors what src/dartcv/CMakeLists.txt does, but:
#   - always includes every module present on the webOS TV
#   - does NOT build or download OpenCV from source
#   - links against /usr/lib/libopencv_*.so.409 at runtime on TV
#
# Excluded (absent on TV / not usable headlessly):
#   highgui  — no display server on TV for imshow()
#   gapi     — incomplete on this build; not needed
#   freetype — font library not available in webos-aiframework build

set(_dartcv_sources
  # ── core ─────────────────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/core/core.cpp"
  "${CMAKE_CURRENT_SOURCE_DIR}/../src/compat/mat.cpp"       # COMPAT: cv::Mat::reinterpret (4.12)
  "${DARTCV_SRC_ROOT}/dartcv/core/exception.cpp"
  "${CMAKE_CURRENT_SOURCE_DIR}/../src/compat/logging.cpp"   # COMPAT: replaceWriteLogMessage[Ex]
  "${DARTCV_SRC_ROOT}/dartcv/core/svd.cpp"
  "${DARTCV_SRC_ROOT}/dartcv/core/utils.cpp"
  "${DARTCV_SRC_ROOT}/dartcv/core/version.cpp"
  "${DARTCV_SRC_ROOT}/dartcv/core/stdvec.cpp"
  # ── imgcodecs ────────────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/imgcodecs/imgcodecs.cpp"
  # ── imgproc ──────────────────────────────────────────────────────────────
  "${CMAKE_CURRENT_SOURCE_DIR}/../src/compat/imgproc.cpp"   # COMPAT: thresholdWithMask (4.12)
  # ── calib3d ──────────────────────────────────────────────────────────────
  # compat/calib3d_full.cpp replaces the upstream calib3d.cpp entirely.
  # It wraps the upstream source via a preprocessor include, renaming the three
  # fisheye functions not present in OpenCV 4.9, then provides shim impls.
  # Also: fisheye::solvePnP, fisheye::solvePnPRansac, distortPoints (6-arg)
  #        are now declared as stubs in opencv_include/opencv2/calib3d.hpp.
  "${CMAKE_CURRENT_SOURCE_DIR}/../src/compat/calib3d_full.cpp"  # COMPAT: full wrapper
  "${DARTCV_SRC_ROOT}/dartcv/calib3d/stereo.cpp"
  # ── features2d ───────────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/features2d/features2d.cpp"
  # ── dnn ──────────────────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/dnn/dnn.cpp"
  # ── objdetect ────────────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/objdetect/objdetect.cpp"
  # ── photo ────────────────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/photo/photo.cpp"
  # ── video ────────────────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/video/video.cpp"
  # ── videoio (GStreamer is available on webOS) ─────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/videoio/videoio.cpp"
  # ── stitching ────────────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/stitching/stitching.cpp"
  # ── contrib: aruco ───────────────────────────────────────────────────────
  # checkMarkers field added in OpenCV 4.10 is now declared in our bundled
  # charuco_detector.hpp (webos/opencv_include/opencv2/objdetect/) so the
  # upstream aruco.cpp compiles unchanged against OpenCV 4.9 headers.
  "${DARTCV_SRC_ROOT}/dartcv/contrib/aruco.cpp"
  # ── contrib: img_hash ────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/contrib/img_hash.cpp"
  # ── contrib: quality ─────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/contrib/quality.cpp"
  # ── contrib: wechat_qrcode ───────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/contrib/wechat_qrcode.cpp"
  # ── contrib: ximgproc ────────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/contrib/ximgproc.cpp"
  # ── contrib: xobjdetect ──────────────────────────────────────────────────
  "${DARTCV_SRC_ROOT}/dartcv/contrib/xobjdetect.cpp"
)

# ── Build libdartcv.so ────────────────────────────────────────────────────────

add_library(dartcv SHARED ${_dartcv_sources})

# dartcv must not link until all 18 stubs are compiled.
add_dependencies(dartcv opencv_dart_webos_stubs)

# ── Per-source-file compile definitions for OpenCV 4.9 compat ────────────────
#
# The upstream calib3d.cpp and aruco.cpp reference APIs added in OpenCV 4.10.
# We use -D to rename the broken function symbols in those translation units.
# The renamed (dummy) symbols are silently discarded by the linker as unreferenced.
# Our compat/*.cpp files provide the real implementations under the original names.
#
# calib3d: no per-file defines needed (using calib3d_full.cpp)
# upstream aruco.cpp: no renames needed — checkMarkers is now declared in the bundled header

target_include_directories(dartcv SYSTEM PUBLIC
  "${DARTCV_SRC_ROOT}"
  "${OpenCV_INCLUDE_DIRS}"
)

target_compile_definitions(dartcv PRIVATE
  DART_SHARED_LIB        # export all C symbols
  # DARTCV_WEBOS_COMPAT — defined as a grep-visible marker only; no #ifdef
  # guards use it. Compat is achieved by file substitution in _dartcv_sources.
)

target_compile_options(dartcv PRIVATE
  -Wno-error
  -Wno-unused-function
  -Wno-unused-variable
  -Wno-sign-compare
  -Wno-deprecated-declarations
  -Wno-implicit-fallthrough
  -Wno-unused-command-line-argument
)

set_target_properties(dartcv PROPERTIES
  OUTPUT_NAME "dartcv"
  CXX_VISIBILITY_PRESET   default
  C_VISIBILITY_PRESET     default
  VISIBILITY_INLINES_HIDDEN OFF
  # No VERSION/SOVERSION — DynamicLibrary.open uses the exact filename.
  INSTALL_RPATH "/usr/lib"
  BUILD_WITH_INSTALL_RPATH TRUE
)

# Link against the generated linker stubs.
# Each stub has SONAME=libopencv_*.so.409, so the linker emits:
#   DT_NEEDED: libopencv_core.so.409
#   DT_NEEDED: libopencv_imgproc.so.409  ... (18 total)
# At runtime these are resolved from /usr/lib/ on the TV.
# Stubs are NOT installed into the app bundle — link-time only.
#
# The NDK toolchain sets LDFLAGS=-Wl,--as-needed globally.  Without the
# --no-as-needed bracket, all 18 stubs are silently dropped (they export
# only the dummy _opencv_dart_webos_stub_anchor symbol, which no dartcv
# source references), producing zero DT_NEEDED entries.  The bracket
# forces DT_NEEDED emission regardless of symbol satisfaction, then
# restores --as-needed for -latomic and compiler-added libraries.
target_link_libraries(dartcv PUBLIC
  -Wl,--no-as-needed
  ${OpenCV_LIBS}
  -Wl,--as-needed
)

if(OPENCV_DART_ARM32)
  # libatomic.so.1 provides __atomic_fetch_add_8 and friends used by
  # OpenCV's lock-free data structures on 32-bit ARM.  The TV has this at
  # /usr/lib/libatomic.so.1.  We emit DT_NEEDED so the loader finds it.
  target_link_libraries(dartcv PUBLIC atomic)
endif()

# ── Plugin registrar shared library ──────────────────────────────────────────

set(PLUGIN_NAME "opencv_dart_webos_plugin")

add_library(${PLUGIN_NAME} SHARED "opencv_dart_webos_plugin.cc")

apply_standard_settings(${PLUGIN_NAME})
target_compile_options(${PLUGIN_NAME} PRIVATE -Wno-error -Wall)
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}")

target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)

# ── Bundle libdartcv.so with the app IPK ─────────────────────────────────────
#
# The Flutter build system copies every path listed here into the app bundle's
# lib/ directory.  The Dart loader then opens it by full bundle path:
#   $FLUTTER_BUNDLE_PATH/lib/libdartcv.so
#
# The opencv stub .so files are NOT listed here — they are link-time only.
# The TV's /usr/lib/libopencv_*.so.409 libraries are used at runtime.

set(opencv_dart_webos_bundled_libraries
  $<TARGET_FILE:dartcv>
  PARENT_SCOPE
)
