// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

// webOS PDF viewer plugin — zero external Dart dependency.
//
// Wraps the system /usr/lib/libpdfium.so.1 directly via dart:ffi.
// No upstream pdfrx package is required anywhere.
//
// Public API:
//   initPdfrxWebos()       — locate & open the system pdfium .so
//   PdfiumDocument.load()  — open a PDF from raw bytes
//   PdfiumDocument        — page count, open/close lifecycle
//   PdfiumPage            — width, height, render → dart:ui Image
//
// Typical usage:
//   void main() {
//     initPdfrxWebos(logInfo: ..., logError: ...);
//     runApp(const MyApp());
//   }
//
//   // Later, inside a widget:
//   final doc = PdfiumDocument.load(bytes);
//   final page = doc.openPage(0);
//   final image = await page.render(width: 1280, height: 1810);
//   page.close();
//   doc.close();

library pdfrx_webos;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ═════════════════════════════════════════════════════════════════════════════
// Minimal native allocator — loaded from libc (no package:ffi needed)
// ═════════════════════════════════════════════════════════════════════════════

// malloc/free from the C runtime. Loaded lazily on first use.
// Using DynamicLibrary.process() so we pick up whatever libc the process
// already has mapped — no hard-coded soname needed.
typedef _MallocNative = Pointer<Uint8> Function(IntPtr size);
typedef _MallocDart = Pointer<Uint8> Function(int size);
typedef _FreeNative = Void Function(Pointer<Uint8> ptr);
typedef _FreeDart = void Function(Pointer<Uint8> ptr);

late final _MallocDart _cMalloc;
late final _FreeDart _cFree;
bool _libcBound = false;

void _ensureLibc() {
  if (_libcBound) return;
  final proc = DynamicLibrary.process();
  _cMalloc = proc.lookupFunction<_MallocNative, _MallocDart>('malloc');
  _cFree = proc.lookupFunction<_FreeNative, _FreeDart>('free');
  _libcBound = true;
}

/// Allocates [count] bytes on the native heap. Free with [_nativeFree].
Pointer<T> _nativeAlloc<T extends NativeType>(int count) {
  _ensureLibc();
  final ptr = _cMalloc(count);
  if (ptr.address == 0) throw OutOfMemoryError();
  return ptr.cast<T>();
}

/// Frees a pointer previously returned by [_nativeAlloc].
void _nativeFree(Pointer p) {
  _ensureLibc();
  _cFree(p.cast<Uint8>());
}

/// Encodes [s] as a null-terminated UTF-8 C string on the native heap.
/// Caller must [_nativeFree] the result.
Pointer<Uint8> _toNativeUtf8(String s) {
  final encoded = utf8.encode(s); // List<int>, no null terminator
  final ptr = _nativeAlloc<Uint8>(encoded.length + 1);
  for (var i = 0; i < encoded.length; i++) {
    ptr[i] = encoded[i];
  }
  ptr[encoded.length] = 0; // null terminator
  return ptr;
}

// ═════════════════════════════════════════════════════════════════════════════
// Opaque pdfium handle types
// ═════════════════════════════════════════════════════════════════════════════

final class _FpdfDocumentOpaque extends Opaque {}

final class _FpdfPageOpaque extends Opaque {}

final class _FpdfBitmapOpaque extends Opaque {}

typedef _FpdfDocumentHandle = Pointer<_FpdfDocumentOpaque>;
typedef _FpdfPageHandle = Pointer<_FpdfPageOpaque>;
typedef _FpdfBitmapHandle = Pointer<_FpdfBitmapOpaque>;

// ═════════════════════════════════════════════════════════════════════════════
// Native function signatures
// ═════════════════════════════════════════════════════════════════════════════

typedef _FpdfInitLibraryNative = Void Function();
typedef _FpdfInitLibraryDart = void Function();

typedef _FpdfDestroyLibraryNative = Void Function();
typedef _FpdfDestroyLibraryDart = void Function();

// FPDF_LoadMemDocument(data_buf, size, password) → FPDF_DOCUMENT
// password is const char* — Pointer<Uint8> (null = no password)
typedef _FpdfLoadMemDocumentNative = _FpdfDocumentHandle Function(
  Pointer<Uint8> dataBuffer,
  Int32 size,
  Pointer<Uint8> password,
);
typedef _FpdfLoadMemDocumentDart = _FpdfDocumentHandle Function(
  Pointer<Uint8> dataBuffer,
  int size,
  Pointer<Uint8> password,
);

typedef _FpdfCloseDocumentNative = Void Function(_FpdfDocumentHandle doc);
typedef _FpdfCloseDocumentDart = void Function(_FpdfDocumentHandle doc);

typedef _FpdfGetPageCountNative = Int32 Function(_FpdfDocumentHandle doc);
typedef _FpdfGetPageCountDart = int Function(_FpdfDocumentHandle doc);

typedef _FpdfLoadPageNative = _FpdfPageHandle Function(
  _FpdfDocumentHandle doc,
  Int32 pageIndex,
);
typedef _FpdfLoadPageDart = _FpdfPageHandle Function(
  _FpdfDocumentHandle doc,
  int pageIndex,
);

typedef _FpdfClosePageNative = Void Function(_FpdfPageHandle page);
typedef _FpdfClosePageDart = void Function(_FpdfPageHandle page);

typedef _FpdfGetPageWidthNative = Double Function(_FpdfPageHandle page);
typedef _FpdfGetPageWidthDart = double Function(_FpdfPageHandle page);

typedef _FpdfGetPageHeightNative = Double Function(_FpdfPageHandle page);
typedef _FpdfGetPageHeightDart = double Function(_FpdfPageHandle page);

// FPDFBitmap_Create(width, height, alpha)
typedef _FpdfBitmapCreateNative = _FpdfBitmapHandle Function(
  Int32 width,
  Int32 height,
  Int32 alpha,
);
typedef _FpdfBitmapCreateDart = _FpdfBitmapHandle Function(
  int width,
  int height,
  int alpha,
);

// FPDFBitmap_FillRect(bitmap, left, top, width, height, color)
typedef _FpdfBitmapFillRectNative = Void Function(
  _FpdfBitmapHandle bitmap,
  Int32 left,
  Int32 top,
  Int32 width,
  Int32 height,
  Uint32 color,
);
typedef _FpdfBitmapFillRectDart = void Function(
  _FpdfBitmapHandle bitmap,
  int left,
  int top,
  int width,
  int height,
  int color,
);

// FPDF_RenderPageBitmap(bitmap, page, start_x, start_y, size_x, size_y, rotate, flags)
typedef _FpdfRenderPageBitmapNative = Void Function(
  _FpdfBitmapHandle bitmap,
  _FpdfPageHandle page,
  Int32 startX,
  Int32 startY,
  Int32 sizeX,
  Int32 sizeY,
  Int32 rotate,
  Int32 flags,
);
typedef _FpdfRenderPageBitmapDart = void Function(
  _FpdfBitmapHandle bitmap,
  _FpdfPageHandle page,
  int startX,
  int startY,
  int sizeX,
  int sizeY,
  int rotate,
  int flags,
);

// FPDFBitmap_GetBuffer(bitmap) → Pointer<Uint8>
typedef _FpdfBitmapGetBufferNative = Pointer<Uint8> Function(
  _FpdfBitmapHandle bitmap,
);
typedef _FpdfBitmapGetBufferDart = Pointer<Uint8> Function(
  _FpdfBitmapHandle bitmap,
);

// FPDFBitmap_GetStride(bitmap) → int
typedef _FpdfBitmapGetStrideNative = Int32 Function(_FpdfBitmapHandle bitmap);
typedef _FpdfBitmapGetStrideDart = int Function(_FpdfBitmapHandle bitmap);

typedef _FpdfBitmapDestroyNative = Void Function(_FpdfBitmapHandle bitmap);
typedef _FpdfBitmapDestroyDart = void Function(_FpdfBitmapHandle bitmap);

// ═════════════════════════════════════════════════════════════════════════════
// Module-level pdfium state
// ═════════════════════════════════════════════════════════════════════════════

DynamicLibrary? _pdfiumLib;

late final _FpdfInitLibraryDart _fpdfInitLibrary;
late final _FpdfDestroyLibraryDart _fpdfDestroyLibrary;
late final _FpdfLoadMemDocumentDart _fpdfLoadMemDocument;
late final _FpdfCloseDocumentDart _fpdfCloseDocument;
late final _FpdfGetPageCountDart _fpdfGetPageCount;
late final _FpdfLoadPageDart _fpdfLoadPage;
late final _FpdfClosePageDart _fpdfClosePage;
late final _FpdfGetPageWidthDart _fpdfGetPageWidth;
late final _FpdfGetPageHeightDart _fpdfGetPageHeight;
late final _FpdfBitmapCreateDart _fpdfBitmapCreate;
late final _FpdfBitmapFillRectDart _fpdfBitmapFillRect;
late final _FpdfRenderPageBitmapDart _fpdfRenderPageBitmap;
late final _FpdfBitmapGetBufferDart _fpdfBitmapGetBuffer;
late final _FpdfBitmapGetStrideDart _fpdfBitmapGetStride;
late final _FpdfBitmapDestroyDart _fpdfBitmapDestroy;

// ═════════════════════════════════════════════════════════════════════════════
// Platform interface stub — required by Flutter plugin registration
// ═════════════════════════════════════════════════════════════════════════════

/// Auto-registered via dartPluginClass in pubspec.yaml.
class PdfrxWebOSPlugin {
  static void registerWith() {
    // Pure FFI plugin — no platform-interface class to register.
    // Actual setup happens in initPdfrxWebos().
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Public init
// ═════════════════════════════════════════════════════════════════════════════

/// Loads the system PDFium library and initialises it.
///
/// Must be called once before any [PdfiumDocument] operations.
/// Throws [StateError] if no pdfium .so is found or loadable.
void initPdfrxWebos({
  void Function(String message)? logInfo,
  void Function(String message)? logError,
}) {
  if (_pdfiumLib != null) return; // already initialised

  logInfo?.call(
    'initPdfrxWebos: start'
    '  platform=${Platform.operatingSystem}'
    '  isAndroid=${Platform.isAndroid}',
  );

  const candidates = <String>[
    '/usr/lib/libpdfium.so.1',
    '/usr/lib/libpdfium.so.1.0.0',
    '/usr/lib/libpdfium.so',
  ];

  DynamicLibrary? lib;
  String? chosen;
  for (final path in candidates) {
    if (!File(path).existsSync()) {
      logInfo?.call('initPdfrxWebos: not found — $path');
      continue;
    }
    try {
      lib = DynamicLibrary.open(path);
      chosen = path;
      break;
    } catch (e) {
      logError?.call('initPdfrxWebos: open failed $path — $e');
    }
  }

  if (lib == null || chosen == null) {
    final msg =
        'pdfrx_webos: PDFium not found. Checked: ${candidates.join(', ')}';
    logError?.call(msg);
    throw StateError(msg);
  }

  _pdfiumLib = lib;

  _fpdfInitLibrary = lib
      .lookupFunction<_FpdfInitLibraryNative, _FpdfInitLibraryDart>(
        'FPDF_InitLibrary',
      );
  _fpdfDestroyLibrary = lib
      .lookupFunction<_FpdfDestroyLibraryNative, _FpdfDestroyLibraryDart>(
        'FPDF_DestroyLibrary',
      );
  _fpdfLoadMemDocument = lib
      .lookupFunction<_FpdfLoadMemDocumentNative, _FpdfLoadMemDocumentDart>(
        'FPDF_LoadMemDocument',
      );
  _fpdfCloseDocument = lib
      .lookupFunction<_FpdfCloseDocumentNative, _FpdfCloseDocumentDart>(
        'FPDF_CloseDocument',
      );
  _fpdfGetPageCount = lib
      .lookupFunction<_FpdfGetPageCountNative, _FpdfGetPageCountDart>(
        'FPDF_GetPageCount',
      );
  _fpdfLoadPage = lib.lookupFunction<_FpdfLoadPageNative, _FpdfLoadPageDart>(
    'FPDF_LoadPage',
  );
  _fpdfClosePage = lib.lookupFunction<_FpdfClosePageNative, _FpdfClosePageDart>(
    'FPDF_ClosePage',
  );
  _fpdfGetPageWidth = lib
      .lookupFunction<_FpdfGetPageWidthNative, _FpdfGetPageWidthDart>(
        'FPDF_GetPageWidth',
      );
  _fpdfGetPageHeight = lib
      .lookupFunction<_FpdfGetPageHeightNative, _FpdfGetPageHeightDart>(
        'FPDF_GetPageHeight',
      );
  _fpdfBitmapCreate = lib
      .lookupFunction<_FpdfBitmapCreateNative, _FpdfBitmapCreateDart>(
        'FPDFBitmap_Create',
      );
  _fpdfBitmapFillRect = lib
      .lookupFunction<_FpdfBitmapFillRectNative, _FpdfBitmapFillRectDart>(
        'FPDFBitmap_FillRect',
      );
  _fpdfRenderPageBitmap = lib
      .lookupFunction<_FpdfRenderPageBitmapNative, _FpdfRenderPageBitmapDart>(
        'FPDF_RenderPageBitmap',
      );
  _fpdfBitmapGetBuffer = lib
      .lookupFunction<_FpdfBitmapGetBufferNative, _FpdfBitmapGetBufferDart>(
        'FPDFBitmap_GetBuffer',
      );
  _fpdfBitmapGetStride = lib
      .lookupFunction<_FpdfBitmapGetStrideNative, _FpdfBitmapGetStrideDart>(
        'FPDFBitmap_GetStride',
      );
  _fpdfBitmapDestroy = lib
      .lookupFunction<_FpdfBitmapDestroyNative, _FpdfBitmapDestroyDart>(
        'FPDFBitmap_Destroy',
      );

  _fpdfInitLibrary();
  logInfo?.call('initPdfrxWebos: ready — $chosen');
}

// ═════════════════════════════════════════════════════════════════════════════
// PdfiumDocument
// ═════════════════════════════════════════════════════════════════════════════

/// A loaded PDF document. Call [close] when done.
class PdfiumDocument {
  PdfiumDocument._(this._doc, this._buf);

  final _FpdfDocumentHandle _doc;
  // Keep the native buffer alive for the document's lifetime.
  final Pointer<Uint8> _buf;
  bool _closed = false;

  /// Number of pages in the document.
  int get pageCount {
    _assertOpen();
    return _fpdfGetPageCount(_doc);
  }

  /// Opens a PDF from raw [bytes]. Optionally provide a [password].
  /// Throws [StateError] if pdfium was not initialised or the bytes are invalid.
  static PdfiumDocument load(Uint8List bytes, {String? password}) {
    if (_pdfiumLib == null) {
      throw StateError(
        'initPdfrxWebos() must be called before loading documents.',
      );
    }

    // Copy bytes onto the native heap — pdfium holds this pointer for the
    // lifetime of the document.
    final buf = _nativeAlloc<Uint8>(bytes.length);
    buf.asTypedList(bytes.length).setAll(0, bytes);

    // Password: null pointer means no password.
    Pointer<Uint8> pwd = Pointer<Uint8>.fromAddress(0);
    bool freePwd = false;
    if (password != null) {
      pwd = _toNativeUtf8(password);
      freePwd = true;
    }

    final doc = _fpdfLoadMemDocument(buf, bytes.length, pwd);

    if (freePwd) _nativeFree(pwd);

    if (doc.address == 0) {
      _nativeFree(buf);
      throw StateError(
        'FPDF_LoadMemDocument failed — invalid PDF or wrong password.',
      );
    }

    return PdfiumDocument._(doc, buf);
  }

  /// Opens the page at [pageIndex] (0-based). Caller must call [PdfiumPage.close].
  PdfiumPage openPage(int pageIndex) {
    _assertOpen();
    final page = _fpdfLoadPage(_doc, pageIndex);
    if (page.address == 0) {
      throw StateError('FPDF_LoadPage failed for page $pageIndex.');
    }
    return PdfiumPage._(page);
  }

  /// Releases the document and its native buffer.
  void close() {
    if (_closed) return;
    _fpdfCloseDocument(_doc);
    _nativeFree(_buf);
    _closed = true;
  }

  void _assertOpen() {
    if (_closed) throw StateError('PdfiumDocument has been closed.');
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// PdfiumPage
// ═════════════════════════════════════════════════════════════════════════════

/// A single page from a [PdfiumDocument]. Call [close] when done.
class PdfiumPage {
  PdfiumPage._(this._page);

  final _FpdfPageHandle _page;
  bool _closed = false;

  /// Page width in PDF points (1 pt = 1/72 inch).
  double get width {
    _assertOpen();
    return _fpdfGetPageWidth(_page);
  }

  /// Page height in PDF points.
  double get height {
    _assertOpen();
    return _fpdfGetPageHeight(_page);
  }

  /// Renders the page into a [dart:ui] [Image] at the given pixel dimensions.
  ///
  /// pdfium renders BGRA; this method converts to RGBA before returning.
  /// [rotate]: 0 = 0°, 1 = 90°, 2 = 180°, 3 = 270°.
  Future<ui.Image> render({
    required int width,
    required int height,
    int rotate = 0,
    int flags = 0,
  }) async {
    _assertOpen();

    // hasAlpha=1 → FPDFBitmap_BGRA format
    final bitmap = _fpdfBitmapCreate(width, height, 1);
    if (bitmap.address == 0) {
      throw StateError('FPDFBitmap_Create failed (${width}×$height).');
    }

    try {
      // White background: pdfium fill color is ARGB 0xFFFFFFFF
      _fpdfBitmapFillRect(bitmap, 0, 0, width, height, 0xFFFFFFFF);

      _fpdfRenderPageBitmap(bitmap, _page, 0, 0, width, height, rotate, flags);

      final stride = _fpdfBitmapGetStride(bitmap);
      final bufPtr = _fpdfBitmapGetBuffer(bitmap);

      // Convert BGRA → RGBA (dart:ui expects RGBA / rgba8888)
      final totalBytes = stride * height;
      final rgba = Uint8List(totalBytes);
      for (var i = 0; i < totalBytes; i += 4) {
        rgba[i + 0] = bufPtr[i + 2]; // R ← B
        rgba[i + 1] = bufPtr[i + 1]; // G
        rgba[i + 2] = bufPtr[i + 0]; // B ← R
        rgba[i + 3] = bufPtr[i + 3]; // A
      }

      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        rgba,
        width,
        height,
        ui.PixelFormat.rgba8888,
        completer.complete,
        rowBytes: stride,
      );
      return completer.future;
    } finally {
      _fpdfBitmapDestroy(bitmap);
    }
  }

  /// Releases the native page handle.
  void close() {
    if (_closed) return;
    _fpdfClosePage(_page);
    _closed = true;
  }

  void _assertOpen() {
    if (_closed) throw StateError('PdfiumPage has been closed.');
  }
}
