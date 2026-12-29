# video_player_webos

The WebOS implementation of [`video_player`](https://pub.dev/packages/video_player).

## Supported platforms

This plugin is supported on webOS 26 media or above.

## Usage

This package is not an _endorsed_ implementation of `video_player`.
Therefore, you have to include `video_player_webos` alongside `video_player`
as dependencies in your `pubspec.yaml` file.

**pubspec.yaml:**

```yaml
dependencies:
  video_player: ^2.9.0
  video_player_webos:
    git:
      url: https://github.com/lg-flutter-webos/plugins.git
      path: packages/video_player
      ref: main
```

**Import:**

```dart
import 'package:video_player/video_player.dart';
```

## Required configurations

Video playback uses a transparent Flutter surface so the platform video plane
can show through. Set `transparent: true` in your application's
`appinfo.json`:

```json
{
  "transparent": true
}
```

## Example

See the [example application](example/lib/main.dart) for a complete usage demonstration.

## API Reference

See the [API Reference](API_REFERENCE.md) for the list of supported APIs and webOS-specific behavior.

## Limitations

- Up to **5 video players** can run concurrently in a single application.
  When the limit is reached, the next `VideoPlayerController` creation
  automatically evicts the least-recently-created player; that player
  receives an `error` event with code `-1` ("num of pipelines") so the
  Dart side can detect the eviction.
- `VideoPlayerController.setVolume` supports only `0.0` (mute) and `1.0` (audible) in
  this fork; see "Muting (Horizon patch)" below. Any value in between throws `unsupported`.
- The `httpHeaders` option of `VideoPlayerController.network` is not
  supported.
- `VideoPlayerOptions.mixWithOthers` is not supported.

## Muting (Horizon patch)

This copy is the private Horizon fork of `lg-flutter-webos/plugins`. Upstream rejects every
`setVolume` call with `unsupported`. Here `setVolume(0.0)` mutes and `setVolume(1.0)` restores.

How it works, and why it is not NDL: the C media API this plugin links (`NDL_media.h`) has no
audio volume or mute call, and no load option removes the audio track (tested on the TV:
`audioActivate`, `audioDropEnable`, `pipelinePurpose`, `useSoftwareAudioDecoder` leave the audio
decoder allocated). The platform media server does have one:
`luna://com.webos.media/setAudioMute {mediaId, isMuteOn}`, a public method that an app may call on
its own pipeline. The native side reports the pipeline's `mediaId` in a `mediaId` event on every
(re)load (every NDL event carries it), and `lib/src/stream_audio.dart` applies the requested state.
Measured on an LG OLED C6 (webOS 26): `com.webos.service.avmutemanager/listMuteStatus` shows the
pipeline's `adec` entry flip `audioMuteStatus` false, true, false around mute and unmute, while the other
pipeline entries stay as they were.

What this does not do: the audio decoder stays allocated and keeps decoding, so the stream's audio
track is not removed. An OS indicator that keys off the stream's codec (the Dolby Atmos badge) is not
promised to disappear.

Usage: call `controller.setVolume(0.0)` before `initialize()`. The request is remembered and applied
as soon as the pipeline id is known, which is before the first `play()`, so nothing is heard. It is
re-applied automatically when the player reloads. Because `VideoPlayerController` otherwise sends
`1.0` right after initialization, an app that wants silence must set `0.0` first (it then sends `0.0`).

Tests: `flutter test` (pure Dart, the Luna call is injected).
