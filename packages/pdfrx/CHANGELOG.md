## 1.0.0

* Initial release.
* Standalone PDF viewer for webOS via `dart:ffi` — no upstream `pdfrx` dependency.
* Loads `/usr/lib/libpdfium.so.1` from the webOS TV system firmware — no bundling required.
* Provides `initPdfrxWebos()` to locate and initialise the system PDFium library.
* `PdfiumDocument.load()` — open a PDF from raw bytes with optional password.
* `PdfiumPage.render()` — render a page to a `dart:ui Image` at any pixel size.
