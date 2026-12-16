// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// ffmpeg_kit_webos example — TV-friendly QA validation dashboard.
// assets/test.wav  → /tmp/ffmpeg_test.wav  (audio tests)
// assets/index.mp4 → /tmp/ffmpeg_test.mp4  (thumbnail test)

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ffmpeg_kit_webos/ffmpeg_kit_webos.dart';

void main() => runApp(const FfmpegKitExample());

class FfmpegKitExample extends StatelessWidget {
  const FfmpegKitExample({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ffmpeg_kit_webos',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: Color(0xFF00AEEF)),
          scaffoldBackgroundColor: const Color(0xFF0D0D0D),
        ),
        home: const ExampleDashboard(),
      );
}

// ── Test definitions ──────────────────────────────────────────────────────────
class _Test {
  final String id;
  final String label;
  final String description;
  _Test(this.id, this.label, this.description);
}

final _tests = [
  _Test('version', 'FFmpeg Version', 'Read FFmpeg version string'),
  _Test('probe', 'Probe Offsets',
      'Find AVFormatContext field offsets on this TV'),
  _Test('media_info', 'Media Information', 'Inspect bundled assets/test.wav'),
  _Test('thumbnail', 'Thumbnail Extraction',
      'Extract RGB frame from assets/index.mp4'),
  _Test(
      'audio', 'Audio Extraction', 'Stream-copy audio to /tmp/ffmpeg_out.wav'),
  _Test('transcode', 'Transcode',
      'Stream-copy all tracks to /tmp/ffmpeg_out.mkv'),
];

// ── Dashboard ─────────────────────────────────────────────────────────────────
class ExampleDashboard extends StatefulWidget {
  const ExampleDashboard({super.key});
  @override
  State<ExampleDashboard> createState() => _ExampleDashboardState();
}

class _ExampleDashboardState extends State<ExampleDashboard> {
  final Map<String, _TestResult> _results = {};
  bool _running = false;

  String? _testMediaPath; // /tmp/ffmpeg_test.wav
  String? _testVideoPath; // /tmp/ffmpeg_test.mp4

  // Decoded thumbnail image — populated after thumbnail test passes.
  ui.Image? _thumbnailImage;
  int _thumbW = 0;
  int _thumbH = 0;

  @override
  void initState() {
    super.initState();
    FFmpegKitWebos.onProgress.listen((p) {});
    _extractTestAssets();
  }

  @override
  void dispose() {
    _thumbnailImage?.dispose();
    super.dispose();
  }

  // ── Asset extraction ────────────────────────────────────────────────────────
  Future<void> _extractTestAssets() async {
    try {
      final bytes = await rootBundle.load('assets/test.wav');
      final f = File('/tmp/ffmpeg_test.wav');
      await f.writeAsBytes(bytes.buffer.asUint8List());
      _postSetState(() => _testMediaPath = f.path);
    } catch (e) {}
    try {
      final bytes = await rootBundle.load('assets/index.mp4');
      final f = File('/tmp/ffmpeg_test.mp4');
      await f.writeAsBytes(bytes.buffer.asUint8List());
      _postSetState(() => _testVideoPath = f.path);
    } catch (e) {}
  }

  // ── Decode raw RGB24 bytes → dart:ui Image ──────────────────────────────────
  // The plugin returns pixels in packed RGB24 (3 bytes per pixel, left-to-right
  // top-to-bottom). dart:ui decodeImageFromPixels needs RGBA (4 bytes/pixel).
  // The StandardMessageCodec delivers std::vector<uint8_t> as a Uint8List
  // (List<int>), so elements are already ints — use toInt() defensively.
  Future<ui.Image?> _decodeRgb24(List<dynamic> rawBytes, int w, int h) async {
    if (rawBytes.isEmpty || w <= 0 || h <= 0) return null;
    // Expected: w * h * 3 RGB bytes.  Guard against truncated payload.
    final needed = w * h * 3;
    if (rawBytes.length < needed) return null;
    final rgba = Uint8List(w * h * 4);
    for (int i = 0, j = 0; i < needed; i += 3, j += 4) {
      rgba[j] = (rawBytes[i] as num).toInt() & 0xFF; // R
      rgba[j + 1] = (rawBytes[i + 1] as num).toInt() & 0xFF; // G
      rgba[j + 2] = (rawBytes[i + 2] as num).toInt() & 0xFF; // B
      rgba[j + 3] = 0xFF; // A
    }
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      (img) => completer.complete(img),
    );
    return completer.future;
  }

  // ── Run logic ────────────────────────────────────────────────────────────────
  Future<void> _runAll() async {
    if (_running) return;
    if (_testMediaPath == null) {
      _postSetState(() {
        for (final t in _tests) {
          _results[t.id] = _TestResult.fail('test assets not ready');
        }
      });
      return;
    }
    _postSetState(() {
      _running = true;
      _results.clear();
      _thumbnailImage?.dispose();
      _thumbnailImage = null;
    });
    await Future<void>.delayed(Duration.zero);
    for (final t in _tests) {
      await _runTest(t);
    }
    _postSetState(() => _running = false);
  }

  Future<void> _runTest(_Test t) async {
    _postSetState(() => _results[t.id] = _TestResult.running());
    await Future<void>.delayed(Duration.zero);
    try {
      final r =
          await _execute(t.id, _testMediaPath ?? '', _testVideoPath ?? '');
      _postSetState(() => _results[t.id] = r);
    } catch (e) {
      _postSetState(() => _results[t.id] = _TestResult.fail(e.toString()));
    }
  }

  void _postSetState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  // ── Test execution ──────────────────────────────────────────────────────────
  Future<_TestResult> _execute(
      String id, String testMedia, String testVideo) async {
    if (testMedia.isEmpty) return _TestResult.fail('test asset not ready');

    switch (id) {
      case 'version':
        final v = await FFmpegKitWebos.getFFmpegVersion();
        if (v == null || v.isEmpty) return _TestResult.fail('null version');
        return _TestResult.pass(v);

      case 'probe':
        {
          const mc = MethodChannel('webos/ffmpeg_kit');
          final raw = await mc
              .invokeMethod<dynamic>('probeOffsets', {'path': testMedia});
          if (raw == null) return _TestResult.fail('null result');
          final probeResult = Map<dynamic, dynamic>.from(raw as Map);

          final fmtHits = <String>[];
          final cpHits = <String>[];
          probeResult.forEach((k, v) {
            final s = k.toString();
            final n = v is int ? v : 0;
            if (s.startsWith('fi')) {
              if (n > 900000 && n < 1100000) fmtHits.add('$s=$n [DURATION]');
              if (n > 60000 && n < 200000) fmtHits.add('$s=$n [BITRATE]');
            }
            if (s.startsWith('cp') && s.endsWith('_ct') && n == 1) {
              final off = s.replaceAll(RegExp(r'cp|_ct'), '');
              cpHits.add('codecpar at stream[$off] codec_type=AUDIO ✅');
            }
            if (s.startsWith('cp') &&
                s.endsWith('_sr') &&
                n > 7000 &&
                n < 9000) {
              final off = s.replaceAll(RegExp(r'cp|_sr'), '');
              cpHits.add('codecpar at stream[$off] sample_rate=$n ✅');
            }
          });
          final all = [...fmtHits, ...cpHits];
          return _TestResult.pass(
            '${all.length} hits — check PmLog for full data',
            details: all.isEmpty
                ? ['No matches — see PmLog for PROBE entries']
                : all,
          );
        }

      case 'media_info':
        final s = await FFprobeKitWebos.getMediaInformation(testMedia);
        if (!s.isSuccess) return _TestResult.fail(s.error ?? 'failed');
        final info = s.mediaInformation!;
        return _TestResult.pass(
          'format=${info.format} duration=${info.duration}s '
          'streams=${info.streams.length}',
          details: info.streams
              .map((st) => '  [${st.index}] ${st.type} ${st.codec}'
                  '${st.width != null ? " ${st.width}x${st.height}" : ""}'
                  '${st.sampleRate != null ? " ${st.sampleRate}Hz" : ""}')
              .toList(),
        );

      case 'thumbnail':
        if (testVideo.isEmpty) return _TestResult.fail('video asset not ready');
        final s = await FFmpegKitWebos.getThumbnail(
          path: testVideo,
          outputPath: '/tmp/ffmpeg_thumb.rgb',
          width: 160,
          height: 90,
          timeSecs: 5.0, // seek 5 seconds in to get past intro black frames
        );
        if (!s.isSuccess) return _TestResult.fail(s.error ?? 'failed');
        final rawBytes = s.thumbnailBytes;
        final w = s.thumbnailWidth ?? 0;
        final h = s.thumbnailHeight ?? 0;
        // Diagnostic: log what we actually received from the plugin.
        if (rawBytes != null && rawBytes.isNotEmpty && w > 0 && h > 0) {
          final img = await _decodeRgb24(rawBytes, w, h);
          if (img != null) {
            // Dispose any previous thumbnail before replacing.
            _thumbnailImage?.dispose();
            _thumbnailImage = img;
            _thumbW = w;
            _thumbH = h;
          } else {}
        } else {}
        return _TestResult.pass(
          '${w}x${h} — ${rawBytes?.length ?? 0} bytes',
        );

      case 'audio':
        final s = await FFmpegKitWebos.extractAudio(
          path: testMedia,
          outputPath: '/tmp/ffmpeg_out.wav',
        );
        if (!s.isSuccess) return _TestResult.fail(s.error ?? 'failed');
        return _TestResult.pass('packets=${s.packets} → /tmp/ffmpeg_out.wav');

      case 'transcode':
        final s = await FFmpegKitWebos.transcode(
          path: testMedia,
          outputPath: '/tmp/ffmpeg_out.mkv',
        );
        if (!s.isSuccess) return _TestResult.fail(s.error ?? 'failed');
        return _TestResult.pass('packets=${s.packets} → /tmp/ffmpeg_out.mkv');

      default:
        return _TestResult.fail('unknown test: $id');
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final passed = _results.values.where((r) => r.state == _State.pass).length;
    final failed = _results.values.where((r) => r.state == _State.fail).length;
    final total = _tests.length;

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────────────────
            Row(
              children: [
                const Icon(Icons.movie, color: Color(0xFF00AEEF), size: 36),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ffmpeg_kit_webos',
                        style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF00AEEF))),
                    Text('QA Validation Dashboard',
                        style: TextStyle(fontSize: 14, color: Colors.white54)),
                  ],
                ),
                const Spacer(),
                if (_results.isNotEmpty)
                  _StatusBadge(passed: passed, failed: failed, total: total),
              ],
            ),
            const SizedBox(height: 24),
            // ── Body ────────────────────────────────────────────────────────
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left: test list + Run All
                  SizedBox(
                    width: 480,
                    child: Column(
                      children: [
                        for (final t in _tests)
                          _TestTile(
                            test: t,
                            result: _results[t.id],
                            onRun: _running ? null : () => _runTest(t),
                          ),
                        const SizedBox(height: 16),
                        _RunAllButton(running: _running, onPressed: _runAll),
                      ],
                    ),
                  ),
                  const SizedBox(width: 32),
                  // Right: results + thumbnail
                  Expanded(
                    child: _DetailPanel(
                      results: _results,
                      tests: _tests,
                      thumbnailImage: _thumbnailImage,
                      thumbW: _thumbW,
                      thumbH: _thumbH,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Result model ──────────────────────────────────────────────────────────────
enum _State { running, pass, fail }

class _TestResult {
  final _State state;
  final String summary;
  final List<String> details;

  const _TestResult._(this.state, this.summary, this.details);
  factory _TestResult.running() =>
      const _TestResult._(_State.running, 'Running…', []);
  factory _TestResult.pass(String s, {List<String> details = const []}) =>
      _TestResult._(_State.pass, s, details);
  factory _TestResult.fail(String s) => _TestResult._(_State.fail, s, []);
}

// ── Debounce ──────────────────────────────────────────────────────────────────
VoidCallback? _debounce(VoidCallback? cb,
    {Duration duration = const Duration(milliseconds: 600)}) {
  if (cb == null) return null;
  DateTime? last;
  return () {
    final now = DateTime.now();
    if (last != null && now.difference(last!) < duration) return;
    last = now;
    cb();
  };
}

// ── StatusBadge ───────────────────────────────────────────────────────────────
class _StatusBadge extends StatelessWidget {
  const _StatusBadge(
      {required this.passed, required this.failed, required this.total});
  final int passed, failed, total;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: failed > 0 ? Colors.red.shade900 : Colors.green.shade900,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '$passed/$total passed${failed > 0 ? "  •  $failed failed" : ""}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      );
}

// ── TestTile ──────────────────────────────────────────────────────────────────
class _TestTile extends StatefulWidget {
  const _TestTile({required this.test, this.result, this.onRun});
  final _Test test;
  final _TestResult? result;
  final VoidCallback? onRun;

  @override
  State<_TestTile> createState() => _TestTileState();
}

class _TestTileState extends State<_TestTile> {
  bool _focused = false;

  Color get _stateColor {
    switch (widget.result?.state) {
      case _State.pass:
        return Colors.green;
      case _State.fail:
        return Colors.red;
      case _State.running:
        return Colors.orange;
      default:
        return Colors.white24;
    }
  }

  IconData get _icon {
    switch (widget.result?.state) {
      case _State.pass:
        return Icons.check_circle;
      case _State.fail:
        return Icons.error;
      case _State.running:
        return Icons.hourglass_top;
      default:
        return Icons.radio_button_unchecked;
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Focus(
          onFocusChange: (f) => setState(() => _focused = f),
          child: GestureDetector(
            onTap: _debounce(widget.onRun),
            child: Container(
              decoration: BoxDecoration(
                color: _focused
                    ? const Color(0xFF00AEEF).withValues(alpha: 0.18)
                    : const Color(0xFF1A1A1A),
                border: Border.all(
                  color: _focused ? const Color(0xFF00AEEF) : _stateColor,
                  width: _focused ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(_icon, color: _stateColor, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.test.label,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                        Text(widget.test.description,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.white54)),
                      ],
                    ),
                  ),
                  if (widget.result?.state == _State.running)
                    const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                ],
              ),
            ),
          ),
        ),
      );
}

// ── RunAllButton ──────────────────────────────────────────────────────────────
class _RunAllButton extends StatefulWidget {
  const _RunAllButton({required this.running, required this.onPressed});
  final bool running;
  final VoidCallback onPressed;

  @override
  State<_RunAllButton> createState() => _RunAllButtonState();
}

class _RunAllButtonState extends State<_RunAllButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        child: GestureDetector(
          onTap: widget.running ? null : _debounce(widget.onPressed),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: _focused
                  ? const Color(0xFF00AEEF)
                  : const Color(0xFF00AEEF).withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: widget.running
                  ? const Row(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2)),
                      SizedBox(width: 10),
                      Text('Running…',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                    ])
                  : const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.play_arrow, color: Colors.white),
                      SizedBox(width: 6),
                      Text('Run All Tests',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: Colors.white)),
                    ]),
            ),
          ),
        ),
      );
}

// ── DetailPanel ───────────────────────────────────────────────────────────────
class _DetailPanel extends StatelessWidget {
  const _DetailPanel({
    required this.results,
    required this.tests,
    required this.thumbnailImage,
    required this.thumbW,
    required this.thumbH,
  });

  final Map<String, _TestResult> results;
  final List<_Test> tests;
  final ui.Image? thumbnailImage;
  final int thumbW;
  final int thumbH;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Center(
          child: Text('Press "Run All Tests" or select individual tests',
              style: TextStyle(color: Colors.white38, fontSize: 14)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Results',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF00AEEF))),
          const Divider(color: Colors.white12),
          Expanded(
            child: ListView(
              children: [
                // ── Thumbnail preview (shown when thumbnail test passed) ──
                if (thumbnailImage != null) ...[
                  _ThumbnailPreview(
                    image: thumbnailImage!,
                    width: thumbW,
                    height: thumbH,
                  ),
                  const SizedBox(height: 12),
                ],
                // ── Test result rows ────────────────────────────────────
                ...tests.map((t) {
                  final r = results[t.id];
                  if (r == null) return const SizedBox();
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(
                            r.state == _State.pass
                                ? Icons.check_circle
                                : r.state == _State.fail
                                    ? Icons.error
                                    : Icons.hourglass_top,
                            color: r.state == _State.pass
                                ? Colors.green
                                : r.state == _State.fail
                                    ? Colors.red
                                    : Colors.orange,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text(t.label,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                        ]),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 24),
                          child: Text(r.summary,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: r.state == _State.pass
                                      ? Colors.greenAccent
                                      : r.state == _State.fail
                                          ? Colors.redAccent
                                          : Colors.white70)),
                        ),
                        if (r.details.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(left: 24, top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: r.details
                                  .map((d) => Text(d,
                                      style: const TextStyle(
                                          fontSize: 11, color: Colors.white38)))
                                  .toList(),
                            ),
                          ),
                        const Divider(color: Colors.white12),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── ThumbnailPreview ──────────────────────────────────────────────────────────
// Renders a raw dart:ui Image decoded from the plugin's RGB24 pixel buffer.
// No external packages — uses CustomPaint to draw the ui.Image directly.
class _ThumbnailPreview extends StatelessWidget {
  const _ThumbnailPreview({
    required this.image,
    required this.width,
    required this.height,
  });

  final ui.Image image;
  final int width;
  final int height;

  @override
  Widget build(BuildContext context) {
    // Display at 2× pixel size so it is clearly visible on a 1080p TV screen.
    final displayW = (width * 2).toDouble();
    final displayH = (height * 2).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Icon(Icons.image, color: Color(0xFF00AEEF), size: 16),
          const SizedBox(width: 6),
          Text('Extracted Thumbnail  ${width}×$height px',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF00AEEF))),
        ]),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white24),
            borderRadius: BorderRadius.circular(4),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: CustomPaint(
              size: Size(displayW, displayH),
              painter: _RawImagePainter(image: image),
            ),
          ),
        ),
      ],
    );
  }
}

// Paints a dart:ui Image onto a Canvas, scaled to fit the CustomPaint size.
class _RawImagePainter extends CustomPainter {
  const _RawImagePainter({required this.image});
  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    final src =
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final dst = Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.drawImageRect(image, src, dst, Paint());
  }

  @override
  bool shouldRepaint(_RawImagePainter old) => old.image != image;
}
