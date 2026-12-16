# API Reference — pdfrx_webos

> **Note:** This is a standalone webOS PDF viewer plugin. It does not depend on the upstream `pdfrx` package. All rendering is done via `dart:ffi` bindings to the system PDFium library.

## Features

- PDF rendering via system-resident PDFium library (`/usr/lib/libpdfium.so.1`) — no bundling required
- In-memory document loading with optional password support
- Page rendering to `dart:ui Image` at arbitrary pixel dimensions
- Rotation and PDFium render flag support

## API Overview

### Classes

- **PdfiumDocument** — A loaded PDF document.
- **PdfiumPage** — A single page from a `PdfiumDocument`.

### Functions

- **initPdfrxWebos** — Loads and initialises the system PDFium library.

---

## `initPdfrxWebos()`

```dart
void initPdfrxWebos({
  void Function(String message)? logInfo,
  void Function(String message)? logError,
})
```

Locates and opens the system PDFium shared library, then calls
`FPDF_InitLibrary`. Must be called once before any `PdfiumDocument` operation.

- Idempotent — subsequent calls return immediately.
- Searches candidates in order:
  1. `/usr/lib/libpdfium.so.1`
  2. `/usr/lib/libpdfium.so.1.0.0`
  3. `/usr/lib/libpdfium.so`
- Throws `StateError` if no candidate is found or loadable.

| Parameter | Type | Description |
|-----------|------|-------------|
| `logInfo` | `void Function(String)?` | Optional info-level log callback |
| `logError` | `void Function(String)?` | Optional error-level log callback |

---

## `PdfiumDocument`

A loaded PDF document. Must be closed with `close()` when no longer needed.

### Static factory

```dart
static PdfiumDocument load(Uint8List bytes, {String? password})
```

Loads a PDF from raw bytes. Copies the bytes onto the native heap for the
lifetime of the document.

- Throws `StateError` if `initPdfrxWebos()` has not been called.
- Throws `StateError` if the bytes are not a valid PDF or the password is wrong.

| Parameter | Type | Description |
|-----------|------|-------------|
| `bytes` | `Uint8List` | Raw PDF file bytes |
| `password` | `String?` | Optional decryption password |

### Properties

| Property | Type | Description |
|----------|------|-------------|
| `pageCount` | `int` | Number of pages in the document |

### Methods

#### `openPage(int pageIndex) → PdfiumPage`

Opens the page at `pageIndex` (0-based). The caller must call
`PdfiumPage.close()` when done.

- Throws `StateError` if the document is closed or `pageIndex` is invalid.

#### `close()`

Releases the document and its native memory buffer. Idempotent.

---

## `PdfiumPage`

A single page from a `PdfiumDocument`. Must be closed with `close()`.

### Properties

| Property | Type | Description |
|----------|------|-------------|
| `width` | `double` | Page width in PDF points (1 pt = 1/72 inch) |
| `height` | `double` | Page height in PDF points |

### Methods

#### `render({required int width, required int height, int rotate = 0, int flags = 0}) → Future<dart:ui Image>`

Renders the page to a `dart:ui Image` at the given pixel dimensions.

- PDFium renders BGRA internally; this method converts to RGBA before returning.
- White background is applied automatically.

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `width` | `int` | required | Output width in pixels |
| `height` | `int` | required | Output height in pixels |
| `rotate` | `int` | `0` | Rotation: 0=0°, 1=90°, 2=180°, 3=270° |
| `flags` | `int` | `0` | PDFium render flags (see PDFium docs) |

- Throws `StateError` if the page is closed or bitmap allocation fails.

#### `close()`

Releases the native page handle. Idempotent.

---

## webOS-Specific Behavior

- `Platform.operatingSystem` returns `"android"` on webOS — `Platform.isLinux`
  is not used for detection.
- The PDFium library is loaded from the TV system firmware; no bundling is
  needed in the app.
- ARM32 devices: NEON is enabled automatically by the CMake build if the
  compiler targets ARM without AArch64.
