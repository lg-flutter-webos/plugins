// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// zstd_dart_webos example — 1920×1080 validation UI.
// 13 tests cover the full public API: ZstdVersion, ZstdCodec, ZstdStreamEncoder,
// ZstdStreamDecoder, ZstdException, ZstdStreamException.
//
// Monitor: tail -F /var/log/messages | grep -E 'ZSTD_TEST|ZSTD_ENV|ZSTD_FFI|ZSTD_API'

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:zstd_dart_webos/zstd_dart_webos.dart';

void main() => runApp(const ZstdWebosApp());

// ── Colour palette ─────────────────────────────────────────────────────────────
const _kBg = Color(0xFF0D0D1A);
const _kSurface = Color(0xFF1A1A2E);
const _kCard = Color(0xFF16213E);
const _kAccent = Color(0xFF0F3460);
const _kTeal = Color(0xFF00BCD4);
const _kGreen = Color(0xFF4CAF50);
const _kRed = Color(0xFFE53935);
const _kAmber = Color(0xFFFFC107);
const _kTextPrim = Color(0xFFE8EAF6);
const _kTextSub = Color(0xFF9FA8DA);
const _kDivider = Color(0xFF283593);

const String _kBuildStamp = 'v1.0.0';

// ── Feature definitions ────────────────────────────────────────────────────────
class _Feature {
  const _Feature(this.name, this.icon, this.subtitle);
  final String name;
  final IconData icon;
  final String subtitle;
}

const List<_Feature> _kFeatures = [
  _Feature('ZstdVersion', Icons.info_outline, 'Library version query'),
  _Feature('ZstdCodec.compress', Icons.compress, 'One-shot compression'),
  _Feature('ZstdCodec.decompress', Icons.expand, 'One-shot decompression'),
  _Feature('Multi-level compression', Icons.tune, 'Levels 1 / 3 / 9 / 19'),
  _Feature(
      'Empty data round-trip', Icons.data_array, 'Compress/decompress empty'),
  _Feature('ZstdStreamEncoder', Icons.stream, 'compress() + end()'),
  _Feature('ZstdStreamDecoder', Icons.play_for_work, 'feed() + finish()'),
  _Feature('Multi-chunk streaming', Icons.segment, '3 flushed chunks + end'),
  _Feature('Stream reset', Icons.replay, 'reset() encoder + decoder'),
  _Feature('isFrameComplete', Icons.done_all, 'Frame boundary detection'),
  _Feature('ZstdException', Icons.warning_amber, 'Corrupt data error'),
  _Feature(
      'ArgumentError (bad level)', Icons.error_outline, 'Level out of range'),
  _Feature(
      'ZstdStreamException (disposed)', Icons.block, 'Use after dispose()'),
];

// ── App ────────────────────────────────────────────────────────────────────────
class ZstdWebosApp extends StatelessWidget {
  const ZstdWebosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'zstd_dart webOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: _kBg,
        colorScheme: const ColorScheme.dark(
          primary: _kTeal,
          surface: _kSurface,
        ),
      ),
      home: const _ZstdPage(),
    );
  }
}

// ── Page ───────────────────────────────────────────────────────────────────────
class _ZstdPage extends StatefulWidget {
  const _ZstdPage();
  @override
  State<_ZstdPage> createState() => _ZstdPageState();
}

class _ZstdPageState extends State<_ZstdPage>
    with SingleTickerProviderStateMixin {
  final List<_TestResult> _results = [];
  bool _running = false;
  int _passCount = 0;
  int _failCount = 0;
  String _statusMsg = 'Ready';
  String _versionStr = '';
  int _compressionLevel = 3;

  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.4, end: 1.0)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  // ── helpers ─────────────────────────────────────────────────────────────────
  void _add(_TestResult r) => setState(() {
        _results.add(r);
        _passCount = _results.where((x) => x.passed).length;
        _failCount = _results.where((x) => !x.passed).length;
      });

  void _setStatus(String s) => setState(() => _statusMsg = s);

  bool _bytesEqual(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ── run all ──────────────────────────────────────────────────────────────────
  Future<void> _runAll() async {
    setState(() {
      _results.clear();
      _passCount = 0;
      _failCount = 0;
      _versionStr = '';
      _running = true;
      _statusMsg = 'Running…';
    });

    await _testVersion();
    await _testOneShotCompress();
    await _testOneShotDecompress();
    await _testMultiLevel();
    await _testEmptyRoundTrip();
    await _testStreamingRoundTrip();
    await _testStreamDecoder();
    await _testMultiChunk();
    await _testStreamReset();
    await _testIsFrameComplete();
    await _testZstdException();
    await _testArgumentError();
    await _testStreamExceptionDisposed();

    final summary = _failCount == 0
        ? 'All $_passCount tests PASSED'
        : '$_failCount FAILED, $_passCount passed';

    setState(() {
      _running = false;
      _statusMsg = _failCount == 0
          ? 'All $_passCount tests passed ✓'
          : '$_failCount failed, $_passCount passed';
    });
  }

  // ── tests ────────────────────────────────────────────────────────────────────

  Future<void> _testVersion() async {
    _setStatus('[1/13] Querying ZstdVersion…');
    try {
      final num = ZstdVersion.number;
      final str = ZstdVersion.string;
      setState(() => _versionStr = str);
      _add(_TestResult.pass('ZstdVersion', 'number=$num  string="$str"'));
    } catch (e, st) {
      _add(_TestResult.fail('ZstdVersion', '${e.runtimeType}: $e'));
    }
  }

  Future<void> _testOneShotCompress() async {
    _setStatus('[2/13] ZstdCodec.compress…');
    try {
      final original = Uint8List.fromList(
          utf8.encode('Hello webOS! Zstandard one-shot compression test. '
                  'The quick brown fox jumps over the lazy dog. ' *
              5));
      final compressed = ZstdCodec.compress(original, level: _compressionLevel);
      if (compressed.isEmpty) throw Exception('Compressed output is empty');
      final ratio =
          (compressed.length / original.length * 100).toStringAsFixed(1);
      final detail =
          '${original.length} B → ${compressed.length} B ($ratio%)  level=$_compressionLevel';
      _add(_TestResult.pass('ZstdCodec.compress', detail));
    } catch (e, st) {
      _add(_TestResult.fail('ZstdCodec.compress', '${e.runtimeType}: $e'));
    }
  }

  Future<void> _testOneShotDecompress() async {
    _setStatus('[3/13] ZstdCodec.decompress…');
    try {
      final original = Uint8List.fromList(
          utf8.encode('Round-trip test: compress then decompress. ' * 8));
      final compressed = ZstdCodec.compress(original, level: _compressionLevel);
      final restored = ZstdCodec.decompress(compressed);
      if (!_bytesEqual(original, restored)) {
        throw Exception('Decompressed data does not match original');
      }
      final detail = '${compressed.length} B → ${restored.length} B  ✓ match';
      _add(_TestResult.pass('ZstdCodec.decompress', detail));
    } catch (e, st) {
      _add(_TestResult.fail('ZstdCodec.decompress', '${e.runtimeType}: $e'));
    }
  }

  Future<void> _testMultiLevel() async {
    _setStatus('[4/13] Multi-level compression…');
    try {
      final original =
          Uint8List.fromList(utf8.encode('Multi-level test data. ' * 20));
      final levels = [1, 3, 9, 19];
      final buf = StringBuffer();
      for (final lvl in levels) {
        final c = ZstdCodec.compress(original, level: lvl);
        final r = ZstdCodec.decompress(c);
        if (!_bytesEqual(original, r)) {
          throw Exception('Round-trip mismatch at level $lvl'
              '  originalLen=${original.length}  restoredLen=${r.length}');
        }
        buf.write('L$lvl:${c.length}B  ');
      }
      final detail = buf.toString().trim();
      _add(_TestResult.pass('Multi-level compression', detail));
    } catch (e, st) {
      _add(_TestResult.fail('Multi-level compression', '${e.runtimeType}: $e'));
    }
  }

  Future<void> _testEmptyRoundTrip() async {
    _setStatus('[5/13] Empty data round-trip…');
    try {
      final compressed = ZstdCodec.compress(Uint8List(0));
      final restored = ZstdCodec.decompress(compressed);
      if (restored.isNotEmpty) {
        throw Exception('Decompressed empty data is not empty');
      }
      final detail = 'compress(empty)→${compressed.length}B  decompress→0B  ✓';
      _add(_TestResult.pass('Empty data round-trip', detail));
    } catch (e, st) {
      _add(_TestResult.fail('Empty data round-trip', '${e.runtimeType}: $e'));
    }
  }

  Future<void> _testStreamingRoundTrip() async {
    _setStatus('[6/13] ZstdStreamEncoder…');
    final encoder = ZstdStreamEncoder(level: _compressionLevel);
    try {
      final original =
          Uint8List.fromList(utf8.encode('Streaming encoder test. ' * 10));
      final part1 = encoder.compress(original);
      final part2 = encoder.end();
      final compressed = Uint8List(part1.length + part2.length)
        ..setAll(0, part1)
        ..setAll(part1.length, part2);
      final detail = '${original.length}B → ${compressed.length}B'
          '  (flush=${part1.length}B  end=${part2.length}B)';
      _add(_TestResult.pass('ZstdStreamEncoder', detail));
    } catch (e, st) {
      _add(_TestResult.fail('ZstdStreamEncoder', '${e.runtimeType}: $e'));
    } finally {
      encoder.dispose();
    }
  }

  Future<void> _testStreamDecoder() async {
    _setStatus('[7/13] ZstdStreamDecoder…');
    final encoder = ZstdStreamEncoder(level: _compressionLevel);
    final decoder = ZstdStreamDecoder();
    try {
      final original =
          Uint8List.fromList(utf8.encode('Streaming decoder test. ' * 10));
      final compressed =
          Uint8List.fromList([...encoder.compress(original), ...encoder.end()]);
      final decoded = decoder.feed(compressed);
      decoder.finish();
      if (!_bytesEqual(original, decoded)) {
        throw Exception('Decoded stream data does not match original');
      }
      final detail =
          '${compressed.length}B → decoded ${decoded.length}B  ✓ match';
      _add(_TestResult.pass('ZstdStreamDecoder', detail));
    } catch (e, st) {
      _add(_TestResult.fail('ZstdStreamDecoder', '${e.runtimeType}: $e'));
    } finally {
      encoder.dispose();
      decoder.dispose();
    }
  }

  Future<void> _testMultiChunk() async {
    _setStatus('[8/13] Multi-chunk streaming…');
    final encoder = ZstdStreamEncoder(level: 3);
    final decoder = ZstdStreamDecoder();
    try {
      final chunks = [
        'First chunk of the continuous stream.',
        'Second chunk — same encoder context.',
        'Third and final chunk before end().',
      ];
      final compressedChunks = <Uint8List>[];
      for (var i = 0; i < chunks.length; i++) {
        final raw = Uint8List.fromList(utf8.encode(chunks[i]));
        final cc = encoder.compress(raw);
        compressedChunks.add(cc);
      }
      final tail = encoder.end();
      compressedChunks.add(tail);

      final decoded = <int>[];
      for (var i = 0; i < compressedChunks.length; i++) {
        final out = decoder.feed(compressedChunks[i]);
        decoded.addAll(out);
      }
      decoder.finish();
      final text = utf8.decode(decoded);
      if (text != chunks.join()) {
        throw Exception('Multi-chunk decoded text does not match original');
      }
      final detail = '${chunks.length} chunks + end()  '
          '→ decoded "${text.substring(0, 20)}…"  ✓';
      _add(_TestResult.pass('Multi-chunk streaming', detail));
    } catch (e, st) {
      _add(_TestResult.fail('Multi-chunk streaming', '${e.runtimeType}: $e'));
    } finally {
      encoder.dispose();
      decoder.dispose();
    }
  }

  Future<void> _testStreamReset() async {
    _setStatus('[9/13] Stream reset…');
    final encoder = ZstdStreamEncoder(level: 3);
    final decoder = ZstdStreamDecoder();
    try {
      // ── stream 1 ─────────────────────────────────────────────────────────
      final msg1 = Uint8List.fromList(utf8.encode('Stream 1 before reset'));
      final c1 =
          Uint8List.fromList([...encoder.compress(msg1), ...encoder.end()]);
      decoder.feed(c1);
      decoder.finish();
      encoder.reset();
      decoder.reset();

      // ── stream 2 ─────────────────────────────────────────────────────────
      const text2 = 'Stream 2 after reset — fresh context';
      final msg2 = Uint8List.fromList(utf8.encode(text2));
      final c2 =
          Uint8List.fromList([...encoder.compress(msg2), ...encoder.end()]);
      final d2 = decoder.feed(c2);
      decoder.finish();
      if (utf8.decode(d2) != text2) {
        throw Exception('Stream reset: decoded text does not match original');
      }
      _add(_TestResult.pass('Stream reset',
          'reset() on encoder+decoder  → new stream decoded correctly  ✓'));
    } catch (e, st) {
      _add(_TestResult.fail('Stream reset', '${e.runtimeType}: $e'));
    } finally {
      encoder.dispose();
      decoder.dispose();
    }
  }

  Future<void> _testIsFrameComplete() async {
    _setStatus('[10/13] isFrameComplete…');
    final encoder = ZstdStreamEncoder(level: 3);
    final decoder = ZstdStreamDecoder();
    try {
      final msg = Uint8List.fromList(utf8.encode('Frame boundary test'));
      final flushed = encoder.compress(msg);
      decoder.feed(flushed);
      final midStream = decoder.isFrameComplete;

      final tail = encoder.end();
      decoder.feed(tail);
      decoder.finish();
      final atBoundary = decoder.isFrameComplete;
      if (atBoundary != true) {
        throw Exception('isFrameComplete should be true after finish()');
      }
      final detail = 'mid-stream=$midStream  after finish()=$atBoundary  ✓';
      _add(_TestResult.pass('isFrameComplete', detail));
    } catch (e, st) {
      _add(_TestResult.fail('isFrameComplete', '${e.runtimeType}: $e'));
    } finally {
      encoder.dispose();
      decoder.dispose();
    }
  }

  Future<void> _testZstdException() async {
    _setStatus('[11/13] ZstdException on corrupt data…');
    final corrupt = Uint8List.fromList([0x00, 0x01, 0x02, 0x03, 0x04]);
    try {
      ZstdCodec.decompress(corrupt);
      _add(_TestResult.fail(
          'ZstdException', 'Expected ZstdException was not thrown'));
    } on ZstdException catch (e) {
      _add(_TestResult.pass(
          'ZstdException', 'Thrown correctly: "${e.message}"'));
    } catch (e, st) {
      _add(_TestResult.fail(
          'ZstdException', 'Wrong exception type: ${e.runtimeType}'));
    }
  }

  Future<void> _testArgumentError() async {
    _setStatus('[12/13] ArgumentError on invalid level…');
    try {
      ZstdCodec.compress(Uint8List(4), level: 100);
      _add(_TestResult.fail('ArgumentError (bad level)',
          'Expected ArgumentError was not thrown'));
    } on ArgumentError catch (e) {
      _add(_TestResult.pass('ArgumentError (bad level)',
          'ArgumentError thrown correctly for level=100  ✓'));
    } catch (e, st) {
      _add(_TestResult.fail('ArgumentError (bad level)',
          'Wrong exception type: ${e.runtimeType}'));
    }
  }

  Future<void> _testStreamExceptionDisposed() async {
    _setStatus('[13/13] ZstdStreamException after dispose…');
    final encoder = ZstdStreamEncoder();
    encoder.dispose();
    try {
      encoder.compress(Uint8List(4));
      _add(_TestResult.fail('ZstdStreamException (disposed)',
          'Expected ZstdStreamException was not thrown'));
    } on ZstdStreamException catch (e) {
      _add(_TestResult.pass('ZstdStreamException (disposed)',
          'ZstdStreamException thrown correctly after dispose()  ✓'));
    } catch (e, st) {
      _add(_TestResult.fail('ZstdStreamException (disposed)',
          'Wrong exception type: ${e.runtimeType}'));
    }
  }

  // ── build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          CustomPaint(
            size: MediaQuery.of(context).size,
            painter: _GridPainter(),
          ),
          Padding(
            padding: const EdgeInsets.all(32),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── LEFT PANEL ──────────────────────────────────────────────
                SizedBox(
                  width: 420,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _InfoCard(
                        versionStr: _versionStr,
                        statusMsg: _statusMsg,
                        running: _running,
                        pulseAnim: _pulseAnim,
                        passCount: _passCount,
                        failCount: _failCount,
                        total: _kFeatures.length,
                        level: _compressionLevel,
                        onLevelChanged: (v) =>
                            setState(() => _compressionLevel = v),
                      ),
                      const SizedBox(height: 20),
                      Expanded(
                        child: _FeatureList(
                          features: _kFeatures,
                          results: _results,
                        ),
                      ),
                      const SizedBox(height: 20),
                      _RunButton(
                        running: _running,
                        onTap: _running ? null : _runAll,
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 28),

                // ── RIGHT PANEL ─────────────────────────────────────────────
                Expanded(
                  child: _ResultsPanel(
                    results: _results,
                    running: _running,
                    features: _kFeatures,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Info card (left panel top) ─────────────────────────────────────────────────
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.versionStr,
    required this.statusMsg,
    required this.running,
    required this.pulseAnim,
    required this.passCount,
    required this.failCount,
    required this.total,
    required this.level,
    required this.onLevelChanged,
  });

  final String versionStr;
  final String statusMsg;
  final bool running;
  final Animation<double> pulseAnim;
  final int passCount, failCount, total, level;
  final ValueChanged<int> onLevelChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kDivider),
        boxShadow: [
          BoxShadow(
            color: _kTeal.withAlpha(40),
            blurRadius: 24,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _kTeal.withAlpha(30),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.compress, color: _kTeal, size: 28),
              ),
              const SizedBox(width: 14),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('zstd_dart',
                      style: TextStyle(
                          color: _kTextPrim,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5)),
                  Text('webOS Validation Suite',
                      style: TextStyle(color: _kTextSub, fontSize: 13)),
                ],
              ),
            ],
          ),

          const SizedBox(height: 20),
          const _HDivider(),

          // Plugin info
          const SizedBox(height: 16),
          _InfoRow(
              Icons.info_outline, 'Plugin', 'zstd_dart_webos $_kBuildStamp'),
          const SizedBox(height: 8),
          _InfoRow(
              Icons.library_books,
              'Library',
              versionStr.isNotEmpty
                  ? 'libzstd  $versionStr'
                  : 'libzstd  (pending)'),
          const SizedBox(height: 8),
          _InfoRow(Icons.science, 'Backend', 'FFI → libzstd.so (CMake)'),
          const SizedBox(height: 8),
          _InfoRow(Icons.devices_other, 'Platform', 'webOS Linux'),

          const SizedBox(height: 16),
          const _HDivider(),
          const SizedBox(height: 14),

          // Compression level slider
          Row(
            children: [
              const Icon(Icons.tune, color: _kTextSub, size: 16),
              const SizedBox(width: 8),
              const Text('Level',
                  style: TextStyle(color: _kTextSub, fontSize: 13)),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: _kTeal,
                    inactiveTrackColor: _kDivider,
                    thumbColor: _kTeal,
                    overlayColor: _kTeal.withAlpha(30),
                    trackHeight: 2,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 8),
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 16),
                  ),
                  child: Slider(
                    value: level.toDouble(),
                    min: 1,
                    max: 19,
                    divisions: 18,
                    onChanged: (v) => onLevelChanged(v.round()),
                  ),
                ),
              ),
              Container(
                width: 36,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kTeal.withAlpha(30),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('$level',
                    style: const TextStyle(
                        color: _kTeal,
                        fontSize: 13,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),

          const SizedBox(height: 14),
          const _HDivider(),
          const SizedBox(height: 16),

          // Status + progress
          Row(
            children: [
              AnimatedBuilder(
                animation: pulseAnim,
                builder: (_, __) => Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: running
                        ? _kTeal.withAlpha((pulseAnim.value * 255).round())
                        : (failCount == 0 && passCount > 0
                            ? _kGreen
                            : _kTextSub),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(statusMsg,
                    style: const TextStyle(color: _kTextPrim, fontSize: 13),
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),

          if (passCount + failCount > 0) ...[
            const SizedBox(height: 12),
            _ProgressBar(passed: passCount, failed: failCount, total: total),
            const SizedBox(height: 8),
            Row(
              children: [
                _Badge(passCount.toString(), _kGreen, Icons.check),
                const SizedBox(width: 8),
                _Badge(failCount.toString(), _kRed, Icons.close),
                const Spacer(),
                Text('${passCount + failCount}/$total',
                    style: const TextStyle(color: _kTextSub, fontSize: 13)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ── Feature list (left panel middle) ──────────────────────────────────────────
class _FeatureList extends StatelessWidget {
  const _FeatureList({required this.features, required this.results});
  final List<_Feature> features;
  final List<_TestResult> results;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kDivider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('TEST COVERAGE',
              style: TextStyle(
                  color: _kTextSub,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2)),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.builder(
              itemCount: features.length,
              itemBuilder: (_, i) {
                final r = i < results.length ? results[i] : null;
                return _FeatureRow(feature: features[i], result: r);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.feature, required this.result});
  final _Feature feature;
  final _TestResult? result;

  @override
  Widget build(BuildContext context) {
    final Color iconColor;
    final Widget indicator;

    if (result == null) {
      iconColor = _kTextSub;
      indicator = Container(
        width: 8,
        height: 8,
        decoration:
            const BoxDecoration(shape: BoxShape.circle, color: _kDivider),
      );
    } else if (result!.passed) {
      iconColor = _kGreen;
      indicator = const Icon(Icons.check_circle, color: _kGreen, size: 16);
    } else {
      iconColor = _kRed;
      indicator = const Icon(Icons.cancel, color: _kRed, size: 16);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(feature.icon, color: iconColor, size: 15),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(feature.name,
                    style: TextStyle(
                        color: result == null ? _kTextSub : _kTextPrim,
                        fontSize: 12,
                        fontWeight: FontWeight.w500)),
                Text(feature.subtitle,
                    style: const TextStyle(color: _kTextSub, fontSize: 10)),
              ],
            ),
          ),
          indicator,
        ],
      ),
    );
  }
}

// ── Run button ─────────────────────────────────────────────────────────────────
class _RunButton extends StatelessWidget {
  const _RunButton({required this.running, required this.onTap});
  final bool running;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 54,
        decoration: BoxDecoration(
          gradient: running
              ? const LinearGradient(colors: [_kSurface, _kSurface])
              : const LinearGradient(
                  colors: [Color(0xFF00BCD4), Color(0xFF0097A7)]),
          borderRadius: BorderRadius.circular(14),
          boxShadow: running
              ? []
              : [
                  BoxShadow(
                    color: _kTeal.withAlpha(80),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (running)
              const SizedBox(
                  width: 20,
                  height: 20,
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: _kTeal))
            else
              const Icon(Icons.play_arrow_rounded,
                  color: Colors.white, size: 24),
            const SizedBox(width: 10),
            Text(
              running ? 'Running tests…' : 'Run All Tests',
              style: TextStyle(
                  color: running ? _kTextSub : Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Right panel — results list ─────────────────────────────────────────────────
class _ResultsPanel extends StatelessWidget {
  const _ResultsPanel({
    required this.results,
    required this.running,
    required this.features,
  });
  final List<_TestResult> results;
  final bool running;
  final List<_Feature> features;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kDivider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                const Icon(Icons.science, color: _kTeal, size: 18),
                const SizedBox(width: 8),
                const Text('TEST RESULTS',
                    style: TextStyle(
                        color: _kTextSub,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2)),
                const Spacer(),
                if (results.isNotEmpty)
                  Text('${results.length} / ${features.length}',
                      style: const TextStyle(color: _kTextSub, fontSize: 12)),
              ],
            ),
          ),
          const Divider(color: _kDivider, height: 1),

          // Cards
          Expanded(
            child: results.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.play_circle_outline,
                            color: _kTextSub.withAlpha(80), size: 64),
                        const SizedBox(height: 12),
                        const Text('Press "Run All Tests" to begin',
                            style: TextStyle(color: _kTextSub, fontSize: 16)),
                        const SizedBox(height: 6),
                        const Text(
                            '13 tests covering the full zstd_dart_webos API',
                            style: TextStyle(color: _kTextSub, fontSize: 13)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: results.length,
                    itemBuilder: (_, i) {
                      final r = results[i];
                      final f = i < features.length ? features[i] : null;
                      return _ResultCard(result: r, feature: f, index: i);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.result,
    required this.feature,
    required this.index,
  });
  final _TestResult result;
  final _Feature? feature;
  final int index;

  @override
  Widget build(BuildContext context) {
    final accent = result.passed ? _kGreen : _kRed;
    final bgColor = result.passed ? _kGreen.withAlpha(15) : _kRed.withAlpha(15);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withAlpha(60)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Index badge
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withAlpha(30),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('${index + 1}',
                  style: TextStyle(
                      color: accent,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 12),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (feature != null) ...[
                        Icon(feature!.icon, color: accent, size: 15),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(result.name,
                            style: TextStyle(
                                color: _kTextPrim,
                                fontSize: 14,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(result.detail,
                      style: TextStyle(
                          color:
                              result.passed ? _kTextSub : _kRed.withAlpha(200),
                          fontSize: 12,
                          fontFamily: 'monospace'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),

            // Pass/fail icon
            const SizedBox(width: 8),
            Icon(
              result.passed ? Icons.check_circle : Icons.cancel,
              color: accent,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shared widgets ─────────────────────────────────────────────────────────────

class _ProgressBar extends StatelessWidget {
  const _ProgressBar(
      {required this.passed, required this.failed, required this.total});
  final int passed, failed, total;

  @override
  Widget build(BuildContext context) {
    final pFrac = total > 0 ? passed / total : 0.0;
    final fFrac = total > 0 ? failed / total : 0.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: Row(
          children: [
            if (pFrac > 0)
              Expanded(
                flex: (pFrac * 1000).round(),
                child: Container(color: _kGreen),
              ),
            if (fFrac > 0)
              Expanded(
                flex: (fFrac * 1000).round(),
                child: Container(color: _kRed),
              ),
            if (pFrac + fFrac < 1.0)
              Expanded(
                flex: ((1.0 - pFrac - fFrac) * 1000).round().clamp(1, 1000),
                child: Container(color: _kDivider),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, this.color, this.icon);
  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.label, this.value);
  final IconData icon;
  final String label, value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _kTextSub, size: 14),
        const SizedBox(width: 8),
        SizedBox(
          width: 64,
          child: Text(label,
              style: const TextStyle(color: _kTextSub, fontSize: 12)),
        ),
        Expanded(
          child: Text(value,
              style: const TextStyle(color: _kTextPrim, fontSize: 12),
              overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

class _HDivider extends StatelessWidget {
  const _HDivider();
  @override
  Widget build(BuildContext context) =>
      const Divider(color: _kDivider, height: 1, thickness: 1);
}

// ── Background grid painter ────────────────────────────────────────────────────
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1A1A2E).withAlpha(120)
      ..strokeWidth = 0.5;
    const step = 60.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ── Data models ────────────────────────────────────────────────────────────────
class _TestResult {
  const _TestResult({
    required this.name,
    required this.detail,
    required this.passed,
  });

  factory _TestResult.pass(String name, String detail) =>
      _TestResult(name: name, detail: detail, passed: true);

  factory _TestResult.fail(String name, String detail) =>
      _TestResult(name: name, detail: detail, passed: false);

  final String name;
  final String detail;
  final bool passed;
}
