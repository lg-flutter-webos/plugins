# SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
# SPDX-License-Identifier: Apache-2.0
#
# CMakeLists for webcrypto_webos Flutter plugin.
#
# Architecture
# ────────────
# This plugin ships a bundled libwebcrypto.so built from the BoringSSL sources
# that are already embedded in the webcrypto.dart package.  The library exposes:
#
#   • Every BoringSSL crypto symbol prefixed with "webcrypto_" (the prefix
#     set by -DBORINGSSL_PREFIX=webcrypto).  These are exactly the symbols that
#     webcrypto's Dart impl_ffi @Native bindings look for via
#     DynamicLibrary.process().
#   • webcrypto_get_CBB_size() — the one extra C helper in webcrypto.dart/src/.
#
# The plugin_registrar C++ target (webcrypto_webos_plugin) is a minimal shim
# that handles only the "getPlatformVersion" MethodChannel call.  All real
# cryptography is done in Dart by the webcrypto impl_ffi layer after the Dart
# plugin class (WebcryptoWebosPlugin.registerWith) pre-loads libwebcrypto.so.
#
# BoringSSL sources
# ─────────────────
# The sources are consumed from the WEBCRYPTO_DART_ROOT tree, which the app's
# CMake invocation must pass as a cache variable:
#
#   -DWEBCRYPTO_DART_ROOT=<path-to-webcrypto.dart>
#
# If the variable is not set we fall back to the relative path that is correct
# when this file lives inside flutter-webos-plugins and webcrypto.dart is a
# sibling checkout (both under /vol/users/hariharan.n/M2/).
#
# webOS cross-compilation notes
# ─────────────────────────────
# • ARM32 softfp ABI — -mfpu=neon -mfloat-abi=softfp required.
# • aarch64 — no special flags.
# • OPENSSL_NO_ASM used for any arch without a matching ASM sources list so the
#   pure-C fallback is used instead (safe, slightly slower).
# • libatomic needed on ARM32 for 64-bit atomic ops in BoringSSL.
# • -DBORINGSSL_PREFIX=webcrypto avoids symbol conflicts with any system OpenSSL.
# • -DOPENSSL_SMALL trades performance for ~40 % smaller binary.

cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "webcrypto_webos")
project(${PROJECT_NAME} LANGUAGES C CXX ASM)

# ── C++ standard ──────────────────────────────────────────────────────────────
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ── Architecture detection ────────────────────────────────────────────────────
if(${CMAKE_SYSTEM_PROCESSOR} STREQUAL "arm" AND
   NOT "${CMAKE_CXX_COMPILER}" MATCHES "aarch64")
  # ARM32 with softfp ABI (webOS TV uses softfp, never hardfp).
  #
  # The OEToolchainConfig.cmake sets CMAKE_C_COMPILER_TARGET and
  # CMAKE_CXX_COMPILER_TARGET to "arm-webosmllib32-linux-gnueabi" via the
  # --target flag baked into $CFLAGS / $CXXFLAGS.  However it does NOT set
  # CMAKE_ASM_COMPILER_TARGET, so when CMake invokes clang to assemble .S
  # files the --target flag is missing and clang defaults to the host
  # (x86_64), producing x86_64 ELF objects that the ARM32 linker rejects
  # with "file not recognized: file format not recognized".
  #
  # Fix: copy the C compiler target to the ASM compiler target, and add the
  # ABI flags to CMAKE_ASM_FLAGS so they reach every .S compilation.
  if(DEFINED CMAKE_C_COMPILER_TARGET AND NOT CMAKE_C_COMPILER_TARGET STREQUAL "")
    set(CMAKE_ASM_COMPILER_TARGET "${CMAKE_C_COMPILER_TARGET}")
    message(STATUS "webcrypto_webos: ARM32 ASM target set to ${CMAKE_ASM_COMPILER_TARGET}")
  endif()

  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  # The toolchain triple arm-webosmllib32-linux-gnueabi defaults to ARMv4T
  # baseline.  BoringSSL's x25519-asm-arm.S uses `strd`/`ldrd` with the
  # 2-register form which requires ARMv5TE, and also uses NEON instructions
  # which require ARMv7-A.  The actual webOS TV CPU is Cortex-A9 (ARMv7-A),
  # so specifying -march=armv7-a is correct and matches the hardware.
  # This flag must go into CMAKE_ASM_FLAGS (not just add_compile_options)
  # because CMake uses a separate code path for .S files.
  set(CMAKE_ASM_FLAGS "${CMAKE_ASM_FLAGS} -march=armv7-a -mfpu=neon -mfloat-abi=softfp")
  add_definitions(-D__ARM_NEON)
  set(WEBCRYPTO_WEBOS_ARM32 TRUE)
else()
  set(WEBCRYPTO_WEBOS_ARM32 FALSE)
endif()

# ── Locate the webcrypto.dart source tree ────────────────────────────────────
# Resolution order (first success wins):
#   1. -DWEBCRYPTO_DART_ROOT=<path>  (explicit override — oe-build recipes)
#   2. .dart_tool/package_config.json relative to CMAKE_SOURCE_DIR
#      Flutter places package_config.json at <app>/.dart_tool/ and sets
#      CMAKE_SOURCE_DIR to <app>/webos/, so the config is one level up.
#      Paths tried:
#        ${CMAKE_SOURCE_DIR}/../.dart_tool/package_config.json  (normal)
#        ${CMAKE_SOURCE_DIR}/.dart_tool/package_config.json     (fallback)

if(NOT DEFINED WEBCRYPTO_DART_ROOT)

  # Candidate package_config.json locations
  set(_pkg_config_candidates
    "${CMAKE_SOURCE_DIR}/../.dart_tool/package_config.json"
    "${CMAKE_SOURCE_DIR}/.dart_tool/package_config.json"
  )

  foreach(_candidate IN LISTS _pkg_config_candidates)
    cmake_path(NORMAL_PATH _candidate OUTPUT_VARIABLE _candidate_norm)
    if(EXISTS "${_candidate_norm}")
      file(READ "${_candidate_norm}" _pkg_config_content)
      message(STATUS "webcrypto_webos: reading ${_candidate_norm}")

      # package_config.json is pretty-printed — allow whitespace around ":"
      # rootUri can be:
      #   "file:///absolute/path"  — pub cache (absolute)
      #   "../../relative/path"    — local path override (relative to config)
      # Pattern A: name before rootUri
      string(REGEX MATCH
        "\"name\"[ \t\r\n]*:[ \t\r\n]*\"webcrypto\"[^}]*\"rootUri\"[ \t\r\n]*:[ \t\r\n]*\"([^\"]+)\""
        _matchA "${_pkg_config_content}")
      if(CMAKE_MATCH_1)
        set(_raw_uri "${CMAKE_MATCH_1}")
      else()
        # Pattern B: rootUri before name
        string(REGEX MATCH
          "\"rootUri\"[ \t\r\n]*:[ \t\r\n]*\"([^\"]+)\"[^}]*\"name\"[ \t\r\n]*:[ \t\r\n]*\"webcrypto\""
          _matchB "${_pkg_config_content}")
        if(CMAKE_MATCH_1)
          set(_raw_uri "${CMAKE_MATCH_1}")
        endif()
      endif()

      if(DEFINED _raw_uri)
        # Strip "file://" prefix for absolute file URIs
        string(REGEX REPLACE "^file://" "" _resolved_uri "${_raw_uri}")

        if(IS_ABSOLUTE "${_resolved_uri}")
          # Absolute path (from pub cache: file:///path/to/webcrypto-x.y.z)
          set(WEBCRYPTO_DART_ROOT "${_resolved_uri}")
        else()
          # Relative path (local dependency_overrides: ../../third_party/...)
          # Resolve relative to the directory containing package_config.json
          get_filename_component(_config_dir "${_candidate_norm}" DIRECTORY)
          get_filename_component(WEBCRYPTO_DART_ROOT
            "${_config_dir}/${_resolved_uri}" ABSOLUTE)
        endif()
        message(STATUS "webcrypto_webos: webcrypto located at: ${WEBCRYPTO_DART_ROOT}")
        unset(_raw_uri)
        break()
      endif()
    endif()
  endforeach()

endif()

if(NOT DEFINED WEBCRYPTO_DART_ROOT)
  message(FATAL_ERROR
    "webcrypto_webos: could not locate the webcrypto package.\n"
    "Tried reading .dart_tool/package_config.json relative to:\n"
    "  ${CMAKE_SOURCE_DIR}\n"
    "Ensure 'flutter pub get' has been run in the app directory first.\n"
    "Or pass -DWEBCRYPTO_DART_ROOT=<path> to cmake explicitly.")
endif()

# ── Validate the resolved root ────────────────────────────────────────────────
foreach(_required_file
    "pubspec.yaml"
    "src/webcrypto.c"
    "third_party/boringssl/sources.cmake")
  if(NOT EXISTS "${WEBCRYPTO_DART_ROOT}/${_required_file}")
    message(FATAL_ERROR
      "webcrypto_webos: required file missing in webcrypto package:\n"
      "  ${WEBCRYPTO_DART_ROOT}/${_required_file}\n"
      "The resolved path may be incorrect. Check WEBCRYPTO_DART_ROOT.")
  endif()
endforeach()

message(STATUS "webcrypto_webos: WEBCRYPTO_DART_ROOT = ${WEBCRYPTO_DART_ROOT}")

# ── BoringSSL source root (required by sources.cmake) ────────────────────────
set(BORINGSSL_ROOT "${WEBCRYPTO_DART_ROOT}/third_party/boringssl/")

# sources.cmake defines:
#   crypto_sources
#   crypto_sources_linux_aarch64
#   crypto_sources_linux_arm
#   crypto_sources_linux_x86_64   (etc.)
include("${BORINGSSL_ROOT}sources.cmake")

# ── Platform / arch selection (mirrors webcrypto's src/CMakeLists.txt) ────────
if("${CMAKE_SYSTEM_PROCESSOR}" STREQUAL "x86_64" OR
   "${CMAKE_SYSTEM_PROCESSOR}" STREQUAL "amd64")
  set(BSSL_ARCH "x86_64")
elseif("${CMAKE_SYSTEM_PROCESSOR}" STREQUAL "x86" OR
       "${CMAKE_SYSTEM_PROCESSOR}" STREQUAL "i386" OR
       "${CMAKE_SYSTEM_PROCESSOR}" STREQUAL "i686")
  set(BSSL_ARCH "x86")
elseif("${CMAKE_SYSTEM_PROCESSOR}" STREQUAL "aarch64" OR
       "${CMAKE_SYSTEM_PROCESSOR}" STREQUAL "arm64")
  set(BSSL_ARCH "aarch64")
elseif("${CMAKE_SYSTEM_PROCESSOR}" MATCHES "^arm")
  set(BSSL_ARCH "arm")
elseif("${CMAKE_SYSTEM_PROCESSOR}" STREQUAL "ppc64le")
  set(BSSL_ARCH "ppc64le")
else()
  set(BSSL_ARCH "generic")
endif()

set(BSSL_PLATFORM "linux")   # webOS is Linux-based

# If no platform-specific ASM list exists, disable ASM entirely.
if(NOT DEFINED crypto_sources_${BSSL_PLATFORM}_${BSSL_ARCH})
  add_definitions(-DOPENSSL_NO_ASM)
  set(crypto_sources_${BSSL_PLATFORM}_${BSSL_ARCH} "")
else()
  message(STATUS "webcrypto_webos: using ASM for ${BSSL_PLATFORM}/${BSSL_ARCH}")
endif()

# ── Build libwebcrypto.so ─────────────────────────────────────────────────────
#
# This shared library bundles:
#   • All BoringSSL crypto C/C++/ASM sources (with BORINGSSL_PREFIX=webcrypto)
#   • webcrypto.c (exposes webcrypto_get_CBB_size() used by Dart FFI)
#
# Symbol visibility: default for exported symbols (needed so DynamicLibrary
# .process() can find them), hidden for internal BoringSSL internals.

add_library(webcrypto SHARED
  "${WEBCRYPTO_DART_ROOT}/src/webcrypto.c"
  "${WEBCRYPTO_DART_ROOT}/src/symbols.generated.c"
  ${crypto_sources}
  ${crypto_sources_${BSSL_PLATFORM}_${BSSL_ARCH}}
)

target_include_directories(webcrypto PRIVATE
  "${BORINGSSL_ROOT}src/include/"
  "${BORINGSSL_ROOT}src/gen/"
  "${WEBCRYPTO_DART_ROOT}/src/"
)

target_compile_definitions(webcrypto PRIVATE
  # Prefix all BoringSSL symbols with "webcrypto_" to avoid clashes with
  # the system OpenSSL (libssl.so.3 / libcrypto.so.3) that is also present
  # on webOS TV at /usr/lib.
  BORINGSSL_PREFIX=webcrypto
  # Trade performance for ~40 % smaller binary (same flag used upstream).
  OPENSSL_SMALL
  # ── Symbol visibility fix ──────────────────────────────────────────────────
  # TV probe result (DynamicLibrary.open + lookup): 1/14 symbols found.
  # Only webcrypto_get_CBB_size (WEBCRYPTO_EXPORT, explicit visibility) was
  # exported. All 13 BoringSSL symbols (OPENSSL_EXPORT) were hidden because:
  #   - C_VISIBILITY_PRESET=hidden adds -fvisibility=hidden to every TU
  #   - Without BORINGSSL_SHARED_LIBRARY, OPENSSL_EXPORT expands to nothing
  #   - Without BORINGSSL_IMPLEMENTATION, no visibility("default") is applied
  # With both macros defined, base.h sets:
  #   OPENSSL_EXPORT = __attribute__((visibility("default")))
  # This overrides -fvisibility=hidden for all public BoringSSL API symbols,
  # placing them in .dynsym so DynamicLibrary.lookup() can find them.
  # Internal BoringSSL symbols (not declared OPENSSL_EXPORT) remain hidden.
  BORINGSSL_SHARED_LIBRARY
  BORINGSSL_IMPLEMENTATION
)

# Suppress warnings from BoringSSL sources — they are third-party code and
# apply_standard_settings would add -Werror which we must not propagate here.
target_compile_options(webcrypto PRIVATE
  -Wno-error
  -Wno-unused-function
  -Wno-unused-variable
  -Wno-sign-compare
  -Wno-implicit-fallthrough
  # Suppress the "argument unused during compilation" warning that clang emits
  # when -mfpu/-mfloat-abi appear on ASM link lines on newer toolchains.
  -Wno-unused-command-line-argument
)

set_target_properties(webcrypto PROPERTIES
  # All BoringSSL internals hidden; only WEBCRYPTO_EXPORT symbols visible.
  C_VISIBILITY_PRESET   hidden
  CXX_VISIBILITY_PRESET hidden
  VISIBILITY_INLINES_HIDDEN ON
  # No VERSION/SOVERSION — the Dart loader opens the library by the exact name
  # "libwebcrypto.so" via DynamicLibrary.open(). Using VERSION/SOVERSION causes
  # CMake to install "libwebcrypto.so.0.6.2" instead of "libwebcrypto.so",
  # which prevents the Dart loader from finding it at runtime.
  OUTPUT_NAME "webcrypto"
  # Embed RPATH so the loader finds libatomic at runtime on ARM32.
  INSTALL_RPATH "/usr/lib"
  BUILD_WITH_INSTALL_RPATH TRUE
)

if(WEBCRYPTO_WEBOS_ARM32)
  target_link_libraries(webcrypto PRIVATE atomic)
endif()

# ── Plugin registrar shared library ──────────────────────────────────────────
#
# webcrypto_webos_plugin.so handles the "webcrypto_webos" MethodChannel.
# It does NOT link against webcrypto — the native crypto library is loaded
# at runtime by the Dart side via DynamicLibrary.open().

set(PLUGIN_NAME "webcrypto_webos_plugin")

add_library(${PLUGIN_NAME} SHARED
  "webcrypto_webos_plugin.cc"
)

apply_standard_settings(${PLUGIN_NAME})
target_compile_options(${PLUGIN_NAME} PRIVATE -Wno-error -Wall)
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}")

target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)

# ── Bundle both libraries with the app ────────────────────────────────────────
#
# The Flutter build system copies every path listed here into the app bundle's
# lib/ directory.  The Dart loader then opens libwebcrypto.so by its full
# bundle path ($FLUTTER_BUNDLE_PATH/lib/libwebcrypto.so).

set(webcrypto_webos_bundled_libraries
  $<TARGET_FILE:webcrypto>
  PARENT_SCOPE
)
