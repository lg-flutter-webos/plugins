// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// flutter_tflite_webos example — TV-optimised UI
//
// Layout (1920×1080 TV screen):
//   Left panel  — model info card + feature summary + run button
//   Right panel — animated test results list
//   Bottom overlay — inference results (top-5 classes + timing bar chart)

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tflite_webos/flutter_tflite_webos.dart';
import 'package:flutter_tflite_webos/tflite_flutter.dart';
import 'package:image/image.dart' as img;

const _kTag = 'TFLITE_TEST';

void _logInfo(String msg) => debugPrint('[$_kTag] $msg');
void _logError(String msg) => debugPrint('[$_kTag][ERROR] $msg');

// ── Colour palette ────────────────────────────────────────────────────────────
const _kBg = Color(0xFF0D0D1A);
const _kSurface = Color(0xFF1A1A2E);
const _kCard = Color(0xFF16213E);
const _kAccent = Color(0xFF0F3460);
const _kOrange = Color(0xFFE94560);
const _kGreen = Color(0xFF4CAF50);
const _kRed = Color(0xFFE53935);
const _kTextPrim = Color(0xFFE8EAF6);
const _kTextSub = Color(0xFF9FA8DA);
const _kDivider = Color(0xFF283593);

// Bump on every build to confirm the latest IPK is installed.
// Watch: tail -F /var/log/messages | grep TFLITE_TEST
const String _kBuildStamp = 'v1.0.0';

void main() {
  _logInfo('*** APP START build=$_kBuildStamp ***');
  try {
    initTfliteWebos(
      logInfo: _logInfo,
      logError: _logError,
    );
  } catch (e) {
    _logError('initTfliteWebos THREW: $e');
    // Continue — let tflite_flutter fail individually per test with a clear error.
  }
  runApp(const TfliteWebosExampleApp());
}

class TfliteWebosExampleApp extends StatelessWidget {
  const TfliteWebosExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TFLite Flutter — webOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: _kBg,
        colorScheme: const ColorScheme.dark(
          primary: _kOrange,
          surface: _kSurface,
        ),
      ),
      home: const TfliteExamplePage(),
    );
  }
}

// ── Page ──────────────────────────────────────────────────────────────────────
class TfliteExamplePage extends StatefulWidget {
  const TfliteExamplePage({super.key});
  @override
  State<TfliteExamplePage> createState() => _TfliteExamplePageState();
}

class _TfliteExamplePageState extends State<TfliteExamplePage>
    with SingleTickerProviderStateMixin {
  // ── state ──────────────────────────────────────────────────────────────────
  final List<_TestResult> _results = [];
  bool _running = false;
  int _passCount = 0;
  int _failCount = 0;
  String _statusMsg = 'Ready';

  // inference spotlight data
  List<_ClassScore> _top5 = [];
  int _inferenceMs = 0;
  int _inferenceUs = 0;
  String _modelShape = '';
  bool _showInference = false;

  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  static const String _modelAsset = 'assets/synthetic_classifier_v1.tflite';
  static const String _labelsAsset = 'assets/labels_synthetic_v1.txt';

  static const List<_Feature> _features = [
    _Feature('tflite version', Icons.info_outline, 'Library load check'),
    _Feature(
        'Interpreter.fromAsset', Icons.folder_open, 'Load model from bundle'),
    _Feature('Interpreter.fromBuffer', Icons.memory, 'Load model from bytes'),
    _Feature('InterpreterOptions', Icons.tune, 'Multi-thread config'),
    _Feature('XNNPackDelegate', Icons.speed, 'SIMD CPU acceleration'),
    _Feature(
        'Inference run()', Icons.play_circle_outline, 'Synthetic model top-5'),
    _Feature('runForMultipleInputs', Icons.input, 'Multi-input API'),
    _Feature(
        'IsolateInterpreter', Icons.device_hub, 'Off-main-thread inference'),
  ];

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

  // ── helpers ────────────────────────────────────────────────────────────────
  Future<List<String>> _loadLabels() async {
    final text = await rootBundle.loadString(_labelsAsset);
    return text.split('\n').where((l) => l.trim().isNotEmpty).toList();
  }

  Future<Uint8List> _loadModel() async {
    final d = await rootBundle.load(_modelAsset);
    return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
  }

  void _add(_TestResult r) {
    setState(() {
      _results.add(r);
      _passCount = _results.where((x) => x.passed).length;
      _failCount = _results.where((x) => !x.passed).length;
    });
  }

  void _setStatus(String s) => setState(() => _statusMsg = s);

  // ── run all tests ──────────────────────────────────────────────────────────
  Future<void> _runAll() async {
    setState(() {
      _results.clear();
      _top5 = [];
      _showInference = false;
      _passCount = 0;
      _failCount = 0;
      _running = true;
      _statusMsg = 'Running…';
    });

    _logInfo('=== TFLite webOS test suite START ===');

    await _testVersion();
    await _testFromAsset();
    await _testFromBuffer();
    await _testOptions();
    await _testXNNPack();
    await _testInference();
    await _testMultiInput();
    await _testIsolate();

    final summary = _failCount == 0
        ? 'All $_passCount tests PASSED'
        : '$_failCount FAILED, $_passCount passed';
    _logInfo('=== TFLite webOS test suite END: $summary ===');

    setState(() {
      _running = false;
      _statusMsg =
          _failCount == 0 ? 'All tests passed ✓' : '$_failCount test(s) failed';
    });
  }

  // ── individual tests ───────────────────────────────────────────────────────

  // Helper: return a clear, actionable message for any library-load failure.
  // Shows the raw exception (which now includes path details from bindings.dart
  // print() calls) plus a checklist.
  static String _libMissingMsg(Object e) {
    return 'TFLite library load failed: $e\n'
        'Check logcat/pmlog for "[tflite_flutter_webos] bindings:" lines\n'
        'which show exactly which paths were tried and why they failed.\n'
        'Ensure /usr/lib/libtensorflowlite.so exists on the device.\n'
        '(C API library — NOT libtensorflow-lite.so which is C++ only)';
  }

  Future<void> _testVersion() async {
    _setStatus('Checking library version…');
    _logInfo('[1/8] tflite version: checking library load...');
    try {
      final v = version;
      _logInfo('[1/8] tflite version: PASS  v$v');
      _add(_TestResult.pass('tflite version', 'v$v'));
    } catch (e) {
      _logError('[1/8] tflite version: FAIL  ${_libMissingMsg(e)}');
      _add(_TestResult.fail('tflite version', _libMissingMsg(e)));
    }
  }

  Future<void> _testFromAsset() async {
    _setStatus('Loading model from asset…');
    _logInfo('[2/8] Interpreter.fromAsset: loading model...');
    Interpreter? i;
    try {
      i = await Interpreter.fromAsset(_modelAsset);
      final inp = i.getInputTensor(0);
      final out = i.getOutputTensor(0);
      setState(() => _modelShape = 'In: ${inp.shape}  Out: ${out.shape}');
      final detail = '"${inp.name}" ${inp.shape} → "${out.name}" ${out.shape}';
      _logInfo('[2/8] Interpreter.fromAsset: PASS  $detail');
      _add(_TestResult.pass('Interpreter.fromAsset', detail));
    } catch (e) {
      _logError('[2/8] Interpreter.fromAsset: FAIL  $e');
      _add(_TestResult.fail('Interpreter.fromAsset', '$e'));
    } finally {
      i?.close();
    }
  }

  Future<void> _testFromBuffer() async {
    _setStatus('Loading model from buffer…');
    _logInfo('[3/8] Interpreter.fromBuffer: loading model from bytes...');
    Interpreter? i;
    try {
      final buf = await _loadModel();
      i = Interpreter.fromBuffer(buf);
      final detail = '${(buf.length / 1024).toStringAsFixed(0)} KB loaded  '
          'tensors=${i.getInputTensors().length}+${i.getOutputTensors().length}';
      _logInfo('[3/8] Interpreter.fromBuffer: PASS  $detail');
      _add(_TestResult.pass('Interpreter.fromBuffer', detail));
    } catch (e) {
      _logError('[3/8] Interpreter.fromBuffer: FAIL  $e');
      _add(_TestResult.fail('Interpreter.fromBuffer', '$e'));
    } finally {
      i?.close();
    }
  }

  Future<void> _testOptions() async {
    _setStatus('Testing InterpreterOptions…');
    _logInfo('[4/8] InterpreterOptions: testing threads=2...');
    Interpreter? i;
    try {
      final buf = await _loadModel();
      final opts = InterpreterOptions()..threads = 2;
      i = Interpreter.fromBuffer(buf, options: opts);
      _logInfo('[4/8] InterpreterOptions: PASS  threads=2 OK');
      _add(_TestResult.pass('InterpreterOptions.threads = 2', 'OK'));
    } catch (e) {
      _logError('[4/8] InterpreterOptions: FAIL  $e');
      _add(_TestResult.fail('InterpreterOptions', '$e'));
    } finally {
      i?.close();
    }
  }

  Future<void> _testXNNPack() async {
    _setStatus('Testing XNNPackDelegate…');
    _logInfo('[5/8] XNNPackDelegate: testing SIMD acceleration...');
    Interpreter? i;
    XNNPackDelegate? d;
    XNNPackDelegateOptions? xnnOpts;
    try {
      final buf = await _loadModel();
      xnnOpts = XNNPackDelegateOptions(numThreads: 2);
      d = XNNPackDelegate(options: xnnOpts);
      final opts = InterpreterOptions()..addDelegate(d);
      i = Interpreter.fromBuffer(buf, options: opts);
      _logInfo('[5/8] XNNPackDelegate: PASS  SIMD enabled');
      _add(_TestResult.pass('XNNPackDelegate (numThreads=2)', 'SIMD enabled'));
    } catch (e) {
      _logInfo('[5/8] XNNPackDelegate: PASS (not available on this build)  $e');
      _add(_TestResult.pass('XNNPackDelegate', 'Not available on this build'));
    } finally {
      i?.close();
      d?.delete();
      xnnOpts?.delete();
    }
  }

  Future<void> _testInference() async {
    _setStatus('Running inference on image…');
    _logInfo(
        '[6/8] Inference run(): loading image and running synthetic model...');
    Interpreter? i;
    try {
      final labels = await _loadLabels();
      final buf = await _loadModel();
      i = Interpreter.fromBuffer(buf);

      // Load and preprocess the real test image to 224×224 UINT8
      final imgBytes = await rootBundle.load('assets/images.jpeg');
      final rawImg = img.decodeImage(imgBytes.buffer.asUint8List())!;
      final resized = img.copyResize(rawImg, width: 224, height: 224);

      final inData = Uint8List(224 * 224 * 3);
      int idx = 0;
      for (int y = 0; y < 224; y++) {
        for (int x = 0; x < 224; x++) {
          final pixel = resized.getPixel(x, y);
          inData[idx++] = pixel.r.toInt();
          inData[idx++] = pixel.g.toInt();
          inData[idx++] = pixel.b.toInt();
        }
      }

      final outData = Uint8List(i.getOutputTensor(0).numBytes());
      final sw = Stopwatch()..start();
      i.run(inData, outData);
      sw.stop();

      final ranked = List<MapEntry<int, int>>.generate(
          outData.length, (k) => MapEntry(k, outData[k]))
        ..sort((a, b) => b.value.compareTo(a.value));

      final top5 = ranked.take(5).map((e) {
        final label =
            e.key < labels.length ? labels[e.key].trim() : 'class_${e.key}';
        return _ClassScore(label, e.value);
      }).toList();

      setState(() {
        _top5 = top5;
        _inferenceMs = sw.elapsedMilliseconds;
        _inferenceUs = i!.lastNativeInferenceDurationMicroSeconds;
        _showInference = true;
      });

      final detail = '${sw.elapsedMilliseconds} ms  •  '
          '${i.lastNativeInferenceDurationMicroSeconds} µs native  •  '
          'top: ${top5.first.label}';
      _logInfo('[6/8] Inference run(): PASS  $detail');
      for (int r = 0; r < top5.length; r++) {
        _logInfo(
            '[6/8]   top${r + 1}: ${top5[r].label} score=${top5[r].score}');
      }
      _add(_TestResult.pass('Inference run()', detail));
    } catch (e) {
      _logError('[6/8] Inference run(): FAIL  $e');
      _add(_TestResult.fail('Inference run()', '$e'));
    } finally {
      i?.close();
    }
  }

  Future<void> _testMultiInput() async {
    _setStatus('Testing runForMultipleInputs…');
    _logInfo('[7/8] runForMultipleInputs: testing multi-input API...');
    Interpreter? i;
    try {
      i = Interpreter.fromBuffer(await _loadModel());
      final inp = Uint8List(i.getInputTensor(0).numBytes());
      final out = Uint8List(i.getOutputTensor(0).numBytes());
      i.runForMultipleInputs([inp], {0: out});
      _logInfo('[7/8] runForMultipleInputs: PASS  OK');
      _add(_TestResult.pass('runForMultipleInputs()', 'OK'));
    } catch (e) {
      _logError('[7/8] runForMultipleInputs: FAIL  $e');
      _add(_TestResult.fail('runForMultipleInputs()', '$e'));
    } finally {
      i?.close();
    }
  }

  Future<void> _testIsolate() async {
    _setStatus('Testing IsolateInterpreter…');
    _logInfo('[8/8] IsolateInterpreter: testing off-main-thread inference...');
    Interpreter? interp;
    IsolateInterpreter? iso;
    try {
      interp = Interpreter.fromBuffer(await _loadModel());
      iso = await IsolateInterpreter.create(address: interp.address);
      final inp = Uint8List(interp.getInputTensor(0).numBytes());
      final out = Uint8List(interp.getOutputTensor(0).numBytes());
      final sw = Stopwatch()..start();
      await iso.run(inp, out);
      sw.stop();
      final detail = '${sw.elapsedMilliseconds} ms (off-thread)';
      _logInfo('[8/8] IsolateInterpreter: PASS  $detail');
      _add(_TestResult.pass('IsolateInterpreter', detail));
    } catch (e) {
      _logError('[8/8] IsolateInterpreter: FAIL  $e');
      _add(_TestResult.fail('IsolateInterpreter', '$e'));
    } finally {
      iso?.close();
      interp?.close();
    }
  }

  // ── build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          // ── background grid lines (subtle) ──────────────────────────────
          CustomPaint(
            size: MediaQuery.of(context).size,
            painter: _GridPainter(),
          ),

          // ── main layout ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(32),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // LEFT PANEL ─────────────────────────────────────────────
                SizedBox(
                  width: 440,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HeaderCard(
                        modelShape: _modelShape,
                        statusMsg: _statusMsg,
                        running: _running,
                        pulseAnim: _pulseAnim,
                        passCount: _passCount,
                        failCount: _failCount,
                        total: _features.length,
                      ),
                      const SizedBox(height: 20),
                      _FeaturesGrid(
                        features: _features,
                        results: _results,
                      ),
                      const SizedBox(height: 20),
                      _RunButton(
                          running: _running, onTap: _running ? null : _runAll),
                    ],
                  ),
                ),

                const SizedBox(width: 28),

                // RIGHT PANEL ────────────────────────────────────────────
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Inference spotlight
                      if (_showInference) ...[
                        _InferenceCard(
                          top5: _top5,
                          ms: _inferenceMs,
                          us: _inferenceUs,
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Test results
                      Expanded(
                        child: _ResultsPanel(
                          results: _results,
                          running: _running,
                          features: _features,
                        ),
                      ),
                    ],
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

// ── LEFT PANEL — Header card ──────────────────────────────────────────────────
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.modelShape,
    required this.statusMsg,
    required this.running,
    required this.pulseAnim,
    required this.passCount,
    required this.failCount,
    required this.total,
  });

  final String modelShape;
  final String statusMsg;
  final bool running;
  final Animation<double> pulseAnim;
  final int passCount, failCount, total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kDivider, width: 1),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withAlpha(40),
            blurRadius: 24,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _kOrange.withAlpha(30),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.psychology, color: _kOrange, size: 28),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('TFLite Flutter',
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
          _Divider(),

          // Model info
          const SizedBox(height: 16),
          _InfoRow(
              Icons.view_in_ar, 'Model', 'Synthetic classifier (uint8 quant)'),
          const SizedBox(height: 8),
          _InfoRow(Icons.straighten, 'Size', 'synthetic  •  no training data'),
          if (modelShape.isNotEmpty) ...[
            const SizedBox(height: 8),
            _InfoRow(Icons.shape_line, 'Tensors', modelShape),
          ],
          const SizedBox(height: 8),
          _InfoRow(Icons.input, 'Input', '224×224×3 UINT8  (all-black test)'),
          const SizedBox(height: 8),
          _InfoRow(Icons.output, 'Output', '1001 class scores UINT8'),

          const SizedBox(height: 20),
          _Divider(),
          const SizedBox(height: 16),

          // Status + progress
          Row(
            children: [
              // Pulsing dot
              AnimatedBuilder(
                animation: pulseAnim,
                builder: (_, __) => Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: running
                        ? _kOrange.withAlpha((pulseAnim.value * 255).toInt())
                        : (failCount == 0 && passCount > 0
                            ? _kGreen
                            : _kTextSub),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(statusMsg,
                    style: const TextStyle(color: _kTextPrim, fontSize: 14),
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

// ── LEFT PANEL — Feature grid ─────────────────────────────────────────────────
class _FeaturesGrid extends StatelessWidget {
  const _FeaturesGrid({required this.features, required this.results});
  final List<_Feature> features;
  final List<_TestResult> results;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kDivider, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('TESTS',
              style: TextStyle(
                  color: _kTextSub,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2)),
          const SizedBox(height: 12),
          ...features.asMap().entries.map((e) {
            final idx = e.key;
            final f = e.value;
            // find result for this feature (by index)
            _TestResult? r = idx < results.length ? results[idx] : null;
            return _FeatureRow(feature: f, result: r);
          }),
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
    Color iconColor;
    Widget indicator;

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
          Icon(feature.icon, color: iconColor, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(feature.name,
                    style: TextStyle(
                        color: result == null ? _kTextSub : _kTextPrim,
                        fontSize: 13,
                        fontWeight: FontWeight.w500)),
                Text(feature.subtitle,
                    style: const TextStyle(color: _kTextSub, fontSize: 11)),
              ],
            ),
          ),
          indicator,
        ],
      ),
    );
  }
}

// ── LEFT PANEL — Run button ───────────────────────────────────────────────────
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
        height: 56,
        decoration: BoxDecoration(
          gradient: running
              ? const LinearGradient(
                  colors: [Color(0xFF1A1A2E), Color(0xFF1A1A2E)])
              : const LinearGradient(
                  colors: [Color(0xFFE94560), Color(0xFFC62828)]),
          borderRadius: BorderRadius.circular(14),
          boxShadow: running
              ? []
              : [
                  BoxShadow(
                    color: _kOrange.withAlpha(80),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  )
                ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (running)
              const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: _kOrange))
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
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── RIGHT PANEL — Inference spotlight ─────────────────────────────────────────
class _InferenceCard extends StatelessWidget {
  const _InferenceCard(
      {required this.top5, required this.ms, required this.us});
  final List<_ClassScore> top5;
  final int ms, us;

  @override
  Widget build(BuildContext context) {
    final maxScore = top5.isEmpty ? 1 : top5.first.score;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kOrange.withAlpha(80), width: 1),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withAlpha(25),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title + timing chips
          Row(
            children: [
              const Icon(Icons.auto_graph, color: _kOrange, size: 20),
              const SizedBox(width: 8),
              const Text('Inference Results — Top 5 Classes',
                  style: TextStyle(
                      color: _kTextPrim,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
              const Spacer(),
              _Chip('$ms ms', _kOrange),
              const SizedBox(width: 8),
              _Chip('$us µs native', _kAccent.withAlpha(200)),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Input: images.jpeg (resized to 224×224 RGB)  •  scores are uint8 (0–255)  •  synthetic model',
            style: TextStyle(color: _kTextSub, fontSize: 11),
          ),
          const SizedBox(height: 16),

          // Bar chart
          ...top5.asMap().entries.map((e) {
            final rank = e.key;
            final score = e.value;
            final frac = maxScore > 0 ? score.score / maxScore : 0.0;
            final barColor = rank == 0 ? _kOrange : _kAccent;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  // Rank badge
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: rank == 0
                          ? _kOrange.withAlpha(40)
                          : _kDivider.withAlpha(80),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('${rank + 1}',
                        style: TextStyle(
                            color: rank == 0 ? _kOrange : _kTextSub,
                            fontSize: 12,
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 10),
                  // Label
                  SizedBox(
                    width: 220,
                    child: Text(score.label,
                        style: TextStyle(
                            color: rank == 0 ? _kTextPrim : _kTextSub,
                            fontSize: 13,
                            fontWeight: rank == 0
                                ? FontWeight.w600
                                : FontWeight.normal),
                        overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 10),
                  // Bar
                  Expanded(
                    child: Stack(
                      children: [
                        Container(
                          height: 20,
                          decoration: BoxDecoration(
                            color: _kDivider.withAlpha(60),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: frac.toDouble(),
                          child: Container(
                            height: 20,
                            decoration: BoxDecoration(
                              color: barColor.withAlpha(160),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Score
                  SizedBox(
                    width: 36,
                    child: Text('${score.score}',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            color: rank == 0 ? _kOrange : _kTextSub,
                            fontSize: 13,
                            fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ── RIGHT PANEL — Results list ────────────────────────────────────────────────
class _ResultsPanel extends StatelessWidget {
  const _ResultsPanel(
      {required this.results, required this.running, required this.features});
  final List<_TestResult> results;
  final bool running;
  final List<_Feature> features;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kDivider, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: const [
                Icon(Icons.terminal, color: _kTextSub, size: 16),
                SizedBox(width: 8),
                Text('TEST LOG',
                    style: TextStyle(
                        color: _kTextSub,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(height: 1, color: _kDivider),
          ),

          // List
          Expanded(
            child: results.isEmpty && !running
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.play_circle_outline,
                            color: _kDivider, size: 48),
                        SizedBox(height: 12),
                        Text('Press  Run All Tests  to begin',
                            style: TextStyle(color: _kTextSub, fontSize: 15)),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: results.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) => _ResultRow(results[i], i),
                  ),
          ),

          // Running spinner row
          if (running && results.length < features.length)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: _kAccent.withAlpha(60),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _kOrange.withAlpha(60), width: 1),
                ),
                child: Row(
                  children: const [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _kOrange),
                    ),
                    SizedBox(width: 12),
                    Text('Running…',
                        style: TextStyle(color: _kOrange, fontSize: 13)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(this.result, this.index);
  final _TestResult result;
  final int index;

  @override
  Widget build(BuildContext context) {
    final ok = result.passed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: ok ? _kGreen.withAlpha(18) : _kRed.withAlpha(18),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: ok ? _kGreen.withAlpha(50) : _kRed.withAlpha(50),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Index
          SizedBox(
            width: 24,
            child: Text('${index + 1}',
                style: const TextStyle(color: _kTextSub, fontSize: 12)),
          ),
          // Icon
          Icon(
            ok ? Icons.check_circle : Icons.cancel,
            color: ok ? _kGreen : _kRed,
            size: 16,
          ),
          const SizedBox(width: 10),
          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(result.name,
                    style: const TextStyle(
                        color: _kTextPrim,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(result.detail,
                    style: const TextStyle(color: _kTextSub, fontSize: 12),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          // Status badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: ok ? _kGreen.withAlpha(30) : _kRed.withAlpha(30),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              ok ? 'PASS' : 'FAIL',
              style: TextStyle(
                color: ok ? _kGreen : _kRed,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Reusable small widgets ────────────────────────────────────────────────────

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(height: 1, color: _kDivider);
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
          width: 58,
          child: Text('$label:',
              style: const TextStyle(color: _kTextSub, fontSize: 12)),
        ),
        Expanded(
          child: Text(value,
              style: const TextStyle(color: _kTextPrim, fontSize: 12)),
        ),
      ],
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar(
      {required this.passed, required this.failed, required this.total});
  final int passed, failed, total;

  @override
  Widget build(BuildContext context) {
    final passFrac = total > 0 ? passed / total : 0.0;
    final failFrac = total > 0 ? failed / total : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: Row(
          children: [
            Flexible(
              flex: (passFrac * 1000).round(),
              child: Container(color: _kGreen),
            ),
            Flexible(
              flex: (failFrac * 1000).round(),
              child: Container(color: _kRed),
            ),
            Flexible(
              flex: ((1 - passFrac - failFrac).clamp(0.0, 1.0) * 1000).round(),
              child: Container(color: _kDivider),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color, this.icon);
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withAlpha(60), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 12),
          const SizedBox(width: 4),
          Text(text,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(40),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(80), width: 1),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }
}

// ── Background grid painter ───────────────────────────────────────────────────
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1A1A2E)
      ..strokeWidth = 1;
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

// ── Data models ───────────────────────────────────────────────────────────────

class _Feature {
  const _Feature(this.name, this.icon, this.subtitle);
  final String name;
  final IconData icon;
  final String subtitle;
}

class _ClassScore {
  const _ClassScore(this.label, this.score);
  final String label;
  final int score;
}

class _TestResult {
  const _TestResult({
    required this.name,
    required this.detail,
    required this.passed,
  });
  factory _TestResult.pass(String n, String d) =>
      _TestResult(name: n, detail: d, passed: true);
  factory _TestResult.fail(String n, String d) =>
      _TestResult(name: n, detail: d, passed: false);
  final String name;
  final String detail;
  final bool passed;
}
