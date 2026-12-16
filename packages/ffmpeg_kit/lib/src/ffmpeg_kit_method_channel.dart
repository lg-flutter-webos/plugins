// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter/services.dart';

import 'ffmpeg_progress.dart';
import 'ffmpeg_session.dart';

/// Concrete MethodChannel / EventChannel implementation for webOS.
class FfmpegKitMethodChannel {
  static const MethodChannel _method = MethodChannel('webos/ffmpeg_kit');
  static const EventChannel _event = EventChannel('webos/ffmpeg_kit/events');

  late final Stream<Map<dynamic, dynamic>> _events = _event
      .receiveBroadcastStream()
      .map((e) => Map<dynamic, dynamic>.from(e as Map));

  // ── Progress stream ────────────────────────────────────────────────────────
  Stream<FfmpegProgress> get onProgress => _events
      .where((e) => e['type'] == 'progress')
      .map(
        (e) => FfmpegProgress(
          sessionId: e['sessionId'] as int,
          packets: e['packets'] as int,
        ),
      );

  // ── Helper: invoke and coerce the codec result to Map<dynamic, dynamic> ───
  //
  // Flutter's StandardMethodCodec decodes EncodableMap as Map<Object?, Object?>
  // at runtime.  invokeMethod<Map<dynamic,dynamic>> silently returns null when
  // the runtime type doesn't match — so we use invokeMethod<dynamic> and cast
  // manually.
  Future<Map<dynamic, dynamic>?> _invokeMap(
    String method, [
    dynamic args,
  ]) async {
    final raw = await _method.invokeMethod<dynamic>(method, args);
    if (raw == null) return null;
    if (raw is Map) return Map<dynamic, dynamic>.from(raw);
    return null;
  }

  // ── Core operations ────────────────────────────────────────────────────────
  Future<FfmpegSession> getMediaInformation(String path) async {
    try {
      final result = await _invokeMap('getMediaInformation', {'path': path});
      if (result == null) return FfmpegSession.failed('null result');
      return FfmpegSession.fromResult(result);
    } on PlatformException catch (e) {
      return FfmpegSession.failed(e.message ?? e.code);
    }
  }

  Future<FfmpegSession> getThumbnail({
    required String path,
    required String outputPath,
    int width = 320,
    int height = 180,
    double timeSecs = 0.0,
  }) async {
    try {
      final result = await _invokeMap('getThumbnail', {
        'path': path,
        'outputPath': outputPath,
        'width': width,
        'height': height,
        'timeSecs': timeSecs,
      });
      if (result == null) return FfmpegSession.failed('null result');
      return FfmpegSession.fromResult(result);
    } on PlatformException catch (e) {
      return FfmpegSession.failed(e.message ?? e.code);
    }
  }

  Future<FfmpegSession> extractAudio({
    required String path,
    required String outputPath,
  }) async {
    try {
      final result = await _invokeMap('extractAudio', {
        'path': path,
        'outputPath': outputPath,
      });
      if (result == null) return FfmpegSession.failed('null result');
      return FfmpegSession.fromResult(result);
    } on PlatformException catch (e) {
      return FfmpegSession.failed(e.message ?? e.code);
    }
  }

  Future<FfmpegSession> extractFrame({
    required String path,
    required String outputPath,
    double timeSecs = 0.0,
    int width = 320,
    int height = 180,
  }) async {
    try {
      final result = await _invokeMap('extractFrame', {
        'path': path,
        'outputPath': outputPath,
        'timeSecs': timeSecs,
        'width': width,
        'height': height,
      });
      if (result == null) return FfmpegSession.failed('null result');
      return FfmpegSession.fromResult(result);
    } on PlatformException catch (e) {
      return FfmpegSession.failed(e.message ?? e.code);
    }
  }

  Future<FfmpegSession> transcode({
    required String path,
    required String outputPath,
  }) async {
    try {
      final result = await _invokeMap('transcode', {
        'path': path,
        'outputPath': outputPath,
      });
      if (result == null) return FfmpegSession.failed('null result');
      return FfmpegSession.fromResult(result);
    } on PlatformException catch (e) {
      return FfmpegSession.failed(e.message ?? e.code);
    }
  }

  Future<void> cancelSession(int sessionId) async {
    await _method.invokeMethod<void>('cancel', {'sessionId': sessionId});
  }

  Future<String?> getFFmpegVersion() =>
      _method.invokeMethod<String>('getFFmpegVersion');

  Future<String?> getPlatformVersion() =>
      _method.invokeMethod<String>('getPlatformVersion');
}

// Singleton instance used by public API classes.
final _channel = FfmpegKitMethodChannel();

/// FFprobe-style media information access.
class FFprobeKitWebos {
  FFprobeKitWebos._();

  static Future<FfmpegSession> getMediaInformation(String path) =>
      _channel.getMediaInformation(path);
}

/// FFmpeg execution and processing API.
class FFmpegKitWebos {
  FFmpegKitWebos._();

  static Stream<FfmpegProgress> get onProgress => _channel.onProgress;

  static Future<FfmpegSession> getThumbnail({
    required String path,
    required String outputPath,
    int width = 320,
    int height = 180,
    double timeSecs = 0.0,
  }) => _channel.getThumbnail(
    path: path,
    outputPath: outputPath,
    width: width,
    height: height,
    timeSecs: timeSecs,
  );

  static Future<FfmpegSession> extractAudio({
    required String path,
    required String outputPath,
  }) => _channel.extractAudio(path: path, outputPath: outputPath);

  static Future<FfmpegSession> extractFrame({
    required String path,
    required String outputPath,
    double timeSecs = 0.0,
    int width = 320,
    int height = 180,
  }) => _channel.extractFrame(
    path: path,
    outputPath: outputPath,
    timeSecs: timeSecs,
    width: width,
    height: height,
  );

  static Future<FfmpegSession> transcode({
    required String path,
    required String outputPath,
  }) => _channel.transcode(path: path, outputPath: outputPath);

  static Future<void> cancelSession(int sessionId) =>
      _channel.cancelSession(sessionId);

  static Future<String?> getFFmpegVersion() => _channel.getFFmpegVersion();
}
