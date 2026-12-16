// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Link-time stub for liblept.so.5 (Leptonica 5.x).
// At runtime /usr/lib/liblept.so.5.0.4 on the TV is loaded instead.
extern "C" { void lept_webos_stub_anchor(void) {} }
