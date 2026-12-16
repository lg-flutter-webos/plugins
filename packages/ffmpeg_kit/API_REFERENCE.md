# API Reference — ffmpeg_kit_webos

> **Note:** This is a standalone webOS plugin. It does not depend on an upstream `ffmpeg_kit` package.

## Features

- Media metadata inspection via FFprobe
- Thumbnail and frame extraction from video files
- Audio extraction to WAV
- Video transcoding
- Real-time progress events via `Stream`

## API Overview

### Classes

- **FFmpegKitWebos** — Main entry point for FFmpeg operations.
- **FFprobeKitWebos** — Entry point for media information queries.
- **FfmpegSession** — Result of an FFmpeg or FFprobe operation.
- **FfmpegProgress** — Progress event emitted during an operation.
- **MediaInformation** — Parsed media metadata from FFprobe.
- **StreamInformation** — Metadata for a single audio/video/subtitle stream.

---

## FFmpegKitWebos

```dart
class FFmpegKitWebos

static Stream<FfmpegProgress> get onProgress

static Future<String?> getFFmpegVersion()

static Future<FfmpegSession> getThumbnail({
  required String path,
  required String outputPath,
  int    width    = 320,
  int    height   = 180,
  double timeSecs = 0.0,
})

static Future<FfmpegSession> extractAudio({
  required String path,
  required String outputPath,
})

static Future<FfmpegSession> extractFrame({
  required String path,
  required String outputPath,
  double timeSecs = 0.0,
  int    width    = 320,
  int    height   = 180,
})

static Future<FfmpegSession> transcode({
  required String path,
  required String outputPath,
})

static Future<void> cancelSession(int sessionId)
```

---

## FFprobeKitWebos

```dart
class FFprobeKitWebos

static Future<FfmpegSession> getMediaInformation(String path)
```

---

## FfmpegSession

```dart
class FfmpegSession
  final bool              isSuccess
  final String?           error
  final int?              packets
  final MediaInformation? mediaInformation
  final List<dynamic>?    thumbnailBytes
  final int?              thumbnailWidth
  final int?              thumbnailHeight
```

---

## FfmpegProgress

```dart
class FfmpegProgress
  final int sessionId
  final int packets
```

---

## MediaInformation

```dart
class MediaInformation
  final String?             format
  final double?             duration
  final int?                bitRate
  final List<StreamInformation> streams
  final List<Chapter>       chapters
```

---

## StreamInformation

```dart
class StreamInformation
  final int     index
  final String? type       // 'video' | 'audio' | 'subtitle'
  final String? codec
  final int?    width
  final int?    height
  final int?    sampleRate
  final int?    channels
  final double? frameRate
  final int?    bitRate
```
