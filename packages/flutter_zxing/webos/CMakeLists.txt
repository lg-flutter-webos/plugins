cmake_minimum_required(VERSION 3.16)
set(PROJECT_NAME "flutter_zxing_webos")
project(${PROJECT_NAME} LANGUAGES C CXX)

# ZXing-C++ v3.x requires C++20 (std::ranges, concepts, requires).
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ARM32: enable NEON. ZXing uses SIMD on its own buffers — no softfp heap issue.
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^arm" AND
   NOT CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64" AND
   NOT CMAKE_C_COMPILER     MATCHES "aarch64")
  add_compile_options(-mfpu=neon -mfloat-abi=softfp)
  add_definitions(-D__ARM_NEON)
endif()

# ── Vendored source root ───────────────────────────────────────────────────────
# All native source is bundled inside the plugin at src/. No external checkout
# or -DZXING_SRC_ROOT variable is required.
set(ZXING_SRC_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../src")

if(NOT EXISTS "${ZXING_SRC_ROOT}/native_zxing.cpp")
  message(FATAL_ERROR
    "Vendored source missing at: ${ZXING_SRC_ROOT}\n"
    "This is a packaging error — the plugin's src/ directory should be present.")
endif()

if(NOT EXISTS "${ZXING_SRC_ROOT}/zxing/core/CMakeLists.txt")
  message(FATAL_ERROR
    "Vendored ZXing-C++ submodule missing at: ${ZXING_SRC_ROOT}/zxing/core\n"
    "This is a packaging error — the plugin's src/zxing/core/ directory should be present.")
endif()

message(STATUS "ZXing sources (vendored): ${ZXING_SRC_ROOT}")

# ── Build libflutter_zxing.so ─────────────────────────────────────────────────
# Use ZXING_WRITERS=OLD: encodeBarcode() uses MultiFormatWriter (old backend).
# OLD avoids the ZXING_WRITERS_NEW=ON path which sets ZXING_USE_ZINT=ON and
# requires the external zint git submodule at zxing/zint/ — which is not
# vendored. Everything the plugin encodes is handled by MultiFormatWriter.
set(ZXING_WRITERS OLD)
add_subdirectory(
  "${ZXING_SRC_ROOT}/zxing/core"
  "${CMAKE_CURRENT_BINARY_DIR}/zxing_core"
  EXCLUDE_FROM_ALL
)

add_library(flutter_zxing SHARED
  "${ZXING_SRC_ROOT}/zxcommon.cpp"
  "${ZXING_SRC_ROOT}/format_bridge.cpp"
  "${ZXING_SRC_ROOT}/native_zxing.cpp"
)

target_include_directories(flutter_zxing PRIVATE "${ZXING_SRC_ROOT}")
target_link_libraries(flutter_zxing PRIVATE ZXing)

# ARM32: explicitly propagate NEON flags to the ZXing static library.
# add_compile_options() above applies only to targets in this directory scope;
# ZXing is built by add_subdirectory() into a child scope and may not inherit
# them from the toolchain default. Without NEON, ZXing's HybridBinarizer runs
# scalar — approximately 3× slower on Cortex-A9.
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^arm" AND
   NOT CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64" AND
   NOT CMAKE_C_COMPILER     MATCHES "aarch64")
  target_compile_options(ZXing PRIVATE -mfpu=neon -mfloat-abi=softfp)
  message(STATUS "ZXing NEON: propagated -mfpu=neon -mfloat-abi=softfp to ZXing target")
endif()

# ── ARM32 webOS: libatomic fix ────────────────────────────────────────────────
# __atomic_fetch_add_4 lives in /usr/lib/libatomic.so.1 which is
# NOT in LD_LIBRARY_PATH at runtime.
# target_link_options (not target_link_libraries) — upstream CMakeLists.txt
# uses the plain signature and mixing causes a CMake error.
target_link_options(flutter_zxing PRIVATE "-latomic")
set_target_properties(flutter_zxing PROPERTIES
  INSTALL_RPATH          "/usr/lib"
  BUILD_WITH_INSTALL_RPATH TRUE
)

# ── Bundle with app ───────────────────────────────────────────────────────────
set(flutter_zxing_webos_bundled_libraries
  $<TARGET_FILE:flutter_zxing>
  PARENT_SCOPE
)
