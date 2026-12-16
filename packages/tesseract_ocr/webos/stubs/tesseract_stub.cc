// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Link-time stub for libtesseract.so.5 (Tesseract 5.x).
// At runtime /usr/lib/libtesseract.so.5.0.4 on the TV is loaded instead.
extern "C" { void tesseract_webos_stub_anchor(void) {} }
