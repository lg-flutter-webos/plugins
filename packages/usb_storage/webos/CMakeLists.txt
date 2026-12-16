cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "usb_storage_webos")
project(${PROJECT_NAME} LANGUAGES CXX)

find_package(PkgConfig REQUIRED)
pkg_check_modules(PMLOG   REQUIRED PmLogLib)
pkg_check_modules(LIBUDEV REQUIRED libudev)

if(${CMAKE_SYSTEM_PROCESSOR} STREQUAL "arm" AND
   NOT "${CMAKE_CXX_COMPILER}" MATCHES "aarch64")
  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  add_definitions(-D__ARM_NEON)
endif()

add_definitions(-DOS_WEBOS)

# This value is used when generating builds using this plugin, so it must
# not be changed.
set(PLUGIN_NAME "usb_storage_webos_plugin")

add_library(${PLUGIN_NAME} SHARED
  "usb_storage_webos_plugin.cc"
  "usb_monitor.cc"
  "usb_volume.cc"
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
  ${PMLOG_INCLUDE_DIRS}
  ${LIBUDEV_INCLUDE_DIRS}
)

target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter
  ${PMLOG_LIBRARIES}
  ${LIBUDEV_LIBRARIES}
  atomic
)

# No bundled libraries — libudev.so.1 is already present on the TV.
set(usb_storage_webos_bundled_libraries
  ""
  PARENT_SCOPE
)
