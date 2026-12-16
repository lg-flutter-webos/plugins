// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// ffmpeg_kit_webos public API barrel.
//
// Usage:
//   import 'package:ffmpeg_kit_webos/ffmpeg_kit_webos.dart';
//
//   final session = await FFprobeKitWebos.getMediaInformation('/path/to/file.mp4');
//   if (session.isSuccess) {
//     final info = session.mediaInformation!;
//     print(info.duration);
//   }

library ffmpeg_kit_webos;

export 'src/media_information.dart'
    show MediaInformation, StreamInformation, Chapter;
export 'src/ffmpeg_session.dart' show FfmpegSession, SessionState;
export 'src/ffmpeg_progress.dart' show FfmpegProgress;
export 'src/ffmpeg_kit_method_channel.dart'
    show FFmpegKitWebos, FFprobeKitWebos;

/// Dart plugin class registered by the Flutter webOS build system.
class FfmpegKitWebosPlugin {
  static void registerWith() {
    // Native C++ plugin handles all method/event channels.
    // No Dart-side initialisation required.
  }
}
