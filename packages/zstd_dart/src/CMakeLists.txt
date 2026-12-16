cmake_minimum_required(VERSION 3.10)
project(zstd_dart_webos_library VERSION 0.1.0 LANGUAGES C)

# Locate zstd C sources from the zstd_dart pub package (third_party/zstd/lib/).
# Resolution order:
#   1. -DZSTD_SRC_ROOT=<path>  (explicit override)
#   2. PACKAGE_CONFIG env var  (Flutter injects this; parse rootUri for "zstd_dart")
#   3. pub cache glob          (~/.pub-cache/hosted/pub.dev/zstd_dart-*)

if(NOT DEFINED ZSTD_SRC_ROOT)

  set(_pkg_config "$ENV{PACKAGE_CONFIG}")
  if(_pkg_config AND EXISTS "${_pkg_config}")
    file(READ "${_pkg_config}" _pkg_config_content)

    string(REGEX MATCH
      "\"name\"[ \t]*:[ \t]*\"zstd_dart\"[^}]*\"rootUri\"[ \t]*:[ \t]*\"file://([^\"]+)\""
      _match "${_pkg_config_content}")
    if(CMAKE_MATCH_1)
      set(ZSTD_SRC_ROOT "${CMAKE_MATCH_1}/third_party/zstd")
      message(STATUS "zstd_dart found via PACKAGE_CONFIG: ${CMAKE_MATCH_1}")
    else()
      # rootUri may appear before name in the JSON object
      string(REGEX MATCH
        "\"rootUri\"[ \t]*:[ \t]*\"file://([^\"]+)\"[^}]*\"name\"[ \t]*:[ \t]*\"zstd_dart\""
        _match2 "${_pkg_config_content}")
      if(CMAKE_MATCH_1)
        set(ZSTD_SRC_ROOT "${CMAKE_MATCH_1}/third_party/zstd")
        message(STATUS "zstd_dart found via PACKAGE_CONFIG (alt order): ${CMAKE_MATCH_1}")
      else()
        message(STATUS "zstd_dart not in PACKAGE_CONFIG — trying pub cache fallback")
      endif()
    endif()
  endif()

  if(NOT DEFINED ZSTD_SRC_ROOT)
    if(DEFINED ENV{DART_PUB_CACHE})
      set(_pub_cache "$ENV{DART_PUB_CACHE}")
    elseif(DEFINED ENV{PUB_CACHE})
      set(_pub_cache "$ENV{PUB_CACHE}")
    else()
      set(_pub_cache "$ENV{HOME}/.pub-cache")
    endif()

    file(GLOB _candidates LIST_DIRECTORIES true
      "${_pub_cache}/hosted/pub.dev/zstd_dart-*")
    if(_candidates)
      list(SORT _candidates)
      list(GET _candidates -1 _zstd_dart_root)
      set(ZSTD_SRC_ROOT "${_zstd_dart_root}/third_party/zstd")
      message(STATUS "zstd_dart found via pub cache: ${_zstd_dart_root}")
    endif()
  endif()

endif()

if(NOT EXISTS "${ZSTD_SRC_ROOT}/lib/zstd.h")
  message(FATAL_ERROR
    "zstd C sources not found (tried: ${ZSTD_SRC_ROOT}).\n"
    "Run 'flutter pub get' or set -DZSTD_SRC_ROOT=/path/to/zstd_dart/third_party/zstd")
endif()

message(STATUS "zstd sources: ${ZSTD_SRC_ROOT}")

file(GLOB ZSTD_COMMON_SRC   "${ZSTD_SRC_ROOT}/lib/common/*.c")
file(GLOB ZSTD_COMPRESS_SRC "${ZSTD_SRC_ROOT}/lib/compress/*.c")
file(GLOB ZSTD_DECOMP_SRC   "${ZSTD_SRC_ROOT}/lib/decompress/*.c")

add_library(zstd SHARED
  ${ZSTD_COMMON_SRC}
  ${ZSTD_COMPRESS_SRC}
  ${ZSTD_DECOMP_SRC}
)

target_include_directories(zstd PRIVATE
  "${ZSTD_SRC_ROOT}/lib"
  "${ZSTD_SRC_ROOT}/lib/common"
)

target_compile_definitions(zstd PRIVATE
  ZSTD_MULTITHREAD=0    # single-threaded, no pthread
  ZSTD_LEGACY_SUPPORT=0 # no legacy frame formats
  ZSTD_DISABLE_ASM=1    # portable C only
  # Do NOT define ZSTD_DLL_EXPORT — it triggers __declspec(dllexport) which
  # is rejected by Clang on Linux. Symbol visibility is set below instead.
)

set_target_properties(zstd PROPERTIES
  OUTPUT_NAME             "zstd"
  PUBLIC_HEADER           "${ZSTD_SRC_ROOT}/lib/zstd.h"
  C_VISIBILITY_PRESET     default   # __attribute__((visibility("default")))
  VISIBILITY_INLINES_HIDDEN OFF
)
