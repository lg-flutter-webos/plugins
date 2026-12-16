# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: Apache-2.0

cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "flutter_onnxruntime_webos")
project(${PROJECT_NAME} LANGUAGES CXX)

# ARM32 NEON
if(${CMAKE_SYSTEM_PROCESSOR} STREQUAL "arm" AND
   NOT "${CMAKE_CXX_COMPILER}" MATCHES "aarch64")
  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  add_definitions(-D__ARM_NEON)
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(PkgConfig)
pkg_check_modules(PMLOG REQUIRED PmLogLib)

# ORT link stub — provides DT_NEEDED: libonnxruntime_1_20.so.1 in the plugin .so.
# Bundled in the app lib/ dir so BIND_NOW can resolve it from $ORIGIN before
# the embedder's LD_LIBRARY_PATH (Flutter dir only) blocks /usr/lib search.
add_library(onnxruntime_linkstub SHARED "ort_stub.cc")
target_include_directories(onnxruntime_linkstub PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/ort_include")
target_compile_options(onnxruntime_linkstub PRIVATE -Wno-error)
set_target_properties(onnxruntime_linkstub PROPERTIES
    OUTPUT_NAME           "onnxruntime_1_20"
    SOVERSION             "1"
    VERSION               "1.20.1"
    CXX_VISIBILITY_PRESET default)

set(PLUGIN_NAME "flutter_onnxruntime_webos_plugin")

add_library(${PLUGIN_NAME} SHARED
    "flutter_onnxruntime_webos_plugin.cc"
    "log.cc"
    "src/session_manager.cc"
    "src/tensor_manager.cc"
)

apply_standard_settings(${PLUGIN_NAME})
target_compile_options(${PLUGIN_NAME} PRIVATE -Wno-error -Wall)
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)

# FLUTTER_PLUGIN_IMPL  — activates visibility(default) on the C export symbol.
# ORT_API_MANUAL_INIT  — prevents onnxruntime_cxx_api.h global init at dlopen.
#   Without it the init runs before RegisterWithRegistrar and may crash silently.
target_compile_definitions(${PLUGIN_NAME} PRIVATE
    FLUTTER_PLUGIN_IMPL
    ORT_API_MANUAL_INIT
)

target_include_directories(${PLUGIN_NAME} INTERFACE
    "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/src"
    "${CMAKE_CURRENT_SOURCE_DIR}/ort_include"
    ${PMLOG_INCLUDE_DIRS})

target_link_libraries(${PLUGIN_NAME} PRIVATE
    flutter
    onnxruntime_linkstub
    ${PMLOG_LIBRARIES}
    atomic)

# Bundle the ORT stub — required for BIND_NOW resolution at $ORIGIN.
set(flutter_onnxruntime_webos_bundled_libraries
    $<TARGET_FILE:onnxruntime_linkstub>
    PARENT_SCOPE)
