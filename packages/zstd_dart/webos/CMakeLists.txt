cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "zstd_dart_webos")
project(${PROJECT_NAME} LANGUAGES C)

# webOS ships /usr/lib/libzstd.so.1 on device — use it by default.
# The Dart loader (zstd_loader.dart) tries the system lib first, then the
# bundled fallback. Set ZSTD_USE_SYSTEM_LIB=OFF to force bundling instead.
option(ZSTD_USE_SYSTEM_LIB
  "Use /usr/lib/libzstd.so.1 on device; do not bundle libzstd.so" ON)

# Build libzstd.so from source (serves as the bundled fallback).
add_subdirectory(
  "${CMAKE_CURRENT_SOURCE_DIR}/../src"
  "${CMAKE_CURRENT_BINARY_DIR}/shared"
)

# ARM32: disable NEON to prevent heap corruption under -mfloat-abi=softfp.
# The toolchain injects -mfpu=neon; appending -mfpu=vfpv3-d16 overrides it
# (Clang uses the last -mfpu= seen). ZSTD_NO_INTRINSICS disables zstd's SIMD.
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^arm" AND
   NOT CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64" AND
   NOT CMAKE_C_COMPILER     MATCHES "aarch64")
  target_compile_options(zstd PRIVATE "-mfpu=vfpv3-d16")
  target_compile_definitions(zstd PRIVATE ZSTD_NO_INTRINSICS=1)
  message(STATUS
    "zstd_dart_webos: ARM32 — NEON disabled (${CMAKE_SYSTEM_PROCESSOR})")
endif()

if(ZSTD_USE_SYSTEM_LIB)
  message(STATUS "zstd_dart_webos: using system /usr/lib/libzstd.so.1")
  # Do not set zstd_dart_webos_bundled_libraries — Flutter skips bundling.
else()
  message(STATUS "zstd_dart_webos: bundling compiled libzstd.so")
  set(zstd_dart_webos_bundled_libraries $<TARGET_FILE:zstd> PARENT_SCOPE)
endif()
