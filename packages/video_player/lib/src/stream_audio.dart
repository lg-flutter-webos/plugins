// Horizon patch (private fork of lg-flutter-webos/plugins), on top of LG's video_player_webos.
// Same licence as the package: see ../../LICENSE.

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show PlatformException;

/// One Luna call: returns the reply, or null if there was none.
typedef LunaCall = Future<Map<String, dynamic>?> Function(String uri, Map<String, dynamic> payload);

/// Per-stream audio mute for webOS, through the platform media server (umediaserver).
///
/// Why not NDL: the C media API this plugin links has no volume or mute call (the only audio-related
/// calls in `NDL_media.h` are track selection and a video-only `NDL_MediaMuteDisplay`). The media server
/// itself does: `luna://com.webos.media/setAudioMute {mediaId, isMuteOn}`, a public method an app may
/// call on its own pipeline. The native side reports the pipeline's `mediaId` in a `mediaId` event (on
/// every load, since a reload creates a new pipeline); this class applies the requested state to it.
///
/// What it is and is not:
/// * It mutes the stream's audio decoder output (per pipeline, nothing global). The decoder stays
///   allocated and keeps decoding: the audio track is NOT removed, so an OS indicator that keys off the
///   stream's codec (for example the Dolby Atmos badge) is not promised to disappear.
/// * Only the two states the platform can express are supported: 0.0 (muted) and 1.0 (audible).
///   Anything in between throws `unsupported` instead of pretending.
/// * Set the volume to 0 before `initialize()`: the state is remembered and applied as soon as the
///   pipeline id is known, which is before the first `play()`, so no audio is heard.
class StreamAudio {
  StreamAudio(this._call);

  static const String muteUri = 'luna://com.webos.media/setAudioMute';

  final LunaCall _call;
  final Map<int, String> _mediaIds = {};
  final Map<int, bool> _wantMuted = {};
  final Map<int, bool> _isMuted = {}; // what the pipeline has; a new pipeline starts audible

  /// Request [volume] (0.0 or 1.0) for player [textureId]. Applies at once if the pipeline id is known,
  /// otherwise as soon as [onMediaId] delivers it. Throws if the platform refuses.
  Future<void> setVolume(int textureId, double volume) async {
    if (volume.isNaN || volume < 0 || volume > 1) {
      throw PlatformException(code: 'invalid', message: 'volume must be within 0.0..1.0, got $volume');
    }
    if (volume > 0 && volume < 1) {
      throw PlatformException(
        code: 'unsupported',
        message: 'webOS can only mute (0.0) or play at full volume (1.0) per stream, not $volume',
      );
    }
    _wantMuted[textureId] = volume == 0;
    await _sync(textureId);
  }

  /// The native player reports its pipeline id (on every load). A fresh pipeline is audible, so a
  /// requested mute is re-applied here. A failure cannot be thrown into the event stream, so it is
  /// logged; the next [setVolume] retries because [_isMuted] was not updated.
  void onMediaId(int textureId, String mediaId) {
    if (_mediaIds[textureId] == mediaId) return;
    _mediaIds[textureId] = mediaId;
    _isMuted[textureId] = false;
    _sync(textureId).catchError((Object e) {
      debugPrint('video_player_webos($textureId): applying mute failed: $e');
    });
  }

  /// Drop all state for a disposed player.
  void forget(int textureId) {
    _mediaIds.remove(textureId);
    _wantMuted.remove(textureId);
    _isMuted.remove(textureId);
  }

  Future<void> _sync(int textureId) async {
    final mediaId = _mediaIds[textureId];
    if (mediaId == null) return; // applied when onMediaId arrives
    final want = _wantMuted[textureId] ?? false;
    if ((_isMuted[textureId] ?? false) == want) return;
    final reply = await _call(muteUri, {'mediaId': mediaId, 'isMuteOn': want});
    if (reply == null || reply['returnValue'] != true) {
      throw PlatformException(
        code: 'mute_failed',
        message: 'setAudioMute($want) was refused for $mediaId: ${reply?['errorText'] ?? 'no reply'}',
      );
    }
    // Ignore the result if the pipeline was replaced while the call was in flight.
    if (_mediaIds[textureId] == mediaId) _isMuted[textureId] = want;
  }
}
