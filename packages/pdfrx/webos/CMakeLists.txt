# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: Apache-2.0
#
# Plugin CMakeLists for pdfrx_webos.
# Builds the registrar glue and handles the getPlatformVersion MethodChannel.
# All PDF rendering is done in Dart via FFI (pdfium_dart) — no C++ PDF code.
# The PDFium library (/usr/lib/libpdfium.so.1) is already on-device —
# no bundling or extra CMakeLists changes needed in the app.

cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "pdfrx_webos")
project(${PROJECT_NAME} LANGUAGES CXX)

if(${CMAKE_SYSTEM_PROCESSOR} STREQUAL "arm" AND
   NOT "${CMAKE_CXX_COMPILER}" MATCHES "aarch64")
  add_compile_options(-mfpu=neon)
  add_definitions(-D__ARM_NEON)
endif()

set(PLUGIN_NAME "pdfrx_webos_plugin")

add_library(${PLUGIN_NAME} SHARED
  "pdfrx_webos_plugin.cc"
)

apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}")

target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)

# No libraries to bundle — PDFium is loaded directly from /usr/lib/ on-device.
set(pdfrx_webos_bundled_libraries "" PARENT_SCOPE)
