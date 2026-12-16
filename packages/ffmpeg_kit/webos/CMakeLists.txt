# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: Apache-2.0
#
# CMakeLists for ffmpeg_kit_webos Flutter plugin.
#
# Linking strategy
# ────────────────
# The webOS NDK sysroot has no FFmpeg headers or stub .so files.
# We vendor minimal headers in webos/ffmpeg_include/ and build five
# thin stub shared libraries so the cross-linker emits the correct
# DT_NEEDED entries. At runtime, /usr/lib/ on the TV provides the real
# libraries: libavcodec.so.60, libavformat.so.60, libavutil.so.58,
# libswscale.so.7, libswresample.so.4.
#
# The stubs are NOT bundled in the app IPK (bundled_libraries = "").
# All five FFmpeg 6.x runtime libraries are system-resident on webOS TV.

cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "ffmpeg_kit_webos")
project(${PROJECT_NAME} LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(PkgConfig REQUIRED)
pkg_check_modules(PMLOG REQUIRED PmLogLib)
pkg_check_modules(GLIB  REQUIRED glib-2.0)

if(${CMAKE_SYSTEM_PROCESSOR} STREQUAL "arm" AND
   NOT "${CMAKE_CXX_COMPILER}" MATCHES "aarch64")
  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  add_definitions(-D__ARM_NEON)
  set(FFMPEG_KIT_ARM32 TRUE)
else()
  set(FFMPEG_KIT_ARM32 FALSE)
endif()

# ── Vendored FFmpeg headers ───────────────────────────────────────────────────
file(REAL_PATH "${CMAKE_CURRENT_SOURCE_DIR}" _REAL_DIR)
set(FFMPEG_INCLUDE_DIR "${_REAL_DIR}/ffmpeg_include")

# ── FFmpeg link-time stubs ────────────────────────────────────────────────────
# One stub per FFmpeg 6.x library. Each stub carries the correct SONAME so
# the linker emits DT_NEEDED: libXXX.so.N. At runtime on device, the real
# /usr/lib/libXXX.so.N is found first on the default LD_LIBRARY_PATH.

macro(add_ffmpeg_stub target_name src_file output_name soname_ver)
  add_library(${target_name} SHARED "${_REAL_DIR}/stubs/${src_file}")
  set_target_properties(${target_name} PROPERTIES
    OUTPUT_NAME   "${output_name}"
    SOVERSION     "${soname_ver}"
    CXX_VISIBILITY_PRESET default
    INSTALL_RPATH "/usr/lib"
    BUILD_WITH_INSTALL_RPATH TRUE
  )
  target_compile_options(${target_name} PRIVATE -Wno-error)
endmacro()

add_ffmpeg_stub(avutil_stub      avutil_stub.cc      avutil      58)
add_ffmpeg_stub(avcodec_stub     avcodec_stub.cc     avcodec     60)
add_ffmpeg_stub(avformat_stub    avformat_stub.cc    avformat    60)
add_ffmpeg_stub(swscale_stub     swscale_stub.cc     swscale     7)
add_ffmpeg_stub(swresample_stub  swresample_stub.cc  swresample  4)

# ── Plugin shared library ─────────────────────────────────────────────────────
set(PLUGIN_NAME "ffmpeg_kit_webos_plugin")

add_library(${PLUGIN_NAME} SHARED
  "ffmpeg_kit_webos_plugin.cc"
  "ffmpeg_accessors.cc"
  "log.cc"
)

apply_standard_settings(${PLUGIN_NAME})
target_compile_options(${PLUGIN_NAME} PRIVATE -Wno-error -Wall)
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${FFMPEG_INCLUDE_DIR}"
  ${PMLOG_INCLUDE_DIRS}
  ${GLIB_INCLUDE_DIRS})

# Link against stubs — emits 5 DT_NEEDED entries pointing to /usr/lib/ at runtime.
# -Wl,--no-as-needed forces DT_NEEDED emission even if no symbol is directly
# referenced (the stubs export only a stub_anchor symbol, not real FFmpeg API).
target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter
  ${PMLOG_LIBRARIES}
  ${GLIB_LIBRARIES}
  -Wl,--no-as-needed
    avutil_stub avcodec_stub avformat_stub swscale_stub swresample_stub
  -Wl,--as-needed
)

if(FFMPEG_KIT_ARM32)
  target_link_libraries(${PLUGIN_NAME} PRIVATE atomic)
endif()

# ── Bundled libraries ─────────────────────────────────────────────────────────
# Empty: all FFmpeg runtime libraries exist at /usr/lib/ on webOS TV.
# The stubs are link-time only and are NOT shipped in the app IPK.
set(ffmpeg_kit_webos_bundled_libraries
  ""
  PARENT_SCOPE
)
