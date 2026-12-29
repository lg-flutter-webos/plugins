import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_webos/src/stream_audio.dart';

class _Luna {
  final List<Map<String, dynamic>> calls = [];
  Map<String, dynamic>? reply = {'returnValue': true};

  Future<Map<String, dynamic>?> call(String uri, Map<String, dynamic> payload) async {
    expect(uri, StreamAudio.muteUri);
    calls.add(payload);
    return reply;
  }
}

void main() {
  late _Luna luna;
  late StreamAudio audio;

  setUp(() {
    luna = _Luna();
    audio = StreamAudio(luna.call);
  });

  test('mute requested before the pipeline id is known is applied when the id arrives', () async {
    await audio.setVolume(1, 0.0);
    expect(luna.calls, isEmpty);
    audio.onMediaId(1, '_abc');
    await Future<void>.delayed(Duration.zero);
    expect(luna.calls, [
      {'mediaId': '_abc', 'isMuteOn': true},
    ]);
  });

  test('mute after the id is known is applied at once; repeating it does not call again', () async {
    audio.onMediaId(1, '_abc');
    await audio.setVolume(1, 0.0);
    await audio.setVolume(1, 0.0);
    expect(luna.calls, [
      {'mediaId': '_abc', 'isMuteOn': true},
    ]);
  });

  test('full volume on a pipeline that was never muted makes no call (it is already audible)', () async {
    audio.onMediaId(1, '_abc');
    await audio.setVolume(1, 1.0);
    expect(luna.calls, isEmpty);
  });

  test('unmute after mute calls the platform with isMuteOn false', () async {
    audio.onMediaId(1, '_abc');
    await audio.setVolume(1, 0.0);
    await audio.setVolume(1, 1.0);
    expect(luna.calls.last, {'mediaId': '_abc', 'isMuteOn': false});
  });

  test('a reload gives a new pipeline id and the mute is re-applied to it', () async {
    audio.onMediaId(1, '_one');
    await audio.setVolume(1, 0.0);
    audio.onMediaId(1, '_two');
    await Future<void>.delayed(Duration.zero);
    expect(luna.calls.map((c) => c['mediaId']), ['_one', '_two']);
    expect(luna.calls.last['isMuteOn'], isTrue);
  });

  test('the same id announced twice is not re-applied', () async {
    audio.onMediaId(1, '_one');
    await audio.setVolume(1, 0.0);
    audio.onMediaId(1, '_one');
    await Future<void>.delayed(Duration.zero);
    expect(luna.calls, hasLength(1));
  });

  test('players are independent', () async {
    audio.onMediaId(1, '_one');
    audio.onMediaId(2, '_two');
    await audio.setVolume(2, 0.0);
    expect(luna.calls, [
      {'mediaId': '_two', 'isMuteOn': true},
    ]);
  });

  test('a refused mute throws mute_failed and is retried by the next setVolume', () async {
    audio.onMediaId(1, '_abc');
    luna.reply = {'returnValue': false, 'errorText': 'nope'};
    await expectLater(
      audio.setVolume(1, 0.0),
      throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'mute_failed')),
    );
    luna.reply = {'returnValue': true};
    await audio.setVolume(1, 0.0);
    expect(luna.calls, hasLength(2));
  });

  test('no reply at all is an error, not success', () async {
    audio.onMediaId(1, '_abc');
    luna.reply = null;
    await expectLater(audio.setVolume(1, 0.0), throwsA(isA<PlatformException>()));
  });

  test('partial volume is unsupported and makes no call', () async {
    audio.onMediaId(1, '_abc');
    await expectLater(
      audio.setVolume(1, 0.5),
      throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'unsupported')),
    );
    expect(luna.calls, isEmpty);
  });

  test('out-of-range and NaN volumes are rejected', () async {
    for (final v in [-0.1, 1.1, double.nan]) {
      await expectLater(audio.setVolume(1, v), throwsA(isA<PlatformException>()));
    }
  });

  test('forget drops all state', () async {
    audio.onMediaId(1, '_abc');
    await audio.setVolume(1, 0.0);
    audio.forget(1);
    await audio.setVolume(1, 0.0); // pipeline id unknown again: nothing to call
    expect(luna.calls, hasLength(1));
  });
}
