# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: Apache-2.0

cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "opencl_webos")
project(${PROJECT_NAME} LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Enable NEON on ARM32 (Cortex-A9 target).
if(${CMAKE_SYSTEM_PROCESSOR} STREQUAL "arm" AND
   NOT "${CMAKE_CXX_COMPILER}" MATCHES "aarch64")
  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  add_definitions(-D__ARM_NEON)
endif()

# Resolve the real plugin directory; Flutter build symlinks break relative paths.
file(REAL_PATH "${CMAKE_CURRENT_SOURCE_DIR}" _REAL_PLUGIN_WEBOS_DIR)

# Validate bundled Khronos OpenCL headers (Apache-2.0, at webos/opencl_include/).
set(OPENCL_BUNDLED_INCLUDE "${_REAL_PLUGIN_WEBOS_DIR}/opencl_include")
if(NOT EXISTS "${OPENCL_BUNDLED_INCLUDE}/CL/cl.h")
  message(FATAL_ERROR
    "opencl_webos: OpenCL headers not found at ${OPENCL_BUNDLED_INCLUDE}/CL/cl.h\n"
    "Commit Khronos OpenCL-Headers (Apache-2.0) under webos/opencl_include/CL/.")
endif()

set(PLUGIN_NAME "opencl_webos_plugin")

add_library(${PLUGIN_NAME} SHARED "opencl_webos_plugin.cc")

apply_standard_settings(${PLUGIN_NAME})
target_compile_options(${PLUGIN_NAME} PRIVATE -Wno-error -Wall)
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)

target_compile_definitions(${PLUGIN_NAME} PRIVATE
  FLUTTER_PLUGIN_IMPL
  CL_TARGET_OPENCL_VERSION=300
)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include"
)
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${OPENCL_BUNDLED_INCLUDE}"
)

# No link-time OpenCL dependency; libOpenCL.so.1 is resolved at runtime via dlopen().
# -ldl is a no-op on glibc >= 2.34 but listed for older sysroot compatibility.
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter dl)

set_target_properties(${PLUGIN_NAME} PROPERTIES
  INSTALL_RPATH "\$ORIGIN"
  BUILD_WITH_INSTALL_RPATH TRUE
)

# Nothing to bundle; libOpenCL.so.1 is provided by the TV OS at runtime.
set(opencl_webos_bundled_libraries "" PARENT_SCOPE)
