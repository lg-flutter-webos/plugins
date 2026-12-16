// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Minimal Tesseract C++ API header for webOS cross-compilation.
// Mirrors the ABI of libtesseract.so.5.0.4 (Tesseract 5.4.1, commit b5f279e)
// built by meta-webos-backports-5.1 for ARM32 webOS TV.
//
// ABI rules applied:
//  1. Inline functions in the real header must be inline here too — they are
//     NOT exported symbols in libtesseract.so.5. Declaring them non-inline
//     causes the compiler to emit an external UND reference that the linker
//     can never satisfy.
//  2. The destructor is virtual in the real class. Declaring it non-virtual
//     changes the vtable layout and breaks the ABI.
//  3. ETEXT_DESC is a class inside namespace tesseract. Using void* instead
//     changes the mangled symbol name and causes an undefined symbol error.
//  4. Leptonica functions are C linkage — must be in extern "C".
//
// Validated against 12 UND symbols from the plugin .so:
//   All 11 non-inline symbols match real exports.
//   Init(3-param) is inline → forwards to exported Init(8-param).

#ifndef TESSERACT_BASEAPI_H_
#define TESSERACT_BASEAPI_H_

#include <cstdint>
#include <vector>
#include <string>
#include "leptonica/allheaders.h"

namespace tesseract {

// ── Enumerations (must match Tesseract source exactly) ────────────────────────
enum PageSegMode {
    PSM_OSD_ONLY            =  0,
    PSM_AUTO_OSD            =  1,
    PSM_AUTO_ONLY           =  2,
    PSM_AUTO                =  3,
    PSM_SINGLE_COLUMN       =  4,
    PSM_SINGLE_BLOCK_VERT_TEXT = 5,
    PSM_SINGLE_BLOCK        =  6,
    PSM_SINGLE_LINE         =  7,
    PSM_SINGLE_WORD         =  8,
    PSM_CIRCLE_WORD         =  9,
    PSM_SINGLE_CHAR         = 10,
    PSM_SPARSE_TEXT         = 11,
    PSM_SPARSE_TEXT_OSD     = 12,
    PSM_RAW_LINE            = 13,
    PSM_COUNT
};

enum OcrEngineMode {
    OEM_TESSERACT_ONLY          = 0,
    OEM_LSTM_ONLY               = 1,
    OEM_TESSERACT_LSTM_COMBINED = 2,
    OEM_DEFAULT                 = 3,
};

// ── Forward declarations (opaque — no definition needed by the plugin) ────────
class ETEXT_DESC;   // progress/cancel monitor; plugin always passes nullptr
class ResultIterator;
class PageIterator;

// ── TessBaseAPI ───────────────────────────────────────────────────────────────
// Only the methods actually called by the plugin are declared.
// The destructor is virtual to match the real class vtable layout.
class TessBaseAPI {
 public:
    TessBaseAPI();
    virtual ~TessBaseAPI();   // virtual — matches real class, preserves vtable

    // ── Version ──────────────────────────────────────────────────────────────
    // Exported symbol: _ZN9tesseract11TessBaseAPI7VersionEv
    static const char* Version();

    // ── Initialisation ───────────────────────────────────────────────────────
    // Only the 8-param overload is a real exported symbol:
    //   _ZN9tesseract11TessBaseAPI4InitEPKcS2_NS_13OcrEngineModeEPPciPKSt6vectorISsSaISsEES9_b
    // The 3-param and 2-param overloads are INLINE in the real header and
    // forward to the 8-param one.  Replicating them as inline here ensures
    // the compiler generates a direct call to the 8-param exported symbol
    // instead of emitting an unresolvable external reference.
    int Init(const char* datapath, const char* language, OcrEngineMode mode,
             char** configs, int configs_size,
             const std::vector<std::string>* vars_vec,
             const std::vector<std::string>* vars_values,
             bool set_only_non_debug_params);

    // Inline — NOT a separate exported symbol. Mirrors Tesseract 5.4.1 header.
    inline int Init(const char* datapath, const char* language,
                    OcrEngineMode oem) {
        return Init(datapath, language, oem,
                    nullptr, 0, nullptr, nullptr, false);
    }

    // Inline — NOT a separate exported symbol.
    inline int Init(const char* datapath, const char* language) {
        return Init(datapath, language, OEM_DEFAULT,
                    nullptr, 0, nullptr, nullptr, false);
    }

    // ── Lifecycle ────────────────────────────────────────────────────────────
    // Exported: _ZN9tesseract11TessBaseAPI3EndEv
    void End();
    // Exported: _ZN9tesseract11TessBaseAPI5ClearEv
    void Clear();

    // ── Configuration ────────────────────────────────────────────────────────
    // Exported: _ZN9tesseract11TessBaseAPI14SetPageSegModeENS_11PageSegModeE
    void SetPageSegMode(PageSegMode mode);

    // ── Input ─────────────────────────────────────────────────────────────────
    // Exported: _ZN9tesseract11TessBaseAPI8SetImageEP3Pix
    void SetImage(PIX* pix);

    // ── Recognition ──────────────────────────────────────────────────────────
    // Exported: _ZN9tesseract11TessBaseAPI9RecognizeEPNS_10ETEXT_DESCE
    // ETEXT_DESC is in namespace tesseract — using void* would produce
    // a different (broken) mangled name.
    int Recognize(ETEXT_DESC* monitor);

    // ── Output ───────────────────────────────────────────────────────────────
    // Exported: _ZN9tesseract11TessBaseAPI11GetUTF8TextEv
    char* GetUTF8Text();
    // Exported: _ZN9tesseract11TessBaseAPI12MeanTextConfEv
    int   MeanTextConf();
    // Exported: _ZN9tesseract11TessBaseAPI18AllWordConfidencesEv
    int*  AllWordConfidences();
};

}  // namespace tesseract

#endif  // TESSERACT_BASEAPI_H_
