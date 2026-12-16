// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Link-time stub for libavcodec.so.60 (FFmpeg 6.x).
// At runtime, /usr/lib/libavcodec.so.60 is loaded by the dynamic linker.
// This stub only exists so the cross-linker emits DT_NEEDED: libavcodec.so.60.

extern "C" {
    void avcodec_webos_stub_anchor(void) {}
}
