// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

// flutter_onnxruntime_webos example — TV-optimised ONNX inference demo.
// Two-panel 1920×1080 UI: left = status/controls, right = inference results.
// Press OK or → to run inference; Back/Escape to exit.

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime_webos/flutter_onnxruntime_webos.dart';
import 'package:path_provider/path_provider.dart';

// ── Entry point ───────────────────────────────────────────────────────────────

void main() {
  runApp(const OnnxruntimeWebOSApp());
}

// ── App ───────────────────────────────────────────────────────────────────────

class OnnxruntimeWebOSApp extends StatelessWidget {
  const OnnxruntimeWebOSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ONNX Runtime webOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D0D0D),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00C853),
          brightness: Brightness.dark,
        ),
      ),
      home: const OnnxDemoScreen(),
    );
  }
}

// ── Demo state ────────────────────────────────────────────────────────────────

enum _DemoState { idle, loading, ready, running, error }

class _InferenceResult {
  final int elapsedMs;
  final List<double> firstValues;
  final List<int> outputShape;
  final String outputType;
  _InferenceResult({
    required this.elapsedMs,
    required this.firstValues,
    required this.outputShape,
    required this.outputType,
  });
}

// ── Main screen ───────────────────────────────────────────────────────────────

class OnnxDemoScreen extends StatefulWidget {
  const OnnxDemoScreen({super.key});

  @override
  State<OnnxDemoScreen> createState() => _OnnxDemoScreenState();
}

class _OnnxDemoScreenState extends State<OnnxDemoScreen> {
  // webOS TV firmware ORT (v1.15.0) is a stripped AI-framework build that
  // does NOT include the ONNX protobuf parser — .onnx files are not supported.
  // Use .ort format instead (pre-converted flat-buffer format supported by all ORT builds).
  static const _kModelAsset = 'assets/model.ort';
  final _ort = OnnxRuntime();

  _DemoState _state = _DemoState.idle;
  String _errorMessage = '';

  // Session info
  OrtSession? _session;
  List<String> _providers = [];
  List<Map<String, dynamic>> _inputInfo = [];
  List<Map<String, dynamic>> _outputInfo = [];

  // Inference results
  _InferenceResult? _result;
  int _runCount = 0;

  @override
  void initState() {
    super.initState();
    _initialise();
  }

  @override
  void dispose() {
    _session?.close();
    super.dispose();
  }

  // ── Init ─────────────────────────────────────────────────────────────────

  Future<void> _initialise() async {
    setState(() => _state = _DemoState.loading);
    try {
      // 1. Available providers
      _providers = (await _ort.getAvailableProviders())
          .map((p) => p.toString().split('.').last)
          .toList();

      // 2. Log the bundled asset bytes
      final assetData = await rootBundle.load(_kModelAsset);
      final assetBytes = assetData.buffer
          .asUint8List(assetData.offsetInBytes, assetData.lengthInBytes);

      // 3. Delete stale cache
      try {
        final dir = await getTemporaryDirectory();
        final cached = File('${dir.path}${Platform.pathSeparator}model.ort');
        if (await cached.exists()) {
          await cached.delete();
        } else {}
      } catch (e) {}

      // 4. Create session (.onnx only — .ort fallback disabled until a valid
      //    ORT 1.15.x model.ort is placed in assets).
      try {
        _session = await _ort.createSessionFromAsset(_kModelAsset);
      } on PlatformException catch (e) {
        _errorMessage = 'Session unavailable (${e.code}): ${e.message}';
      } catch (e) {
        _errorMessage = 'Session creation failed: $e';
      }

      // 5. Session info (input/output names, metadata)
      if (_session != null) {
        try {
          _inputInfo = await _session!.getInputInfo();
          _outputInfo = await _session!.getOutputInfo();
        } catch (e) {}
        try {
          final meta = await _session!.getMetadata();
        } catch (e) {}
      } else {}

      // 6. Test OrtValue API
      try {
        final testTensor = await OrtValue.fromList(
            Float32List.fromList([1.0, 2.0, 3.0, 4.0]), [1, 4]);
        final retrieved = await testTensor.asFlattenedList();
        await testTensor.dispose();
      } catch (e) {}

      setState(() => _state = _DemoState.ready);
    } catch (e) {
      setState(() {
        _state = _DemoState.error;
        _errorMessage = e.toString();
      });
    }
  }

  // ── Inference ─────────────────────────────────────────────────────────────

  Future<void> _runInference() async {
    if (_state == _DemoState.running) return;
    setState(() => _state = _DemoState.running);

    OrtValue? input;
    try {
      // No session — demonstrate OrtValue API (create, retrieve, dispose).
      if (_session == null) {
        final data = Float32List.fromList([1.0, 2.0, 3.0, 4.0]);
        final tensor = await OrtValue.fromList(data, [1, 4]);
        final retrieved = await tensor.asFlattenedList();
        await tensor.dispose();
        _runCount++;
        setState(() {
          _state = _DemoState.ready;
          _result = _InferenceResult(
            elapsedMs: 0,
            firstValues:
                retrieved.take(4).map((v) => (v as num).toDouble()).toList(),
            outputShape: [1, 4],
            outputType: 'float32',
          );
        });
        return;
      }
      // Build input tensor from first input's shape; replace dynamic dims with 1.
      final inputMeta =
          _inputInfo.isNotEmpty ? _inputInfo.first : <String, dynamic>{};
      final rawShape = (inputMeta['shape'] as List?)?.cast<int>() ?? [1, 4];
      final shape = rawShape.map((d) => d < 0 ? 1 : d).toList();
      final count = shape.fold(1, (a, b) => a * b);
      final rng = Random();

      final data = Float32List.fromList(
          List.generate(count, (_) => rng.nextDouble() * 2.0 - 1.0));

      input = await OrtValue.fromList(data, shape);

      final inputName = _session!.inputNames.first;
      final sw = Stopwatch()..start();
      final outputs = await _session!.run({inputName: input});
      sw.stop();

      final outValue = outputs.values.first;
      final flatData = await outValue.asFlattenedList();
      final first8 =
          flatData.take(8).map((v) => (v as num).toDouble()).toList();
      final outShape = outValue.shape;
      final outType = outValue.dataType.toString().split('.').last;

      // Dispose output tensors before any further processing.
      for (final ov in outputs.values) await ov.dispose();

      _runCount++;

      setState(() {
        _state = _DemoState.ready;
        _result = _InferenceResult(
          elapsedMs: sw.elapsedMilliseconds,
          firstValues: first8,
          outputShape: outShape.map((d) => d).toList(),
          outputType: outType,
        );
      });
    } catch (e) {
      final msg = e.toString();
      // Firmware ORT 1.15.0 is an AI-BSP build without standard CPU op kernels.
      // "Could not find an implementation" means the model uses an unsupported op.
      final isFirmwareLimit = msg.contains('Could not find an implementation');
      setState(() {
        _state = _DemoState.ready;
        _errorMessage = isFirmwareLimit
            ? 'Firmware ORT lacks this op kernel:\n$msg\n\n'
                'Supply a model targeting the AI-BSP execution provider, or '
                'use flutter_tflite_webos for general CPU inference.'
            : msg;
      });
    } finally {
      await input?.dispose();
    }
  }

  // ── D-pad ─────────────────────────────────────────────────────────────────

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.select:
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.gameButtonA:
        _runInference();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        _runInference();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
      case LogicalKeyboardKey.goBack:
        exit(0);
    }
    return KeyEventResult.ignored;
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        body: Row(
          children: [
            _StatusPanel(
              state: _state,
              providers: _providers,
              inputInfo: _inputInfo,
              outputInfo: _outputInfo,
              runCount: _runCount,
              errorMsg: _errorMessage,
              onRunPress: _runInference,
            ),
            const VerticalDivider(width: 1, color: Color(0xFF2A2A2A)),
            Expanded(
              child: _ResultsPanel(
                state: _state,
                result: _result,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Left panel ────────────────────────────────────────────────────────────────

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.state,
    required this.providers,
    required this.inputInfo,
    required this.outputInfo,
    required this.runCount,
    required this.errorMsg,
    required this.onRunPress,
  });

  final _DemoState state;
  final List<String> providers;
  final List<Map<String, dynamic>> inputInfo;
  final List<Map<String, dynamic>> outputInfo;
  final int runCount;
  final String errorMsg;
  final VoidCallback onRunPress;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 340,
      color: const Color(0xFF111111),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          const Text(
            'ONNX Runtime',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: Color(0xFF00C853),
              letterSpacing: 1.1,
            ),
          ),
          const Text(
            'webOS Inference Demo',
            style: TextStyle(fontSize: 13, color: Colors.white54),
          ),
          const SizedBox(height: 32),

          // Status
          _SectionLabel('Status'),
          const SizedBox(height: 8),
          _StatusBadge(state: state),
          const SizedBox(height: 28),

          // Providers
          _SectionLabel('Execution Providers'),
          const SizedBox(height: 8),
          if (providers.isEmpty)
            const Text('—',
                style: TextStyle(color: Colors.white38, fontSize: 13))
          else
            ...providers.map((p) => _InfoChip(label: p)),
          const SizedBox(height: 28),

          // Model info
          if (inputInfo.isNotEmpty) ...[
            _SectionLabel('Model Inputs'),
            const SizedBox(height: 8),
            for (final i in inputInfo) _TensorInfoRow(info: i),
            const SizedBox(height: 20),
          ],
          if (outputInfo.isNotEmpty) ...[
            _SectionLabel('Model Outputs'),
            const SizedBox(height: 8),
            for (final o in outputInfo) _TensorInfoRow(info: o),
            const SizedBox(height: 28),
          ],

          // Run count
          if (runCount > 0) ...[
            _SectionLabel('Runs Completed'),
            const SizedBox(height: 6),
            Text(
              '$runCount',
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 28),
          ],

          const Spacer(),

          // Run button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: (state == _DemoState.ready) ? onRunPress : null,
              icon: const Icon(Icons.play_arrow, size: 20),
              label: const Text('Run Inference'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00C853),
                foregroundColor: Colors.black,
                disabledBackgroundColor: const Color(0xFF2A2A2A),
                disabledForegroundColor: Colors.white24,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Press OK or → to run',
            style: TextStyle(fontSize: 11, color: Colors.white38),
            textAlign: TextAlign.center,
          ),

          // Error / firmware notice
          if (errorMsg.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: errorMsg.contains('firmware')
                    ? const Color(0xFF1A1200)
                    : const Color(0xFF3A0000),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: errorMsg.contains('firmware')
                      ? Colors.orange.withOpacity(0.4)
                      : Colors.red.withOpacity(0.4),
                ),
              ),
              child: Text(
                errorMsg,
                style: TextStyle(
                  color: errorMsg.contains('firmware')
                      ? Colors.orangeAccent
                      : Colors.redAccent,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Right panel ───────────────────────────────────────────────────────────────

class _ResultsPanel extends StatelessWidget {
  const _ResultsPanel({required this.state, required this.result});

  final _DemoState state;
  final _InferenceResult? result;

  @override
  Widget build(BuildContext context) {
    if (state == _DemoState.idle || state == _DemoState.loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Color(0xFF00C853)),
            SizedBox(height: 20),
            Text('Loading model…',
                style: TextStyle(color: Colors.white54, fontSize: 16)),
          ],
        ),
      );
    }
    if (state == _DemoState.running) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Color(0xFF00C853)),
            SizedBox(height: 20),
            Text('Running inference…',
                style: TextStyle(color: Colors.white54, fontSize: 16)),
          ],
        ),
      );
    }
    if (result == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_circle_outline, size: 72, color: Colors.white12),
            const SizedBox(height: 20),
            const Text(
              'Press OK or → to run inference',
              style: TextStyle(color: Colors.white38, fontSize: 18),
            ),
          ],
        ),
      );
    }

    final r = result!;
    return Padding(
      padding: const EdgeInsets.all(48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timing badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF00C853).withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: const Color(0xFF00C853).withOpacity(0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(r.elapsedMs > 0 ? Icons.timer : Icons.memory,
                    color: const Color(0xFF00C853), size: 22),
                const SizedBox(width: 10),
                Text(
                  r.elapsedMs > 0 ? '${r.elapsedMs} ms' : 'Tensor API demo',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF00C853),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),

          // Output metadata
          _SectionLabel('Output Tensor'),
          const SizedBox(height: 12),
          _InfoRow(label: 'Type', value: r.outputType),
          const SizedBox(height: 4),
          _InfoRow(label: 'Shape', value: '[${r.outputShape.join(', ')}]'),
          const SizedBox(height: 40),

          // First 8 values
          _SectionLabel('Output Values (first ${r.firstValues.length})'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              for (int i = 0; i < r.firstValues.length; i++)
                _ValueChip(
                  index: i,
                  value: r.firstValues[i],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Small reusable widgets ────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: Color(0xFF00C853),
        letterSpacing: 1.4,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(label,
              style: const TextStyle(fontSize: 13, color: Colors.white38)),
        ),
        Expanded(
          child: Text(value,
              style: const TextStyle(fontSize: 13, color: Colors.white70),
              overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.state});
  final _DemoState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      _DemoState.idle => ('Idle', Colors.white38),
      _DemoState.loading => ('Loading…', Colors.orange),
      _DemoState.ready => ('Ready', const Color(0xFF00C853)),
      _DemoState.running => ('Running…', Colors.blue),
      _DemoState.error => ('Error', Colors.redAccent),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 13, fontWeight: FontWeight.w600)),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2A1A),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFF00C853).withOpacity(0.3)),
        ),
        child: Text(label,
            style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF00C853),
                fontFamily: 'monospace')),
      ),
    );
  }
}

class _TensorInfoRow extends StatelessWidget {
  const _TensorInfoRow({required this.info});
  final Map<String, dynamic> info;

  @override
  Widget build(BuildContext context) {
    final name = info['name'] as String? ?? '?';
    final type = info['type'] as String? ?? '?';
    final shape = (info['shape'] as List?)?.join('×') ?? '?';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
              child: Text(name,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                  overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Text('$type [$shape]',
              style: const TextStyle(fontSize: 11, color: Colors.white38)),
        ],
      ),
    );
  }
}

class _ValueChip extends StatelessWidget {
  const _ValueChip({required this.index, required this.value});
  final int index;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'out[$index]',
            style: const TextStyle(
                fontSize: 11, color: Colors.white38, fontFamily: 'monospace'),
          ),
          const SizedBox(height: 4),
          Text(
            value.toStringAsFixed(6),
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.white,
                fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }
}
