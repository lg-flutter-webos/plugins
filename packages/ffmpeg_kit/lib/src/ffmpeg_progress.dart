// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

/// Progress event fired during long-running transcode operations.
class FfmpegProgress {
  const FfmpegProgress({required this.sessionId, required this.packets});

  final int sessionId;
  final int packets;
}
