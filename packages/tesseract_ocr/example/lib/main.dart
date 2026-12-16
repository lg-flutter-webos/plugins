// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// tesseract_ocr_webos example — TV-friendly OCR showcase dashboard.
//
// Architecture (R14-phase3):
//   All OCR is performed by /usr/bin/tesseract as a subprocess.
//   Flutter assets are extracted to /tmp/<name>.png before OCR.
//   No in-process TessBaseAPI calls are made.
//
// Test assets:
//   english_paragraph.png  — multi-line English text  (extractText)
//   invoice_sample.png     — structured text + numbers (extractWithConfidence)
//   region_demo.png        — extractTextWithRegion (top-left crop)
//   batch_1.png            — first image for batchExtract
//   batch_2.png            — second image for batchExtract

import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tesseract_ocr_webos/tesseract_ocr_webos.dart';

// ── Build stamp ───────────────────────────────────────────────────────────────
const String kBuildStamp = 'R14-phase3';
const String kTessDataPath = '/usr/share/tessdata';

// ── Logger ────────────────────────────────────────────────────────────────────
void _log(String msg) {
  final line = '[TesseractDart] $msg';
  dev.log(line, name: 'TesseractOcr');
  try {
    File('/tmp/tesseract_dart.log')
        .writeAsStringSync('$line\n', mode: FileMode.append);
  } catch (_) {}
}

// ── Asset registry ────────────────────────────────────────────────────────────
// Each asset is extracted from the Flutter bundle to /tmp once at startup.
// All OCR calls pass the /tmp path — /usr/bin/tesseract reads from disk.
const Map<String, String> kAssets = {
  'english_paragraph': 'assets/english_paragraph.png',
  'invoice_sample': 'assets/invoice_sample.png',
  'region_demo': 'assets/region_demo.png',
  'batch_1': 'assets/batch_1.png',
  'batch_2': 'assets/batch_2.png',
};

// ── Test definitions ──────────────────────────────────────────────────────────
class _Test {
  final String id, label, description, assetKey;
  const _Test(this.id, this.label, this.description, this.assetKey);
}

const _tests = [
  _Test('fork_test', 'Fork Test', 'fork+execve+waitpid go/no-go probe',
      'english_paragraph'),
  _Test('version_sub', 'Version (subprocess)',
      'tesseract --version via subprocess stdout', 'english_paragraph'),
  _Test('version', 'Version (cached)', 'Returns cached version string',
      'english_paragraph'),
  _Test('platform', 'Platform Version', 'webOS kernel + Tesseract version',
      'english_paragraph'),
  _Test('extract', 'Extract Text', 'OCR english_paragraph.png --oem 1 --psm 3',
      'english_paragraph'),
  _Test('bytes', 'Extract from Bytes', 'Write bytes to /tmp, subprocess OCR',
      'english_paragraph'),
  _Test('region', 'Region OCR', 'Leptonica crop (0,0,200×100) + subprocess',
      'region_demo'),
  _Test('confidence', 'Word Confidence (TSV)',
      'Per-word confidence via tesseract tsv', 'invoice_sample'),
  _Test('batch', 'Batch Extract', 'Two images in one call', 'batch_1'),
];

void main() => runApp(const TesseractExample());

class TesseractExample extends StatelessWidget {
  const TesseractExample({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'tesseract_ocr_webos',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: Color(0xFFE040FB)),
          scaffoldBackgroundColor: const Color(0xFF0D0D0D),
        ),
        home: const _Dashboard(),
      );
}

// ── Dashboard ─────────────────────────────────────────────────────────────────
class _Dashboard extends StatefulWidget {
  const _Dashboard();
  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  final Map<String, String> _paths = {};
  String? _assetError;
  bool _assetsReady = false;
  final Map<String, _Result> _results = {};
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _log('APP START  stamp=$kBuildStamp  ${DateTime.now().toIso8601String()}');
    _extractAssets();
  }

  // Extract all PNG assets from the Flutter bundle to /tmp.
  Future<void> _extractAssets() async {
    final errors = <String>[];
    for (final entry in kAssets.entries) {
      final tmpPath = '/tmp/tess_${entry.key}.png';
      try {
        final bytes = await rootBundle.load(entry.value);
        await File(tmpPath).writeAsBytes(bytes.buffer.asUint8List());
        _paths[entry.key] = tmpPath;
        _log('asset ${entry.key} → $tmpPath  (${bytes.lengthInBytes} bytes)');
      } catch (e) {
        errors.add('${entry.key}: $e');
        _log('asset ${entry.key} FAILED: $e');
      }
    }
    if (mounted)
      setState(() {
        _assetsReady = errors.isEmpty;
        _assetError = errors.isEmpty ? null : errors.join('\n');
      });
  }

  Future<void> _runAll() async {
    if (_running || !_assetsReady) return;
    setState(() {
      _running = true;
      _results.clear();
    });
    for (final t in _tests) {
      await _runOne(t);
      await Future.delayed(const Duration(milliseconds: 100));
    }
    setState(() => _running = false);
  }

  Future<void> _runOne(_Test t) async {
    _log('--- START: ${t.id} ---');
    setState(() => _results[t.id] = _Result.running());
    try {
      final sw = Stopwatch()..start();
      final r = await _execute(t);
      sw.stop();
      final timed = _Result(r.state, r.summary, r.preview, r.details,
          '${sw.elapsedMilliseconds} ms');
      _log('${t.id}: ${timed.state.name} "${timed.summary}" ${timed.elapsed}');
      setState(() => _results[t.id] = timed);
    } on MissingPluginException {
      setState(() => _results[t.id] = _Result.fail('Plugin not registered'));
    } on PlatformException catch (e) {
      setState(() =>
          _results[t.id] = _Result.fail('[${e.code}] ${e.message ?? ""}'));
    } catch (e) {
      setState(() => _results[t.id] = _Result.fail(e.toString()));
    }
    _log('--- END: ${t.id} ---');
  }

  Future<_Result> _execute(_Test t) async {
    final cfg = const OcrConfig(language: 'eng', tessDataPath: kTessDataPath);
    final img = _paths[t.assetKey];
    final img2 = _paths['batch_2'];

    switch (t.id) {
      case 'fork_test':
        {
          final m = await TesseractOcrWebos.forkTest();
          final ok = m['ok'] as bool? ?? false;
          final detail = m['detail'] as String? ?? '';
          final errno = m['errno'] as int? ?? -1;
          _log('fork_test: ok=$ok detail=$detail errno=$errno');
          return ok
              ? _Result.pass('fork+exec+waitpid succeeded', preview: detail)
              : _Result.fail('BLOCKED  errno=$errno  $detail');
        }

      case 'version_sub':
        {
          final v = await TesseractOcrWebos.getVersionSubprocess();
          _log('version_sub: $v');
          if (v == null || v.isEmpty) return _Result.fail('empty stdout');
          return _Result.pass('subprocess stdout OK', preview: v);
        }

      case 'version':
        {
          final v = await TesseractOcrWebos.getVersion();
          if (v == null || v.isEmpty) return _Result.fail('null version');
          return _Result.pass('Tesseract $v');
        }

      case 'platform':
        {
          final v = await TesseractOcrWebos.getPlatformVersion();
          if (v == null || v.isEmpty) return _Result.fail('null');
          return _Result.pass(v);
        }

      case 'extract':
        {
          if (img == null) return _Result.fail('asset not ready');
          final r = await TesseractOcrWebos.extractText(img, config: cfg);
          _log('extract: conf=${r.confidence} chars=${r.text.length}');
          if (r.text.isEmpty) return _Result.fail('0 chars');
          return _Result.pass(
            'conf=${r.confidence}  ${r.text.length} chars',
            preview:
                r.text.length > 80 ? '${r.text.substring(0, 80)}…' : r.text,
          );
        }

      case 'bytes':
        {
          if (img == null) return _Result.fail('asset not ready');
          final bytes = await File(img).readAsBytes();
          final r =
              await TesseractOcrWebos.extractTextFromBytes(bytes, config: cfg);
          _log('bytes: conf=${r.confidence} chars=${r.text.length}');
          if (r.text.isEmpty) return _Result.fail('0 chars');
          return _Result.pass('conf=${r.confidence}  ${r.text.length} chars');
        }

      case 'region':
        {
          if (img == null) return _Result.fail('asset not ready');
          final r = await TesseractOcrWebos.extractTextWithRegion(img,
              regionX: 0,
              regionY: 0,
              regionWidth: 200,
              regionHeight: 100,
              config: cfg);
          _log('region: conf=${r.confidence} chars=${r.text.length}');
          return _Result.pass(
            'crop 200×100  conf=${r.confidence}  ${r.text.length} chars',
            preview: r.text.isNotEmpty
                ? (r.text.length > 80 ? '${r.text.substring(0, 80)}…' : r.text)
                : '(empty)',
          );
        }

      case 'confidence':
        {
          if (img == null) return _Result.fail('asset not ready');
          final words =
              await TesseractOcrWebos.extractWithConfidence(img, config: cfg);
          _log('confidence: words=${words.length}');
          if (words.isEmpty) return _Result.pass('0 words');
          final mean =
              words.fold<int>(0, (s, w) => s + w.confidence) ~/ words.length;
          final top5 =
              words.take(5).map((w) => '${w.word}(${w.confidence}%)').join(' ');
          return _Result.pass('${words.length} words  mean=$mean%',
              preview: top5);
        }

      case 'batch':
        {
          if (img == null || img2 == null)
            return _Result.fail('assets not ready');
          final results =
              await TesseractOcrWebos.batchExtract([img, img2], config: cfg);
          final ok = results.where((r) => r.isSuccess).length;
          _log('batch: $ok/${results.length}');
          final details = results
              .asMap()
              .entries
              .map((e) => '[${e.key}] ${e.value.isSuccess ? "✓" : "✗"}'
                  '  ${e.value.text.length} chars'
                  '${e.value.error != null ? "  ${e.value.error}" : ""}')
              .toList();
          return _Result.pass('$ok/${results.length} succeeded',
              details: details);
        }

      default:
        return _Result.fail('unknown test: ${t.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final passed = _results.values.where((r) => r.state == _State.pass).length;
    final failed = _results.values.where((r) => r.state == _State.fail).length;

    return Scaffold(
        body: Padding(
      padding: const EdgeInsets.all(36),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header
        Row(children: [
          const Icon(Icons.text_fields, color: Color(0xFFE040FB), size: 32),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text('tesseract_ocr_webos',
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFE040FB))),
                Text(
                    _assetError != null
                        ? '⚠ asset error: $_assetError'
                        : _assetsReady
                            ? 'stamp=$kBuildStamp  tessdata=$kTessDataPath'
                            : 'Extracting assets…',
                    style: TextStyle(
                        fontSize: 11,
                        color:
                            _assetError != null ? Colors.red : Colors.white38)),
              ])),
          if (_results.isNotEmpty) _Badge(passed, failed, _tests.length),
        ]),
        const SizedBox(height: 20),
        Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Test list
          SizedBox(
              width: 370,
              child: Column(children: [
                for (final t in _tests)
                  _Tile(t, _results[t.id],
                      (_running || !_assetsReady) ? null : () => _runOne(t)),
                const SizedBox(height: 10),
                _RunAllButton(_running || !_assetsReady, _runAll),
              ])),
          const SizedBox(width: 24),
          // Detail panel
          Expanded(child: _DetailPanel(_results, _tests)),
        ])),
      ]),
    ));
  }
}

// ── Result model ──────────────────────────────────────────────────────────────
enum _State { running, pass, fail }

class _Result {
  final _State state;
  final String summary;
  final String? preview, elapsed;
  final List<String> details;
  const _Result(this.state, this.summary, this.preview, this.details,
      [this.elapsed]);
  factory _Result.running() =>
      const _Result(_State.running, 'Running…', null, []);
  factory _Result.pass(String s,
          {String? preview, List<String> details = const []}) =>
      _Result(_State.pass, s, preview, details);
  factory _Result.fail(String s) => _Result(_State.fail, s, null, []);
}

// ── Shared widgets ────────────────────────────────────────────────────────────
class _Badge extends StatelessWidget {
  const _Badge(this.passed, this.failed, this.total);
  final int passed, failed, total;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
          color: failed > 0 ? Colors.red.shade900 : Colors.green.shade900,
          borderRadius: BorderRadius.circular(8)),
      child: Text(
          '$passed/$total passed${failed > 0 ? "  •  $failed failed" : ""}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)));
}

class _Tile extends StatefulWidget {
  const _Tile(this.test, this.result, this.onRun);
  final _Test test;
  final _Result? result;
  final VoidCallback? onRun;
  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _focused = false;
  Color get _c {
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
      padding: const EdgeInsets.only(bottom: 5),
      child: Focus(
          onFocusChange: (f) => setState(() => _focused = f),
          child: GestureDetector(
              onTap: widget.onRun,
              child: Container(
                decoration: BoxDecoration(
                    color: _focused
                        ? const Color(0xFFE040FB).withOpacity(0.12)
                        : const Color(0xFF1A1A1A),
                    border: Border.all(
                        color: _focused ? const Color(0xFFE040FB) : _c,
                        width: _focused ? 2 : 1),
                    borderRadius: BorderRadius.circular(5)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Row(children: [
                  Icon(_icon, color: _c, size: 15),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Row(children: [
                          Text(widget.test.label,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                          if (widget.result?.elapsed != null) ...[
                            const SizedBox(width: 6),
                            Text(widget.result!.elapsed!,
                                style: const TextStyle(
                                    fontSize: 10, color: Colors.white38)),
                          ],
                        ]),
                        Text(widget.test.description,
                            style: const TextStyle(
                                fontSize: 10, color: Colors.white38)),
                      ])),
                  if (widget.result?.state == _State.running)
                    const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                ]),
              ))));
}

class _RunAllButton extends StatefulWidget {
  const _RunAllButton(this.disabled, this.onPressed);
  final bool disabled;
  final VoidCallback onPressed;
  @override
  State<_RunAllButton> createState() => _RunAllButtonState();
}

class _RunAllButtonState extends State<_RunAllButton> {
  bool _focused = false;
  static const _accent = Color(0xFFE040FB);
  @override
  Widget build(BuildContext context) => Focus(
      onFocusChange: (f) => setState(() => _focused = f),
      child: GestureDetector(
          onTap: widget.disabled ? null : widget.onPressed,
          child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                  color: _focused ? _accent : _accent.withOpacity(0.72),
                  borderRadius: BorderRadius.circular(5)),
              child: Center(
                  child: widget.disabled
                      ? const Row(mainAxisSize: MainAxisSize.min, children: [
                          SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2)),
                          SizedBox(width: 8),
                          Text('Running…',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white)),
                        ])
                      : const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.play_arrow, color: Colors.white, size: 18),
                          SizedBox(width: 6),
                          Text('Run All Tests',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white)),
                        ])))));
}

class _DetailPanel extends StatelessWidget {
  const _DetailPanel(this.results, this.tests);
  final Map<String, _Result> results;
  final List<_Test> tests;
  @override
  Widget build(BuildContext context) {
    if (results.isEmpty)
      return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: const Color(0xFF1A1A1A),
              borderRadius: BorderRadius.circular(8)),
          child: const Center(
              child: Text('Press "Run All Tests" to begin',
                  style: TextStyle(color: Colors.white38))));

    return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: const Color(0xFF1A1A1A),
            borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Results',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFE040FB))),
          const Divider(color: Colors.white12),
          Expanded(
              child: ListView(
                  children: tests.map((t) {
            final r = results[t.id];
            if (r == null) return const SizedBox();
            final c = r.state == _State.pass
                ? Colors.green
                : r.state == _State.fail
                    ? Colors.red
                    : Colors.orange;
            final ic = r.state == _State.pass
                ? Icons.check_circle
                : r.state == _State.fail
                    ? Icons.error
                    : Icons.hourglass_top;
            return Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(ic, color: c, size: 14),
                        const SizedBox(width: 7),
                        Text(t.label,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12)),
                        if (r.elapsed != null) ...[
                          const SizedBox(width: 6),
                          Text(r.elapsed!,
                              style: const TextStyle(
                                  fontSize: 10, color: Colors.white38)),
                        ],
                      ]),
                      Padding(
                          padding: const EdgeInsets.only(left: 21, top: 2),
                          child: Text(r.summary,
                              style: TextStyle(
                                  fontSize: 11,
                                  color: r.state == _State.pass
                                      ? Colors.greenAccent
                                      : r.state == _State.fail
                                          ? Colors.redAccent
                                          : Colors.white70))),
                      if (r.preview != null && r.preview!.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(left: 21, top: 3),
                            child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                    color: Colors.white10,
                                    borderRadius: BorderRadius.circular(3)),
                                child: Text('"${r.preview}"',
                                    style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.white70,
                                        fontStyle: FontStyle.italic)))),
                      if (r.details.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(left: 21, top: 2),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: r.details
                                    .map((d) => Text(d,
                                        style: const TextStyle(
                                            fontSize: 9,
                                            color: Colors.white38)))
                                    .toList())),
                      const Divider(color: Colors.white12, height: 10),
                    ]));
          }).toList())),
        ]));
  }
}

/// Dart plugin class registered by the Flutter webOS build system.
class TesseractOcrWebosPlugin {
  static void registerWith() {}
}
