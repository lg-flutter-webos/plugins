# API Reference — flutter_zxing_webos

## Features

- Barcode decoding from raw image bytes and image files
- Barcode encoding (generation) to luminance bitmap
- Multi-barcode detection in a single image
- Supports 13+ barcode formats including QR Code, EAN, Code 128, PDF417, Data Matrix

## API Overview

### Classes

- **ZxingWebOS** — Main singleton (`zxWebOS`) for all encode/decode operations.
- **EncodeParams** — Parameters for barcode encoding.
- **DecodeParams** — Parameters for barcode decoding.
- **Encode** — Result of a barcode encoding operation.
- **Code** — Result of a single barcode decode operation.

---

## ZxingWebOS (singleton: `zxWebOS`)

| Method | Return Type | Description |
|---|---|---|
| `version()` | `String` | ZXing-C++ library version string |
| `setLogEnabled(bool enabled)` | `void` | Enable/disable native ZXing debug logging |
| `barcodeFormatName(int format)` | `String` | Human-readable name for a barcode format |
| `encodeBarcode({required String contents, required EncodeParams params})` | `Encode` | Encode contents into a barcode bitmap |
| `readBarcode(Uint8List bytes, DecodeParams params)` | `Code` | Decode a single barcode from raw image bytes |
| `readBarcodes(Uint8List bytes, DecodeParams params)` | `Codes` | Decode multiple barcodes from raw image bytes |
| `startCameraProcessing()` | `Future<void>` | Not supported — throws `UnsupportedError` |
| `stopCameraProcessing()` | `void` | Not supported — throws `UnsupportedError` |

## EncodeParams

| Field | Type | Default | Description |
|---|---|---|---|
| `format` | `int` | — | Barcode format (e.g. `Format.qrCode`) |
| `width` | `int` | — | Output bitmap width in pixels |
| `height` | `int` | — | Output bitmap height in pixels |
| `margin` | `int` | `0` | Quiet zone margin in pixels |
| `eccLevel` | `EccLevel` | `EccLevel.medium` | Error correction level |

## DecodeParams

| Field | Type | Default | Description |
|---|---|---|---|
| `imageFormat` | `int` | `ImageFormat.lum` | Pixel format of input bytes |
| `format` | `int` | `Format.any` | Expected barcode format |
| `width` | `int` | — | Image width in pixels |
| `height` | `int` | — | Image height in pixels |
| `tryHarder` | `bool` | `false` | Enable exhaustive search |
| `tryRotate` | `bool` | `false` | Try rotated orientations |
| `tryInverted` | `bool` | `false` | Try inverted image |
| `maxNumberOfSymbols` | `int` | `1` | Max barcodes to find (for `readBarcodes`) |

## Encode

| Field | Type | Description |
|---|---|---|
| `isValid` | `bool` | `true` if encoding succeeded |
| `data` | `Uint8List?` | 1-byte-per-pixel luminance bitmap |
| `width` | `int?` | Bitmap width |
| `height` | `int?` | Bitmap height |
| `error` | `String?` | Error message on failure |

## Code

| Field | Type | Description |
|---|---|---|
| `isValid` | `bool` | `true` if a barcode was decoded |
| `text` | `String?` | Decoded text content |
| `format` | `int?` | Detected barcode format |
| `error` | `String?` | Error message on failure |
| `position` | `Position` | Barcode position in the image |
