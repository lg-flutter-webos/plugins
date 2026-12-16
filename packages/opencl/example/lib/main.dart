// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// opencl_webos example — end-to-end OpenCL compute demo for webOS TV.
//
// Runs the full pipeline automatically on startup:
//   1. Get platforms           → shows platform name / vendor / version
//   2. Get devices             → shows device name / type / compute units
//   3. Create context          → creates cl_context + cl_command_queue
//   4. Compile vector_add kernel
//   5. Allocate 3 buffers (A, B, C) of 1024 floats each
//   6. Write A = [0..1023], B = [1024..1] (a[i]+b[i] == 1024 for all i)
//   7. Execute vector_add
//   8. Read C back, verify every element == 1024.0
//   9. Display PASS / FAIL with computed stats
//  10. Release all resources
//
// TV navigation: OK/Select or → triggers a re-run.  Back/Escape exits.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opencl_webos/opencl_webos.dart';

// ── Kernel source ─────────────────────────────────────────────────────────────

const _kKernelSource = r'''
__kernel void vector_add(
    __global const float* a,
    __global const float* b,
    __global       float* c,
    const          int    n)
{
  int i = get_global_id(0);
  if (i < n) c[i] = a[i] + b[i];
}
''';

// ── Demo constants ────────────────────────────────────────────────────────────

const _kN = 1024; // number of float elements
const _kExpected = 1024.0; // a[i] + b[i] for all i
const _kBufferSize = _kN * 4; // bytes (float32)

// ── Entry point ───────────────────────────────────────────────────────────────

void main() {
  runApp(const OpenCLExampleApp());
}

// ── App ───────────────────────────────────────────────────────────────────────

class OpenCLExampleApp extends StatelessWidget {
  const OpenCLExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'opencl_webos example',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0A0F),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00E5FF),
          brightness: Brightness.dark,
        ),
      ),
      home: const _DemoScreen(),
    );
  }
}

// ── Demo screen ───────────────────────────────────────────────────────────────

class _DemoScreen extends StatefulWidget {
  const _DemoScreen();
  @override
  State<_DemoScreen> createState() => _DemoScreenState();
}

// Log entry severity
enum _Severity { info, success, warning, error }

class _LogEntry {
  final _Severity sev;
  final String msg;
  const _LogEntry(this.sev, this.msg);
}

class _DemoScreenState extends State<_DemoScreen> {
  final List<_LogEntry> _log = [];
  bool _running = false;

  // Summary fields populated after a run.
  String? _platformName;
  String? _deviceName;
  String? _deviceType;
  int? _computeUnits;
  String? _clVersion;
  String? _buildLog;
  bool? _verified;
  String? _verifyDetail;
  Duration? _elapsed;

  @override
  void initState() {
    super.initState();
    // Run immediately when the app starts.
    WidgetsBinding.instance.addPostFrameCallback((_) => _runPipeline());
  }

  // ── Logging helpers ─────────────────────────────────────────────────────────

  void _info(String msg) {
    setState(() => _log.add(_LogEntry(_Severity.info, msg)));
  }

  void _ok(String msg) {
    setState(() => _log.add(_LogEntry(_Severity.success, msg)));
  }

  void _warn(String msg) {
    setState(() => _log.add(_LogEntry(_Severity.warning, msg)));
  }

  void _err(String msg) {
    setState(() => _log.add(_LogEntry(_Severity.error, msg)));
  }

  // ── Full pipeline ───────────────────────────────────────────────────────────

  Future<void> _runPipeline() async {
    if (_running) return;
    setState(() {
      _running = true;
      _log.clear();
      _platformName = null;
      _deviceName = null;
      _deviceType = null;
      _computeUnits = null;
      _clVersion = null;
      _buildLog = null;
      _verified = null;
      _verifyDetail = null;
      _elapsed = null;
    });

    final sw = Stopwatch()..start();

    OpenCLContext? ctx;
    OpenCLProgram? prog;
    OpenCLKernel? kernel;
    OpenCLBuffer? bufA;
    OpenCLBuffer? bufB;
    OpenCLBuffer? bufC;

    try {
      // ── Phase 1: platform discovery ────────────────────────────────────────
      _info('getPlatformVersion …');
      final kv = await OpenCL.getPlatformVersion();
      _ok('Kernel: $kv');

      _info('getPlatforms …');
      final platforms = await OpenCL.getPlatforms();
      if (platforms.isEmpty) {
        _err('No OpenCL platforms found. '
            'Check /etc/OpenCL/vendors/ on device.');
        return;
      }
      _ok('Found ${platforms.length} platform(s)');

      final plat = platforms.first;
      _platformName = '${plat.name}  (${plat.vendor})';
      _ok('Platform : ${plat.name}');
      _ok('Vendor   : ${plat.vendor}');
      _ok('Version  : ${plat.version}');
      _ok('Profile  : ${plat.profile}');

      // ── Phase 1: device discovery ──────────────────────────────────────────
      _info('getDevices(GPU) …');
      final devices = await OpenCL.getDevices(plat, deviceType: 'GPU');
      if (devices.isEmpty) {
        _warn('No GPU devices found, falling back to ALL …');
        final all = await OpenCL.getDevices(plat);
        if (all.isEmpty) {
          _err('No OpenCL devices found at all.');
          return;
        }
        _warn('Using first available device: ${all.first.name}');
        // fall through with all.first as our device
        final dev = all.first;
        _deviceName = dev.name;
        _deviceType = dev.deviceType;
        _computeUnits = dev.computeUnits;
        _clVersion = dev.version;
        _ok('Device: ${dev.name}  [${dev.deviceType}]');
        _ok('  Compute units : ${dev.computeUnits}');
        _ok('  Max WG size   : ${dev.maxWorkGroupSize}');
        _ok('  Global mem    : ${(dev.globalMemBytes / (1024 * 1024)).toStringAsFixed(0)} MB');
        _ok('  Clock         : ${dev.maxClockMhz} MHz');
        _ok('  Driver        : ${dev.driverVersion}');

        await _runCompute(
            dev,
            sw,
            (c) => ctx = c,
            (p) => prog = p,
            (k) => kernel = k,
            (a) => bufA = a,
            (b) => bufB = b,
            (c) => bufC = c);
      } else {
        final dev = devices.first;
        _deviceName = dev.name;
        _deviceType = dev.deviceType;
        _computeUnits = dev.computeUnits;
        _clVersion = dev.version;
        _ok('Device: ${dev.name}  [${dev.deviceType}]');
        _ok('  Compute units : ${dev.computeUnits}');
        _ok('  Max WG size   : ${dev.maxWorkGroupSize}');
        _ok('  Global mem    : ${(dev.globalMemBytes / (1024 * 1024)).toStringAsFixed(0)} MB');
        _ok('  Clock         : ${dev.maxClockMhz} MHz');
        _ok('  Driver        : ${dev.driverVersion}');

        await _runCompute(
            dev,
            sw,
            (c) => ctx = c,
            (p) => prog = p,
            (k) => kernel = k,
            (a) => bufA = a,
            (b) => bufB = b,
            (c) => bufC = c);
      }
    } on PlatformException catch (e) {
      _err('PlatformException ${e.code}: ${e.message}');
      setState(() => _verified = false);
    } catch (e, st) {
      _err('Unexpected error: $e');
      _err(st.toString().split('\n').take(4).join('\n'));
      setState(() => _verified = false);
    } finally {
      // Always release — even on partial failure, release what was allocated.
      try {
        await bufA?.release();
      } catch (_) {}
      try {
        await bufB?.release();
      } catch (_) {}
      try {
        await bufC?.release();
      } catch (_) {}
      try {
        await kernel?.release();
      } catch (_) {}
      try {
        await prog?.release();
      } catch (_) {}
      try {
        await ctx?.release();
      } catch (_) {}
      sw.stop();
      setState(() {
        _elapsed = sw.elapsed;
        _running = false;
      });
      _ok('Total elapsed: ${sw.elapsed.inMilliseconds} ms');
    }
  }

  Future<void> _runCompute(
    OpenCLDevice dev,
    Stopwatch sw,
    void Function(OpenCLContext) setCtx,
    void Function(OpenCLProgram) setProg,
    void Function(OpenCLKernel) setKernel,
    void Function(OpenCLBuffer) setBufA,
    void Function(OpenCLBuffer) setBufB,
    void Function(OpenCLBuffer) setBufC,
  ) async {
    // ── Phase 2: context ───────────────────────────────────────────────────
    _info('createContext …');
    final ctx = await OpenCL.createContext(dev);
    setCtx(ctx);
    _ok('Context created: ${ctx.contextId}');

    // ── Phase 3: program compilation ──────────────────────────────────────
    _info('buildProgram(vector_add) …');
    final result = await ctx.buildProgram(
      _kKernelSource,
      buildOptions: '-cl-fast-relaxed-math',
    );
    final buildLogTrimmed = result.buildLog.trim();
    setState(() => _buildLog =
        buildLogTrimmed.isEmpty ? '(empty — no warnings)' : buildLogTrimmed);

    if (!result.success) {
      _err('Build FAILED:\n${result.buildLog}');
      setState(() => _verified = false);
      return;
    }
    _ok('Build succeeded');
    if (buildLogTrimmed.isNotEmpty) _warn('Build log: $buildLogTrimmed');

    final prog = result.programOrThrow;
    setProg(prog);

    // ── Phase 4: kernel ────────────────────────────────────────────────────
    _info('createKernel(vector_add) …');
    final kernel = await prog.createKernel('vector_add');
    setKernel(kernel);
    _ok('Kernel created: ${kernel.kernelId}');

    // ── Phase 5: buffers ───────────────────────────────────────────────────
    _info('createBuffer ×3 (${_kN} floats each) …');
    final bufA = await ctx.createBuffer(sizeBytes: _kBufferSize);
    setBufA(bufA);
    final bufB = await ctx.createBuffer(sizeBytes: _kBufferSize);
    setBufB(bufB);
    final bufC = await ctx.createBuffer(sizeBytes: _kBufferSize);
    setBufC(bufC);
    _ok('Buffers A/B/C created');

    // a[i] = i,        so a[i] ∈ [0, 1023]
    // b[i] = 1024 - i, so b[i] ∈ [1, 1024]
    // expected: c[i] = 1024.0 for all i
    final dataA = List<double>.generate(_kN, (i) => i.toDouble());
    final dataB = List<double>.generate(_kN, (i) => (_kN - i).toDouble());

    _info('writeBuffer A …');
    await bufA.write(dataA);
    _info('writeBuffer B …');
    await bufB.write(dataB);
    _ok('Input data uploaded');

    // ── Phase 4: execute ───────────────────────────────────────────────────
    _info('executeKernel(globalWorkSize=$_kN) …');
    await kernel.execute(
      globalWorkSize: _kN,
      args: [
        OpenCLArg.buffer(bufA),
        OpenCLArg.buffer(bufB),
        OpenCLArg.buffer(bufC),
        OpenCLArg.int32(_kN),
      ],
    );
    _ok('Kernel executed (clFinish returned)');

    // ── Phase 5: read-back + verify ─────────────────────────────────────
    _info('readBuffer C (${_kN} floats) …');
    final dataC = await bufC.read(count: _kN);
    _ok('Read-back complete (${dataC.length} elements)');

    // Verify all outputs equal _kExpected.
    int errors = 0;
    double maxErr = 0.0;
    for (int i = 0; i < dataC.length; i++) {
      final err = (dataC[i] - _kExpected).abs();
      if (err > 1e-4) errors++;
      if (err > maxErr) maxErr = err;
    }

    final pass = errors == 0 && dataC.length == _kN;
    setState(() {
      _verified = pass;
      _verifyDetail = pass
          ? 'All $_kN elements == $_kExpected  (max error: '
              '${maxErr.toStringAsExponential(2)})'
          : '$errors / ${dataC.length} elements wrong, '
              'max error: ${maxErr.toStringAsFixed(4)}\n'
              'First 4: ${dataC.take(4).map((v) => v.toStringAsFixed(1)).join(", ")}';
    });
    if (pass) {
      _ok('VERIFIED ✓ — all $_kN results == $_kExpected');
    } else {
      _err('VERIFICATION FAILED — $errors errors, max err = $maxErr');
    }
  }

  // ── Keyboard handling ────────────────────────────────────────────────────────

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final lk = event.logicalKey;
    if (lk == LogicalKeyboardKey.select ||
        lk == LogicalKeyboardKey.enter ||
        lk == LogicalKeyboardKey.arrowRight ||
        lk == LogicalKeyboardKey.gameButtonA) {
      _runPipeline();
      return KeyEventResult.handled;
    }
    if (lk == LogicalKeyboardKey.escape ||
        lk == LogicalKeyboardKey.browserBack ||
        lk == LogicalKeyboardKey.goBack) {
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
        body: Padding(
          padding: const EdgeInsets.all(48),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Left panel: summary card ──────────────────────────────
              SizedBox(
                width: 580,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionHeader('opencl_webos demo'),
                    const SizedBox(height: 24),
                    _InfoCard(children: [
                      _InfoRow(
                          'Platform', _platformName ?? (_running ? '…' : '—')),
                      _InfoRow('Device', _deviceName ?? (_running ? '…' : '—')),
                      _InfoRow('Type', _deviceType ?? (_running ? '…' : '—')),
                      _InfoRow(
                          'CL Version', _clVersion ?? (_running ? '…' : '—')),
                      _InfoRow(
                          'Compute units',
                          _computeUnits != null
                              ? '$_computeUnits'
                              : (_running ? '…' : '—')),
                    ]),
                    const SizedBox(height: 24),
                    _InfoCard(children: [
                      _InfoRow('Vector N', '$_kN floats'),
                      _InfoRow('Expected', '$_kExpected per element'),
                      _InfoRow('Buffer size', '${_kBufferSize} B × 3'),
                    ]),
                    const SizedBox(height: 24),
                    _ResultBadge(
                      running: _running,
                      verified: _verified,
                      detail: _verifyDetail,
                    ),
                    if (_elapsed != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Total: ${_elapsed!.inMilliseconds} ms',
                        style: const TextStyle(
                            color: Color(0xFF9E9E9E), fontSize: 20),
                      ),
                    ],
                    const Spacer(),
                    const Text(
                      'OK / → to re-run   •   Back to exit',
                      style: TextStyle(color: Color(0xFF616161), fontSize: 18),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 48),

              // ── Right panel: live log ────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionHeader('Pipeline log'),
                    const SizedBox(height: 16),
                    Expanded(
                      child: _LogPanel(entries: _log),
                    ),
                    if (_buildLog != null) ...[
                      const SizedBox(height: 16),
                      _SectionHeader('Build log'),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A2E),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _buildLog!,
                          style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 16,
                              color: Color(0xFFB0BEC5)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── UI components ─────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Text(
        title,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w600,
          color: Color(0xFF00E5FF),
          letterSpacing: 0.5,
        ),
      );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF12121E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF2A2A3F), width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 160,
              child: Text(
                label,
                style: const TextStyle(color: Color(0xFF78909C), fontSize: 18),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(color: Color(0xFFECEFF1), fontSize: 18),
              ),
            ),
          ],
        ),
      );
}

class _ResultBadge extends StatelessWidget {
  const _ResultBadge({
    required this.running,
    required this.verified,
    required this.detail,
  });
  final bool running;
  final bool? verified;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    if (running) {
      return const Row(children: [
        SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: Color(0xFF00E5FF),
          ),
        ),
        SizedBox(width: 16),
        Text('Running …',
            style: TextStyle(fontSize: 22, color: Color(0xFF00E5FF))),
      ]);
    }
    if (verified == null) {
      return const SizedBox.shrink();
    }
    final ok = verified!;
    final color = ok ? const Color(0xFF00E676) : const Color(0xFFFF5252);
    final icon = ok ? '✓ PASS' : '✗ FAIL';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(icon,
            style: TextStyle(
                fontSize: 32, fontWeight: FontWeight.bold, color: color)),
        if (detail != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(detail!,
                style: const TextStyle(fontSize: 18, color: Color(0xFFB0BEC5))),
          ),
      ],
    );
  }
}

class _LogPanel extends StatefulWidget {
  const _LogPanel({required this.entries});
  final List<_LogEntry> entries;

  @override
  State<_LogPanel> createState() => _LogPanelState();
}

class _LogPanelState extends State<_LogPanel> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(_LogPanel old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E1E2F), width: 1),
      ),
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.all(12),
        itemCount: widget.entries.length,
        itemBuilder: (_, i) {
          final e = widget.entries[i];
          final color = switch (e.sev) {
            _Severity.success => const Color(0xFF00E676),
            _Severity.warning => const Color(0xFFFFD740),
            _Severity.error => const Color(0xFFFF5252),
            _Severity.info => const Color(0xFFB0BEC5),
          };
          final prefix = switch (e.sev) {
            _Severity.success => '✓ ',
            _Severity.warning => '! ',
            _Severity.error => '✗ ',
            _Severity.info => '  ',
          };
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '$prefix${e.msg}',
              style: TextStyle(
                  fontFamily: 'monospace', fontSize: 16, color: color),
            ),
          );
        },
      ),
    );
  }
}
