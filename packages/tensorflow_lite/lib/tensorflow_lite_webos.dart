// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

/// TensorFlow Lite support for Flutter on webOS TV.
///
/// Uses the TFLite runtime already present on the device — no bundled
/// binaries, no external downloads, no Luna dependency.
///
/// Usage:
/// ```dart
/// import 'package:tensorflow_lite_webos/tensorflow_lite_webos.dart';
///
/// final interpreter = await TFLiteWebosInterpreter.fromAsset(
///   'assets/model.tflite',
///   options: TFLiteWebosInterpreterOptions(delegate: Delegate.auto),
/// );
///
/// final input  = Float32List.fromList([1.0, 2.0, 3.0]);
/// final output = Float32List(2);
/// await interpreter.run(input, output);
/// interpreter.close();
/// ```
library tensorflow_lite_webos;

export 'src/delegate.dart';
export 'src/tensor_type.dart';
export 'src/tensor.dart' show TFLiteWebosTensor, TFLiteWebosTensorInfo;
export 'src/interpreter_options.dart';
export 'src/interpreter.dart' show TFLiteWebosInterpreter;
