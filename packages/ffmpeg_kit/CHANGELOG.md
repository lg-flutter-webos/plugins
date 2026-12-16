## 1.0.0

* Initial release.
* `FFprobeKitWebos.getMediaInformation()` — inspect format, duration, bitrate, and per-stream codec info.
* `FFmpegKitWebos.getThumbnail()` — extract a raw RGB24 frame from a video at a given timestamp.
* `FFmpegKitWebos.extractAudio()` — stream-copy audio track to a new file.
* `FFmpegKitWebos.extractFrame()` — extract a single frame to a file.
* `FFmpegKitWebos.transcode()` — stream-copy all tracks to a new container.
* `FFmpegKitWebos.cancelSession()` — cancel an in-progress operation.
* `FFmpegKitWebos.onProgress` — stream of `FfmpegProgress` events (sessionId, packets).
* `FFmpegKitWebos.getFFmpegVersion()` — returns the FFmpeg version string from the system library.
* Uses system-resident FFmpeg libraries at `/usr/lib/` — no bundled libraries required.
* Links against stub `.so` files at build time to avoid NDK sysroot dependency.
