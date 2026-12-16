// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

/// Acceleration delegate used when creating an interpreter.
///
/// [Delegate.auto] tries NPU → GPU → XNNPACK → CPU and uses the first
/// available accelerator. The plugin never crashes if a delegate is missing —
/// it always falls back gracefully.
enum Delegate {
  /// Progressive fallback: NPU → GPU → XNNPACK → CPU.
  auto,

  /// webOS NPU delegate (libtflite-npu-delegate.so).
  /// Falls back to CPU if unavailable.
  npu,

  /// GPU delegate V2.
  /// Falls back to CPU if unavailable.
  gpu,

  /// XNNPACK delegate (compiled into libtensorflow-lite.so on most builds).
  /// Falls back to CPU if unavailable.
  xnnpack,

  /// CPU only — no delegate.
  cpu,
}
