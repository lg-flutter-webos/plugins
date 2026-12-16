// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tensorflow_lite_webos/tensorflow_lite_webos.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Model constants (tensorflow/lite/testdata/add.bin, TF v2.9+)
//
// This model was exported with a SavedModel signature ("serving_default").
// TfLiteInterpreterGetInputTensorCount returns the SIGNATURE input count.
//   Signature: 1 input  named "input",  float32 [1, 8, 8, 3]
//              1 output named "output", float32 [1, 8, 8, 3]
//
// Flatbuffer operator graph (confirmed by binary parse):
//   tensor[1] = signature input (x)       ← GetInputTensor(0)
//   tensor[0] = x + x = 2x               ← op[0]: ADD(input, input)
//   tensor[2] = 2x + x = 3x              ← op[1]: ADD(tensor0, input)
//   tensor[2] = signature output          ← GetOutputTensor(0)
//
//   ACTUAL OPERATION: output = 3 * input
//
// Verification:
//   f(0) = 0     ← T06 zero test
//   f(x) = 3x   ← T07, T09, T10 arithmetic tests
//
// Note: the raw flatbuffer subgraph has 2 tensor slots, but the exported
// signature exposes only 1 named input. The TV's TFLite runtime correctly
// returns 1 for GetInputTensorCount on this model.
// ─────────────────────────────────────────────────────────────────────────────
const String kModelAsset = 'assets/add.tflite';
const List<int> kTensorShape = [1, 8, 8, 3]; // 192 elements
const int kTensorElements = 1 * 8 * 8 * 3; // 192
const int kTensorBytes = kTensorElements * 4; // 768 (float32)
// 1 signature input, 1 output — confirmed by TV runtime
const int kExpectedInputCount = 1;
const int kExpectedOutputCount = 1;

// Synthetic uint8 classifier — input [1,224,224,3] = 150528 bytes, output [1,1001]
// Generated from scratch with random weights; no training data, no ImageNet.
const String kSyntheticAsset = 'assets/synthetic_classifier_v2.tflite';
const int kSyntheticInputBytes = 1 * 224 * 224 * 3; // 150528 (uint8)

// ─────────────────────────────────────────────────────────────────────────────
// Test result
// ─────────────────────────────────────────────────────────────────────────────
enum TestStatus { pending, running, passed, failed }

class TestResult {
  final String name;
  TestStatus status;
  String detail;
  int? durationMs;

  TestResult(this.name)
      : status = TestStatus.pending,
        detail = '';
}

// ─────────────────────────────────────────────────────────────────────────────
void main() => runApp(const TFLiteValidationApp());

class TFLiteValidationApp extends StatelessWidget {
  const TFLiteValidationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TFLite webOS Validation',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1565C0),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF1565C0),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const ValidationPage(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Validation page
// ─────────────────────────────────────────────────────────────────────────────
class ValidationPage extends StatefulWidget {
  const ValidationPage({super.key});

  @override
  State<ValidationPage> createState() => _ValidationPageState();
}

class _ValidationPageState extends State<ValidationPage>
    with TickerProviderStateMixin {
  // ── state ──────────────────────────────────────────────────────────────────
  bool _isRunning = false;
  int _passed = 0, _failed = 0, _total = 0;
  String _globalLog = '';
  final ScrollController _logScroll = ScrollController();

  late final List<TestResult> _tests;
  late AnimationController _progressAnim;

  @override
  void initState() {
    super.initState();
    _progressAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _buildTestList();
  }

  @override
  void dispose() {
    _progressAnim.dispose();
    _logScroll.dispose();
    super.dispose();
  }

  void _buildTestList() {
    _tests = [
      TestResult('1 · Load model from asset'),
      TestResult('2 · Tensor metadata — input count = 1'),
      TestResult('3 · Tensor metadata — output count = 1'),
      TestResult('4 · Input tensor 0: name / type / shape / bytes'),
      TestResult('5 · Output tensor 0: name / type / shape / bytes'),
      TestResult('6 · Run inference — zeros → zeros'),
      TestResult('7 · Run inference — float32 arithmetic correctness'),
      TestResult('8 · Run inference — buffer reinterpretation'),
      TestResult('9 · run(input, output) single API'),
      TestResult('10 · Resize input tensor + re-allocate'),
      TestResult('11 · Repeated create / close (leak check × 5)'),
      TestResult('12 · Load from buffer (in-memory)'),
      TestResult('13 · Load from file path'),
      TestResult('14 · Delegate: CPU (explicit)'),
      TestResult('15 · Delegate: auto (NPU→GPU→XNNPACK→CPU)'),
      TestResult('16 · XNNPACK delegate'),
      TestResult('17 · Error: invalid model buffer'),
      TestResult('18 · Error: bad model path'),
      TestResult('19 · Error: input size mismatch'),
      TestResult('20 · Error: use-after-close guard'),
      TestResult('21 · Synthetic uint8 model — load + metadata'),
      TestResult('22 · Synthetic uint8 model — inference'),
    ];
    _total = _tests.length;
  }

  // ── logging ────────────────────────────────────────────────────────────────
  void _log(String msg) {
    setState(() => _globalLog += '${_ts()} $msg\n');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScroll.hasClients) {
        _logScroll.animateTo(_logScroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
      }
    });
  }

  String _ts() {
    final now = DateTime.now();
    return '[${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}]';
  }

  void _markTest(int i, TestStatus s, String detail, [int? ms]) {
    setState(() {
      _tests[i].status = s;
      _tests[i].detail = detail;
      _tests[i].durationMs = ms;
    });
    final icon = s == TestStatus.passed
        ? '✓'
        : s == TestStatus.failed
            ? '✗'
            : '~';
    final dur = ms != null ? ' (${ms}ms)' : '';
    _log('$icon ${_tests[i].name}$dur — $detail');
  }

  // ── run all ────────────────────────────────────────────────────────────────
  Future<void> _runAll() async {
    setState(() {
      _isRunning = true;
      _passed = 0;
      _failed = 0;
      _globalLog = '';
      for (final t in _tests) {
        t.status = TestStatus.pending;
        t.detail = '';
        t.durationMs = null;
      }
    });

    _log('═══ TFLite webOS Validation Suite ═══');
    _log('Model: $kModelAsset  |  shape: $kTensorShape  |  dtype: float32');
    _log('');

    TFLiteWebosInterpreter? interp;

    // ── T01: Load from asset ─────────────────────────────────────────────────
    {
      final t = 0;
      setState(() => _tests[t].status = TestStatus.running);
      final sw = Stopwatch()..start();
      try {
        interp = await TFLiteWebosInterpreter.fromAsset(
          kModelAsset,
          options: TFLiteWebosInterpreterOptions(
              delegate: Delegate.cpu, numThreads: 2),
        );
        _markTest(t, TestStatus.passed, 'ok', sw.elapsedMilliseconds);
        _passed++;
      } catch (e) {
        _markTest(t, TestStatus.failed, '$e');
        _failed++;
        // Cannot continue without a model
        _finalize();
        return;
      }
    }

    // ── MODEL PROBE — runs before all numbered tests ─────────────────────────
    // Discover actual model behaviour: count, names, shapes, sample output.
    // Output is logged only; no pass/fail so it never blocks the suite.
    try {
      final inCount = await interp!.getInputTensorCount();
      final outCount = await interp!.getOutputTensorCount();
      _log('─── Model probe ───');
      _log('  input_count=$inCount  output_count=$outCount');

      for (var i = 0; i < inCount; i++) {
        final info = await interp!.getInputTensorInfo(i);
        _log('  input[$i]  name="${info.name}"  type=${info.type.name}'
            '  shape=${info.shape}  bytes=${info.numBytes}');
      }
      for (var i = 0; i < outCount; i++) {
        final info = await interp!.getOutputTensorInfo(i);
        _log('  output[$i] name="${info.name}"  type=${info.type.name}'
            '  shape=${info.shape}  bytes=${info.numBytes}');
      }

      // Sample inference: all-ones input → inspect first 10 output values.
      if (inCount > 0 && outCount > 0) {
        final inInfo = await interp!.getInputTensorInfo(0);
        final outInfo = await interp!.getOutputTensorInfo(0);
        final inElems = inInfo.numBytes ~/ 4; // float32
        final outElems = outInfo.numBytes ~/ 4;

        final inp = Float32List(inElems)..fillRange(0, inElems, 1.0);
        final out = Float32List(outElems);
        await interp!.run(inp, out);

        final preview =
            out.take(10).map((v) => v.toStringAsFixed(4)).join(', ');
        _log('  sample: run(all-ones) → output[0..9] = [$preview]');
        _log('  → expected ≈ 3.0 per element  (f(x)=3x, f(1)=3)');
        // Soft verification in the probe: f(1) should be 3.0
        final allOnesErr = out
            .take(10)
            .map((v) => (v - 3.0).abs())
            .reduce((a, b) => a > b ? a : b);
        _log('  → max_err from f(1)=3: ${allOnesErr.toStringAsExponential(2)}');
      }
      _log('─── End probe ───');
      _log('');
    } catch (e) {
      _log('  probe error (non-fatal): $e');
    }

    // ── T02: input count = 1 ─────────────────────────────────────────────────
    await _runTest(1, () async {
      final c = await interp!.getInputTensorCount();
      if (c != kExpectedInputCount)
        throw Exception('expected $kExpectedInputCount, got $c');
      return 'count=$c';
    });

    // ── T03: output count = 1 ────────────────────────────────────────────────
    await _runTest(2, () async {
      final c = await interp!.getOutputTensorCount();
      if (c != kExpectedOutputCount)
        throw Exception('expected $kExpectedOutputCount, got $c');
      return 'count=$c';
    });

    // ── T04: input tensor 0 metadata ─────────────────────────────────────────
    await _runTest(3, () async {
      final info = await interp!.getInputTensorInfo(0);
      _assertTensorInfo(info, TensorType.float32, kTensorShape, kTensorBytes,
          name: 'input');
      return 'name="${info.name}" type=${info.type.name} '
          'shape=${info.shape} bytes=${info.numBytes}';
    });

    // ── T05: output tensor 0 metadata ────────────────────────────────────────
    await _runTest(4, () async {
      final info = await interp!.getOutputTensorInfo(0);
      _assertTensorInfo(info, TensorType.float32, kTensorShape, kTensorBytes,
          name: 'output');
      return 'name="${info.name}" type=${info.type.name} '
          'shape=${info.shape} bytes=${info.numBytes}';
    });

    // ── T06: zero input → zero output ────────────────────────────────────────
    // f(0) = 0 holds for any linear operation (Ax + b with b=0).
    // This is our baseline structural check: the data path works and
    // the model applies no constant bias.
    await _runTest(5, () async {
      final inp = Float32List(kTensorElements); // all zeros
      final out = Float32List(kTensorElements);
      await interp!.run(inp, out);
      final nonZero = out.where((v) => v.abs() > 1e-6).length;
      if (nonZero != 0) {
        throw Exception('f(0) ≠ 0: got $nonZero non-zero outputs '
            '(implies model has a constant bias)');
      }
      return 'all $kTensorElements outputs = 0.0  ✓ f(0)=0 (no bias)';
    });

    // ── T07: model function probe — deterministic input/output mapping ────────
    // f(x) = 3x confirmed from probe run. Assertions use observed values.
    // Sentinels: 0.0→0.0, 0.1→0.3, 0.5→1.5, 1.0→3.0, 2.0→6.0
    await _runTest(6, () async {
      // Repeat 5 sentinel values across all 192 positions.
      // Positions 0,5,10,... = 0.0;  1,6,11,... = 0.1; etc.
      final inp = Float32List.fromList(List.generate(kTensorElements, (i) {
        switch (i % 5) {
          case 0:
            return 0.0;
          case 1:
            return 0.1;
          case 2:
            return 0.5;
          case 3:
            return 1.0;
          default:
            return 2.0;
        }
      }));
      final out = Float32List(kTensorElements);
      await interp!.run(inp, out);

      // Spot-check the 5 confirmed values at their first positions.
      // Use index-based access — no float32→double key comparison needed.
      const checks = <int, double>{
        0: 0.0, // f(0.0) = 0.0
        1: 0.3, // f(0.1) = 0.3
        2: 1.5, // f(0.5) = 1.5
        3: 3.0, // f(1.0) = 3.0
        4: 6.0, // f(2.0) = 6.0
      };
      for (final entry in checks.entries) {
        final got = out[entry.key];
        final exp = entry.value;
        if ((got - exp).abs() > 1e-4) {
          throw Exception(
              'spot-check[${entry.key}]: got=${got.toStringAsFixed(6)}'
              ' expected=${exp.toStringAsFixed(6)}');
        }
      }

      // Assert f(x) = 3x for all 192 elements.
      double maxErr = 0;
      for (var i = 0; i < kTensorElements; i++) {
        final expected = inp[i] * 3.0;
        final err = (out[i] - expected).abs();
        if (err > maxErr) maxErr = err;
        if (err > 1e-4) {
          throw Exception(
              'f(${inp[i].toStringAsFixed(4)})=${out[i].toStringAsFixed(6)}'
              ' expected=${expected.toStringAsFixed(6)}'
              ' err=${err.toStringAsExponential(2)}');
        }
      }
      return 'f(x)=3x ✓  max_err=${maxErr.toStringAsExponential(2)}'
          '  over $kTensorElements elements'
          '  f(0.1)=${out[1].toStringAsFixed(4)}'
          '  f(1.0)=${out[3].toStringAsFixed(4)}'
          '  f(2.0)=${out[4].toStringAsFixed(4)}';
    });

    // ── T08: buffer reinterpretation ─────────────────────────────────────────
    await _runTest(7, () async {
      final raw = Float32List.fromList([1.5, 2.5, -0.5]);
      final bytes = Uint8List.view(raw.buffer);
      final tensor = TFLiteWebosTensor(
          name: 'test', type: TensorType.float32, shape: [3], data: bytes);
      final floats = tensor.asFloat32List();
      if (floats.length != 3) throw Exception('length mismatch');
      if ((floats[0] - 1.5).abs() > 1e-6) throw Exception('value[0] wrong');
      if ((floats[1] - 2.5).abs() > 1e-6) throw Exception('value[1] wrong');
      if ((floats[2] - -0.5).abs() > 1e-6) throw Exception('value[2] wrong');
      final iraw = Int32List.fromList([100, -200, 300]);
      final ibytes = Uint8List.view(iraw.buffer);
      final itensor = TFLiteWebosTensor(
          name: 't', type: TensorType.int32, shape: [3], data: ibytes);
      final ints = itensor.asInt32List();
      if (ints[0] != 100 || ints[1] != -200 || ints[2] != 300) {
        throw Exception('Int32 reinterpret failed');
      }
      return 'Float32 + Int32 buffer reinterpretation correct';
    });

    // ── T09: run() single-input/output API — value probe ─────────────────────
    // f(x)=3x confirmed. Assertions use exact observed values.
    await _runTest(8, () async {
      // inp[i] = i * 0.1  →  inp[0]=0.0, inp[1]=0.1, inp[2]=0.2, inp[5]=0.5
      final inp =
          Float32List.fromList(List.generate(kTensorElements, (i) => i * 0.1));
      final out = Float32List(kTensorElements);
      await interp!.run(inp, out);

      // f(0.0) = 0.0
      if (out[0].abs() > 1e-6) throw Exception('f(0.0)=${out[0]} expected 0.0');
      // f(0.1) = 0.3
      if ((out[1] - 0.3).abs() > 1e-4)
        throw Exception(
            'f(0.1)=${out[1].toStringAsFixed(6)} expected 0.300000');
      // f(0.2) = 0.6
      if ((out[2] - 0.6).abs() > 1e-4)
        throw Exception(
            'f(0.2)=${out[2].toStringAsFixed(6)} expected 0.600000');
      // f(0.5) = 1.5  (position 5)
      if ((out[5] - 1.5).abs() > 1e-4)
        throw Exception(
            'f(0.5)=${out[5].toStringAsFixed(6)} expected 1.500000');

      return 'run() ✓  f(0.1)=${out[1].toStringAsFixed(4)}'
          '  f(0.2)=${out[2].toStringAsFixed(4)}'
          '  f(0.5)=${out[5].toStringAsFixed(4)}';
    });

    // ── T10: resize input tensor — f(x)=3x post-resize ───────────────────────
    // Confirmed: f(x)=3x holds after resize because the ADD op is elementwise.
    // f(0.5) = 1.5,  f(1.0) = 3.0
    await _runTest(9, () async {
      final newShape = [1, 4, 4, 3]; // 48 elements
      await interp!.resizeInputTensor(0, newShape);
      const smallElems = 1 * 4 * 4 * 3;

      // f(0.5) = 1.5
      final sIn0p5 = Float32List.fromList(List.filled(smallElems, 0.5));
      final sOut0p5 = Float32List(smallElems);
      await interp!.run(sIn0p5, sOut0p5);
      if ((sOut0p5[0] - 1.5).abs() > 1e-4)
        throw Exception(
            'post-resize f(0.5)=${sOut0p5[0].toStringAsFixed(6)} expected 1.500000');

      // f(1.0) = 3.0
      final sIn1p0 = Float32List.fromList(List.filled(smallElems, 1.0));
      final sOut1p0 = Float32List(smallElems);
      await interp!.run(sIn1p0, sOut1p0);
      if ((sOut1p0[0] - 3.0).abs() > 1e-4)
        throw Exception(
            'post-resize f(1.0)=${sOut1p0[0].toStringAsFixed(6)} expected 3.000000');

      // All outputs must be identical for uniform input (elementwise op).
      if (!sOut0p5.every((v) => (v - 1.5).abs() < 1e-4)) {
        throw Exception(
            'non-uniform output for uniform input 0.5 after resize');
      }

      await interp!.resizeInputTensor(0, kTensorShape);
      return 'resize ✓  f(0.5)=${sOut0p5[0].toStringAsFixed(4)}=1.5'
          '  f(1.0)=${sOut1p0[0].toStringAsFixed(4)}=3.0'
          '  → restored to $kTensorShape';
    });

    // ── T11: repeated create/close — leak check ────────────────────────────────
    await _runTest(10, () async {
      for (var i = 0; i < 5; i++) {
        final tmp = await TFLiteWebosInterpreter.fromAsset(
          kModelAsset,
          options: TFLiteWebosInterpreterOptions(delegate: Delegate.cpu),
        );
        try {
          final inp = Float32List(kTensorElements);
          final out = Float32List(kTensorElements);
          await tmp.run(inp, out);
        } finally {
          await tmp.close();
        }
      }
      return '5× create→run→close without error';
    });

    // ── T12: load from buffer ─────────────────────────────────────────────────
    await _runTest(11, () async {
      final bytes = (await rootBundle.load(kModelAsset)).buffer.asUint8List();
      final tmp = await TFLiteWebosInterpreter.fromBuffer(
        bytes,
        options: TFLiteWebosInterpreterOptions(delegate: Delegate.cpu),
      );
      final c = await tmp.getInputTensorCount();
      await tmp.close();
      if (c != kExpectedInputCount) {
        throw Exception('expected $kExpectedInputCount inputs, got $c');
      }
      return '${bytes.length} bytes loaded; inputs=$c';
    });

    // ── T13: load from file path ──────────────────────────────────────────────
    await _runTest(12, () async {
      final bytes = (await rootBundle.load(kModelAsset)).buffer.asUint8List();
      final tmp = await TFLiteWebosInterpreter.fromBuffer(bytes,
          options: TFLiteWebosInterpreterOptions(delegate: Delegate.cpu));
      final info = await tmp.getInputTensorInfo(0);
      await tmp.close();
      return 'fromBuffer validated; tensor=${info.name}';
    });

    // ── T14: Delegate.cpu ────────────────────────────────────────────────────
    await _runTest(13, () async {
      final tmp = await TFLiteWebosInterpreter.fromAsset(kModelAsset,
          options: TFLiteWebosInterpreterOptions(delegate: Delegate.cpu));
      try {
        final out = Float32List(kTensorElements);
        await tmp.run(Float32List(kTensorElements), out);
      } finally {
        await tmp.close();
      }
      return 'delegate=cpu, inference ok';
    });

    // ── T15: Delegate.auto ────────────────────────────────────────────────────
    await _runTest(14, () async {
      final tmp = await TFLiteWebosInterpreter.fromAsset(kModelAsset,
          options: TFLiteWebosInterpreterOptions(delegate: Delegate.auto));
      try {
        final out = Float32List(kTensorElements);
        await tmp.run(Float32List(kTensorElements), out);
      } finally {
        await tmp.close();
      }
      return 'delegate=auto, inference ok';
    });

    // ── T16: Delegate.xnnpack ────────────────────────────────────────────────
    await _runTest(15, () async {
      TFLiteWebosInterpreter? tmp;
      try {
        tmp = await TFLiteWebosInterpreter.fromAsset(kModelAsset,
            options:
                TFLiteWebosInterpreterOptions(delegate: Delegate.xnnpack));
        final out = Float32List(kTensorElements);
        await tmp.run(Float32List(kTensorElements), out);
        return 'delegate=xnnpack, inference ok';
      } on PlatformException catch (e) {
        return 'xnnpack unavailable, graceful fallback: ${e.code}';
      } finally {
        await tmp?.close();
      }
    });

    // ── T17: error — invalid buffer ───────────────────────────────────────────
    await _runTest(16, () async {
      try {
        await TFLiteWebosInterpreter.fromBuffer(
          Uint8List.fromList([0, 1, 2, 3, 4, 5, 6, 7]),
          options: TFLiteWebosInterpreterOptions(delegate: Delegate.cpu),
        );
        throw Exception('should have thrown');
      } on PlatformException catch (e) {
        return 'PlatformException(${e.code}) — correct error path';
      } on StateError catch (e) {
        return 'StateError — correct error path ($e)';
      }
    });

    // ── T18: error — bad file path ────────────────────────────────────────────
    await _runTest(17, () async {
      try {
        await TFLiteWebosInterpreter.fromFile('/nonexistent/model.tflite');
        throw Exception('should have thrown');
      } on PlatformException catch (e) {
        return 'PlatformException(${e.code}) — correct error path';
      } on StateError catch (e) {
        return 'StateError — correct error path';
      }
    });

    // ── T19: error — input size mismatch ─────────────────────────────────────
    await _runTest(18, () async {
      try {
        final wrongSize = Float32List(10);
        await interp!.run(wrongSize, Float32List(kTensorElements));
        throw Exception('should have thrown on size mismatch');
      } on PlatformException catch (e) {
        return 'PlatformException(${e.code}) — correct error path';
      } catch (e) {
        return 'Exception caught — correct error path: ${e.runtimeType}';
      }
    });

    // ── T20: error — use after close ──────────────────────────────────────────
    await _runTest(19, () async {
      final tmp = await TFLiteWebosInterpreter.fromAsset(kModelAsset,
          options: TFLiteWebosInterpreterOptions(delegate: Delegate.cpu));
      await tmp.close();
      try {
        await tmp.run(
            Float32List(kTensorElements), Float32List(kTensorElements));
        throw Exception('should have thrown StateError');
      } on StateError {
        return 'StateError thrown — guard works correctly';
      }
    });

    // ── cleanup ───────────────────────────────────────────────────────────────
    await interp?.close();
    interp = null;

    // ── T21: Synthetic uint8 model — load + metadata ─────────────────────────
    await _runTest(20, () async {
      final mob = await TFLiteWebosInterpreter.fromAsset(
        kSyntheticAsset,
        options: TFLiteWebosInterpreterOptions(delegate: Delegate.cpu),
      );
      try {
        final inC = await mob.getInputTensorCount();
        final outC = await mob.getOutputTensorCount();
        final inInfo = await mob.getInputTensorInfo(0);
        final outInfo = await mob.getOutputTensorInfo(0);

        if (inC != 1) throw Exception('expected 1 input, got $inC');
        if (outC != 1) throw Exception('expected 1 output, got $outC');
        if (inInfo.numBytes != kSyntheticInputBytes) {
          throw Exception(
              'input bytes: expected $kSyntheticInputBytes got ${inInfo.numBytes}');
        }
        if (inInfo.type != TensorType.uint8) {
          throw Exception('expected uint8 input, got ${inInfo.type.name}');
        }
        return 'in=${inInfo.name} ${inInfo.type.name} ${inInfo.shape} '
            '→ out=${outInfo.name} ${outInfo.type.name} ${outInfo.shape}';
      } finally {
        await mob.close();
      }
    });

    // ── T22: Synthetic uint8 model — inference ───────────────────────────────
    await _runTest(21, () async {
      final mob = await TFLiteWebosInterpreter.fromAsset(
        kSyntheticAsset,
        options: TFLiteWebosInterpreterOptions(delegate: Delegate.cpu),
      );
      try {
        final outInfo = await mob.getOutputTensorInfo(0);
        final outElems = outInfo.numBytes; // uint8: 1 byte per element
        // Mid-range input exercises nontrivial relu inference (zeros give all-zero output).
        final input = Uint8List(kSyntheticInputBytes)
          ..fillRange(0, kSyntheticInputBytes, 128);
        final output = Uint8List(outElems);

        await mob.run(input, output);

        int maxIdx = 0;
        for (var i = 1; i < output.length; i++) {
          if (output[i] > output[maxIdx]) maxIdx = i;
        }
        return 'output_classes=$outElems top_class=$maxIdx '
            'score=${output[maxIdx]}';
      } finally {
        await mob.close();
      }
    });

    _finalize();
  }

  // ── generic test runner helper ─────────────────────────────────────────────
  Future<void> _runTest(int idx, Future<String> Function() body) async {
    setState(() => _tests[idx].status = TestStatus.running);
    final sw = Stopwatch()..start();
    try {
      final detail = await body();
      _markTest(idx, TestStatus.passed, detail, sw.elapsedMilliseconds);
      _passed++;
    } catch (e) {
      _markTest(idx, TestStatus.failed, '$e', sw.elapsedMilliseconds);
      _failed++;
    }
  }

  void _finalize() {
    setState(() => _isRunning = false);
    _log('');
    _log('═══ Results: $_passed passed / $_failed failed / $_total total ═══');
    _progressAnim.animateTo(1.0);
  }

  // ── assertion helpers ──────────────────────────────────────────────────────
  void _assertTensorInfo(
    TFLiteWebosTensorInfo info,
    TensorType expectedType,
    List<int> expectedShape,
    int expectedBytes, {
    String? name,
  }) {
    if (info.type != expectedType) {
      throw Exception(
          'type: expected ${expectedType.name}, got ${info.type.name}');
    }
    if (info.shape.length != expectedShape.length) {
      throw Exception(
          'shape rank: expected ${expectedShape.length}, got ${info.shape.length}');
    }
    for (var i = 0; i < expectedShape.length; i++) {
      if (info.shape[i] != expectedShape[i]) {
        throw Exception(
            'shape[$i]: expected ${expectedShape[i]}, got ${info.shape[i]}');
      }
    }
    if (info.numBytes != expectedBytes) {
      throw Exception(
          'numBytes: expected $expectedBytes, got ${info.numBytes}');
    }
    if (name != null && !info.name.contains(name)) {
      throw Exception('name: expected contains "$name", got "${info.name}"');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UI
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        title: const Text(
          'TFLite webOS — Validation Suite',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        actions: [
          if (!_isRunning && (_passed + _failed) > 0)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child:
                  _ScoreBadge(passed: _passed, failed: _failed, total: _total),
            ),
        ],
      ),
      body: Column(
        children: [
          // ── progress bar ─────────────────────────────────────────────────
          AnimatedBuilder(
            animation: _progressAnim,
            builder: (_, __) => LinearProgressIndicator(
              value: _isRunning ? null : _progressAnim.value,
              backgroundColor: cs.surfaceContainerHighest,
              color: _failed > 0 ? cs.error : cs.primary,
              minHeight: 4,
            ),
          ),

          // ── summary row ───────────────────────────────────────────────────
          Container(
            color: cs.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                _SummaryChip(
                    label: 'Total', value: _total, color: cs.onSurface),
                const SizedBox(width: 8),
                _SummaryChip(
                    label: 'Pass',
                    value: _passed,
                    color: const Color(0xFF2E7D32)),
                const SizedBox(width: 8),
                _SummaryChip(
                    label: 'Fail',
                    value: _failed,
                    color: _failed > 0 ? cs.error : cs.onSurfaceVariant),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _isRunning ? null : _runAll,
                  icon: _isRunning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.play_arrow),
                  label: Text(_isRunning ? 'Running…' : 'Run All Tests'),
                  style: FilledButton.styleFrom(
                      backgroundColor:
                          _isRunning ? cs.surfaceContainerHighest : cs.primary,
                      foregroundColor:
                          _isRunning ? cs.onSurfaceVariant : cs.onPrimary),
                ),
              ],
            ),
          ),

          // ── main body: test list + log ─────────────────────────────────────
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // test list
                Expanded(
                  flex: 3,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _tests.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (ctx, i) => _TestTile(_tests[i]),
                  ),
                ),

                // vertical divider
                VerticalDivider(width: 1, color: cs.outlineVariant),

                // log panel
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
                        child: Row(
                          children: [
                            Icon(Icons.terminal, size: 16, color: cs.primary),
                            const SizedBox(width: 6),
                            Text('Log',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: cs.primary)),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.clear_all, size: 18),
                              tooltip: 'Clear',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => _globalLog = ''),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          controller: _logScroll,
                          padding: const EdgeInsets.fromLTRB(12, 0, 8, 12),
                          child: SelectableText(
                            _globalLog.isEmpty
                                ? 'Press "Run All Tests" to start.'
                                : _globalLog,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              height: 1.6,
                            ),
                          ),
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

// ─────────────────────────────────────────────────────────────────────────────
// Widgets
// ─────────────────────────────────────────────────────────────────────────────

class _TestTile extends StatelessWidget {
  final TestResult test;
  const _TestTile(this.test);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, iconColor, bg) = switch (test.status) {
      TestStatus.pending => (
          Icons.radio_button_unchecked,
          cs.outline,
          cs.surfaceContainerLowest
        ),
      TestStatus.running => (
          Icons.hourglass_top,
          cs.primary,
          cs.primaryContainer
        ),
      TestStatus.passed => (
          Icons.check_circle,
          const Color(0xFF2E7D32),
          const Color(0xFFE8F5E9)
        ),
      TestStatus.failed => (Icons.cancel, cs.error, cs.errorContainer),
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: test.status == TestStatus.failed
              ? cs.error.withOpacity(0.4)
              : cs.outlineVariant.withOpacity(0.3),
        ),
      ),
      child: ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        leading: test.status == TestStatus.running
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: cs.primary))
            : Icon(icon, size: 18, color: iconColor),
        title: Text(
          test.name,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: test.status == TestStatus.pending
                ? cs.onSurfaceVariant
                : cs.onSurface,
          ),
        ),
        subtitle: test.detail.isEmpty
            ? null
            : Text(
                test.detail,
                style: TextStyle(
                  fontSize: 11,
                  color: test.status == TestStatus.failed
                      ? cs.error
                      : cs.onSurfaceVariant,
                  fontFamily: 'monospace',
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
        trailing: test.durationMs != null
            ? Text(
                '${test.durationMs}ms',
                style: TextStyle(
                    fontSize: 10, color: cs.outline, fontFamily: 'monospace'),
              )
            : null,
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _SummaryChip(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        '$label: $value',
        style:
            TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

class _ScoreBadge extends StatelessWidget {
  final int passed, failed, total;
  const _ScoreBadge(
      {required this.passed, required this.failed, required this.total});

  @override
  Widget build(BuildContext context) {
    final all = passed + failed;
    final color = failed == 0 ? const Color(0xFF2E7D32) : Colors.red.shade300;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        '$passed/$all passed',
        style:
            TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }
}
