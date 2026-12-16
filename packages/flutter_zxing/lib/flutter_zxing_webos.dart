// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// flutter_zxing_webos — ZXing barcode library for webOS.
// API mirrors upstream flutter_zxing; no camera support (no hardware).
//
// Supported: version, setLogEnabled, barcodeFormatName,
//            encodeBarcode, readBarcode, readBarcodes,
//            readBarcodeImagePathString, readBarcodesImagePathString,
//            readBarcodeImageFile, readBarcodesImageFile.
// Not supported: startCameraProcessing, stopCameraProcessing,
//               ReaderWidget, WriterWidget, processCameraImage.

library flutter_zxing_webos;

export 'src/zxing_models.dart';
export 'src/zxing_api.dart' show ZxingWebOS, zxWebOS;
