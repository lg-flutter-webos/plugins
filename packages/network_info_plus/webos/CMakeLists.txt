# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: BSD-3-Clause
#
# Filter logs on TV:
#   PmLogCtl set network_info_plus_webos debug

cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "network_info_plus")
project(${PROJECT_NAME} LANGUAGES CXX)

find_package(PkgConfig)
pkg_check_modules(PMLOG REQUIRED PmLogLib)

set(CMAKE_CXX_STANDARD 14)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ARM32 softfp (webOS TV Cortex-A9)
if(CMAKE_SYSTEM_PROCESSOR STREQUAL "arm" AND
   NOT CMAKE_CXX_COMPILER MATCHES "aarch64")
  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  add_definitions(-D__ARM_NEON)
endif()

set(PLUGIN_NAME "network_info_plus_webos_plugin")

add_library(${PLUGIN_NAME} SHARED
  "network_info_plus_webos_plugin.cc"
  "network_info.cc"
  "log.cc"
)

apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}"
  ${PMLOG_INCLUDE_DIRS})

target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter
  ${PMLOG_LIBRARIES}
  atomic
)

set(network_info_plus_bundled_libraries
  ""
  PARENT_SCOPE
)
