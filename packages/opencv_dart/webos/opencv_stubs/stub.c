/* OpenCV 4.9 linker stub for webOS.
 *
 * Each stub shared library is compiled with SONAME=libopencv_<module>.so.409
 * so that the cross-linker emits a DT_NEEDED entry in libdartcv.so.
 *
 * At runtime on webOS TV the real /usr/lib/libopencv_*.so.409 libraries
 * are found first on the LD_LIBRARY_PATH / ldconfig search path and loaded
 * instead of these stubs (which are NOT shipped in the app bundle).
 *
 * WHY a dummy symbol is needed:
 *   The GNU linker applies --as-needed semantics by default: it only emits
 *   DT_NEEDED for a shared library if that library provides at least one
 *   symbol that resolves an undefined reference in the linking binary.
 *   An empty stub (zero exported symbols) causes the linker to silently
 *   omit DT_NEEDED for it, which means the runtime linker never loads the
 *   real OpenCV library and all OpenCV symbols appear undefined at dlopen
 *   time → "undefined symbol: _ZNK2cv9Algorithm4save..."
 *
 *   By exporting one dummy symbol, the linker sees a satisfied reference
 *   and always writes DT_NEEDED: libopencv_<module>.so.409 into libdartcv.so.
 *
 * SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
 * SPDX-License-Identifier: Apache-2.0
 */

/* Dummy anchor — forces DT_NEEDED emission.
 * The name must be unique per module; we use the SONAME as part of the name.
 * This symbol is never called; it is link-time only.
 * The real OpenCV library supersedes this stub at runtime.
 */
__attribute__((visibility("default")))
void _opencv_dart_webos_stub_anchor(void) {}
