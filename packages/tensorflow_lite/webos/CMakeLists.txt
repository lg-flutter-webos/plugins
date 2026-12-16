cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "tensorflow_lite_webos")
project(${PROJECT_NAME} LANGUAGES C CXX)

# ---------------------------------------------------------------------------
# Platform logging (PmLogLib) — present on every webOS device
# ---------------------------------------------------------------------------
find_package(PkgConfig REQUIRED)
pkg_check_modules(PMLOG REQUIRED PmLogLib)

# ---------------------------------------------------------------------------
# ARM soft-float / NEON for 32-bit ARM targets
# ---------------------------------------------------------------------------
if(${CMAKE_SYSTEM_PROCESSOR} STREQUAL "arm" AND
   NOT "${CMAKE_CXX_COMPILER}" MATCHES "aarch64")
  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  add_definitions(-D__ARM_NEON)
endif()

# ---------------------------------------------------------------------------
# Plugin shared library
# This value is used when generating builds using this plugin, so it must
# not be changed.
# ---------------------------------------------------------------------------
set(PLUGIN_NAME "tensorflow_lite_webos_plugin")

add_library(${PLUGIN_NAME} SHARED
  "log.cc"
  "tflite_loader.cc"
  "delegate_factory.cc"
  "interpreter_manager.cc"
  "tensorflow_lite_webos_plugin.cc"
)

apply_standard_settings(${PLUGIN_NAME})

set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)

target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

# Include directories.
# third_party/tensorflow_lite_c must be first — vendored TFLite headers
# take precedence over any SDK sysroot path (SDK has no TFLite headers).
set(TFLITE_VENDORED_INCLUDE_DIR
    "${CMAKE_CURRENT_SOURCE_DIR}/third_party/tensorflow_lite_c")

target_include_directories(${PLUGIN_NAME}
  INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include"
  PRIVATE
    "${TFLITE_VENDORED_INCLUDE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}"
    ${PMLOG_INCLUDE_DIRS}
)

# libtensorflow-lite.so is present on every webOS TV at /usr/lib/.
# It is NOT linked at build time — the NDK sysroot has no stub.
# All symbols are resolved at runtime via dlopen/dlsym in tflite_loader.cc.
# dl is required for dlopen/dlsym in tflite_loader.cc and delegate_factory.cc.
target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter
  ${PMLOG_LIBRARIES}
  dl
  atomic
)

# ---------------------------------------------------------------------------
# Bundled libraries — nothing to bundle; libtensorflow-lite.so is a
# platform library already present on every webOS TV.
# ---------------------------------------------------------------------------
set(tensorflow_lite_webos_bundled_libraries
  ""
  PARENT_SCOPE
)
