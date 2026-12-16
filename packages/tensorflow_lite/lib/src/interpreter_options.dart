// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'delegate.dart';

export 'delegate.dart';

/// Options passed when creating a [TFLiteWebosInterpreter].
///
/// Mirrors the API shape of `tflite_flutter`'s `InterpreterOptions`.
class TFLiteWebosInterpreterOptions {
  /// Acceleration delegate to use. Defaults to [Delegate.auto].
  Delegate delegate;

  /// Number of CPU threads. Pass -1 to let TFLite choose automatically.
  int numThreads;

  TFLiteWebosInterpreterOptions({
    this.delegate = Delegate.auto,
    this.numThreads = -1,
  });
}
