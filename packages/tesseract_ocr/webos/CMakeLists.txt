# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: Apache-2.0
#
# CMakeLists for tesseract_ocr_webos Flutter plugin — stamp R14-phase3.
#
# Linking strategy (phase3)
# --------------------------
# All OCR runs via fork()+execve("/usr/bin/tesseract") subprocess.
# libtesseract.so.5 is NOT linked or bundled — TessBaseAPI never called.
#
# liblept.so.5 stub is kept for extractTextWithRegion:
#   pixRead / pixClipRectangle / pixWrite(IFF_PNG) / pixDestroy
#   boxCreate / boxDestroy
# These are pure image-I/O; TessBaseAPI::Init() is never reached.
#
# Tessdata: not bundled. Default: /usr/share/tessdata/ on the TV.

cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "tesseract_ocr_webos")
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
  set(TESS_ARM32 TRUE)
else()
  set(TESS_ARM32 FALSE)
endif()

set(GLIBC_COMPAT_SCRIPT "${_REAL_DIR}/glibc_compat.map")

file(REAL_PATH "${CMAKE_CURRENT_SOURCE_DIR}" _REAL_DIR)
set(TESS_INCLUDE_DIR "${_REAL_DIR}/tess_include")

# Leptonica link-time stub — for region-crop (pixRead/pixClipRectangle/pixWrite).
add_library(lept_stub SHARED "${_REAL_DIR}/stubs/lept_stub.cc")
set_target_properties(lept_stub PROPERTIES
  OUTPUT_NAME  "lept"
  SOVERSION    "5"
  VERSION      "5.0.4"
  CXX_VISIBILITY_PRESET default
  INSTALL_RPATH "/usr/lib"
  BUILD_WITH_INSTALL_RPATH TRUE
)
target_compile_options(lept_stub PRIVATE -Wno-error)

# Plugin shared library
set(PLUGIN_NAME "tesseract_ocr_webos_plugin")

add_library(${PLUGIN_NAME} SHARED
  "tesseract_ocr_webos_plugin.cc"
  "log.cc"
  "${_REAL_DIR}/glibc_compat.c"
)

apply_standard_settings(${PLUGIN_NAME})
target_compile_options(${PLUGIN_NAME} PRIVATE -Wno-error -Wall)
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${TESS_INCLUDE_DIR}"
  ${PMLOG_INCLUDE_DIRS}
  ${GLIB_INCLUDE_DIRS})

target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter
  ${PMLOG_LIBRARIES}
  ${GLIB_LIBRARIES}
  -Wl,--no-as-needed
    lept_stub
  -Wl,--as-needed
  -Wl,--defsym=__libc_single_threaded=__libc_single_threaded
)

if(TESS_ARM32)
  target_link_libraries(${PLUGIN_NAME} PRIVATE atomic)
endif()

# Bundled libraries: liblept.so.5 only. libtesseract.so.5 is not bundled.
set(tesseract_ocr_webos_bundled_libraries
  $<TARGET_SONAME_FILE:lept_stub>
  PARENT_SCOPE
)
