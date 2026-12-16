// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

import 'media_information.dart';

/// State of a running or completed session.
enum SessionState { created, running, completed, failed, cancelled }

// Safely extract a byte list from a MethodChannel result value.
// StandardMessageCodec encodes std::vector<uint8_t> as Uint8List on the
// Dart side. Uint8List implements List<int>, not List<dynamic>, so a direct
// `as List<dynamic>` cast throws TypeError. Convert via List<int> instead.
List<dynamic>? _toByteList(dynamic v) {
  if (v == null) return null;
  if (v is List<dynamic>) return v;
  if (v is List<int>) return v; // Uint8List / List<int> from codec
  if (v is List) return v.cast<dynamic>();
  return null;
}

/// Result of an FFmpeg/FFprobe operation.
class FfmpegSession {
  FfmpegSession._({
    required this.sessionId,
    required this.state,
    this.mediaInformation,
    this.outputPath,
    this.thumbnailBytes,
    this.thumbnailWidth,
    this.thumbnailHeight,
    this.packets,
    this.error,
    this.rawResult,
  });

  factory FfmpegSession.fromResult(Map<dynamic, dynamic> result) {
    final sid = result['sessionId'] as int? ?? 0;
    final errStr = result['error'] as String?;
    MediaInformation? info;
    // getMediaInformation result has stream/chapter/format keys at top level.
    if (result.containsKey('streams')) {
      info = MediaInformation(result);
    }
    return FfmpegSession._(
      sessionId: sid,
      state: errStr != null ? SessionState.failed : SessionState.completed,
      mediaInformation: info,
      outputPath: result['outputPath'] as String?,
      thumbnailBytes: _toByteList(result['bytes']),
      thumbnailWidth: result['width'] as int?,
      thumbnailHeight: result['height'] as int?,
      packets: result['packets'] as int?,
      error: errStr,
      rawResult: result,
    );
  }

  factory FfmpegSession.failed(String error) =>
      FfmpegSession._(sessionId: -1, state: SessionState.failed, error: error);

  final int sessionId;
  final SessionState state;
  final MediaInformation? mediaInformation;
  final String? outputPath;
  final List<dynamic>? thumbnailBytes;
  final int? thumbnailWidth;
  final int? thumbnailHeight;
  final int? packets;
  final String? error;
  final Map<dynamic, dynamic>? rawResult;

  bool get isSuccess => state == SessionState.completed;
  bool get isFailure => state == SessionState.failed;
}
