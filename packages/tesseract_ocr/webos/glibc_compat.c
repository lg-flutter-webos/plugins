/*
 * SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
 * SPDX-License-Identifier: Apache-2.0
 *
 * glibc 2.4 compatibility shim.
 *
 * Clang at -O3 emits a reference to __libc_single_threaded@GLIBC_2.32 for
 * its string/memory loop-optimisation path (checking whether the process is
 * single-threaded to skip memory barriers).
 *
 * The webOS TV ships glibc 2.4. When __libc_single_threaded is not present
 * the dynamic linker fails to load the plugin .so.
 *
 * This translation unit provides a local definition of __libc_single_threaded
 * (value 0 = "assume multi-threaded, always take the safe path") which is
 * linked into the plugin .so via -Wl,--defsym.  The linker version script
 * (glibc_compat.map) then binds any GLIBC_2.32 versioned reference to this
 * local copy instead of the missing system symbol.
 */

/* Clang treats __libc_single_threaded as volatile char.
 * Value 0 = multi-threaded (conservative; never skips barriers).
 * This is the safe default: if we claimed single-threaded (1) and the app
 * later spawns threads the compiler-emitted code would skip required barriers.
 */
volatile char __libc_single_threaded = 0;
