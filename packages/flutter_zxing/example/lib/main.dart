// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// flutter_zxing_webos example — 1920×1080 TV-optimised validation UI.
// Left panel: controls (encode/decode options).
// Right panel: live barcode image + test results.
//
// Monitor: tail -F /var/log/messages | grep -E 'ZX_TEST|ZX_ENV|ZX_LOADER|ZX_FFI|ZX_API'

import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_zxing_webos/flutter_zxing_webos.dart';
import 'package:image/image.dart' as img;

void main() {
  runApp(const ZxingWebosApp());
}

// ── Palette ───────────────────────────────────────────────────────────────────
const _kBg = Color(0xFF0D0D1A);
const _kCard = Color(0xFF16213E);
const _kSurface = Color(0xFF1A1A2E);
const _kAccent = Color(0xFF7C4DFF); // purple
const _kGreen = Color(0xFF4CAF50);
const _kRed = Color(0xFFE53935);
const _kTextP = Color(0xFFE8EAF6);
const _kTextS = Color(0xFF9FA8DA);
const _kDivider = Color(0xFF283593);

// ── App ───────────────────────────────────────────────────────────────────────
class ZxingWebosApp extends StatelessWidget {
  const ZxingWebosApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'flutter_zxing webOS',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: _kBg,
          colorScheme:
              const ColorScheme.dark(primary: _kAccent, surface: _kSurface),
        ),
        home: const _HomePage(),
      );
}

// ── Home page: two-panel layout ───────────────────────────────────────────────
class _HomePage extends StatefulWidget {
  const _HomePage();
  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          // Subtle grid background
          CustomPaint(
              size: MediaQuery.of(context).size, painter: _GridPainter()),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
            child: Column(children: [
              _Header(tabs: _tabs),
              const SizedBox(height: 20),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: const [_GeneratePanel(), _ValidatePanel()],
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  const _Header({required this.tabs});
  final TabController tabs;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _kAccent.withAlpha(30),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.qr_code_scanner, color: _kAccent, size: 32),
      ),
      const SizedBox(width: 16),
      const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('flutter_zxing',
            style: TextStyle(
                color: _kTextP,
                fontSize: 24,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5)),
        Text('webOS Barcode Library',
            style: TextStyle(color: _kTextS, fontSize: 13)),
      ]),
      const SizedBox(width: 40),
      _TabBtn(
          label: 'Generate',
          icon: Icons.qr_code_2,
          selected: tabs.index == 0,
          onTap: () => tabs.animateTo(0)),
      const SizedBox(width: 12),
      _TabBtn(
          label: 'Validate All',
          icon: Icons.science,
          selected: tabs.index == 1,
          onTap: () => tabs.animateTo(1)),
    ]);
  }
}

class _TabBtn extends StatelessWidget {
  const _TabBtn(
      {required this.label,
      required this.icon,
      required this.selected,
      required this.onTap});
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? _kAccent : _kCard,
          borderRadius: BorderRadius.circular(10),
          border:
              Border.all(color: selected ? _kAccent : _kDivider, width: 1.5),
        ),
        child: Row(children: [
          Icon(icon, color: selected ? Colors.white : _kTextS, size: 18),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(
                  color: selected ? Colors.white : _kTextS,
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
        ]),
      ),
    );
  }
}

// ── Generate Panel ────────────────────────────────────────────────────────────
class _GeneratePanel extends StatefulWidget {
  const _GeneratePanel();
  @override
  State<_GeneratePanel> createState() => _GeneratePanelState();
}

class _GeneratePanelState extends State<_GeneratePanel> {
  final _textCtrl =
      TextEditingController(text: 'https://webostv.developer.lge.com');

  static const _formats = [
    _Fmt('QR Code', Format.qrCode),
    _Fmt('Aztec', Format.aztec),
    _Fmt('Code 128', Format.code128),
    _Fmt('Data Matrix', Format.dataMatrix),
    _Fmt('PDF417', Format.pdf417),
  ];

  int _fmt = Format.qrCode;
  int _size = 300;
  int _margin = 10;
  EccLevel _ecc = EccLevel.medium;

  Encode? _enc;
  Uint8List? _png;
  String? _decoded;
  bool _busy = false;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _busy = true;
      _enc = null;
      _png = null;
      _decoded = null;
    });

    final enc = zxWebOS.encodeBarcode(
      contents: _textCtrl.text,
      params: EncodeParams(
          format: _fmt,
          width: _size,
          height: _size,
          margin: _margin,
          eccLevel: _ecc),
    );

    Uint8List? png;
    String? decoded;
    if (enc.isValid && enc.data != null) {
      final w = enc.width!;
      final h = enc.height!;
      // Convert 1-byte lum bitmap → displayable PNG
      final image = img.Image(width: w, height: h);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final v = enc.data![y * w + x] == 0 ? 0 : 255;
          image.setPixelRgba(x, y, v, v, v, 255);
        }
      }
      png = Uint8List.fromList(img.encodePng(image));

      // Verify by decoding back
      final dec = zxWebOS.readBarcode(
        enc.data!,
        DecodeParams(
            imageFormat: ImageFormat.lum,
            width: w,
            height: h,
            format: _fmt,
            tryHarder: true),
      );
      decoded = dec.isValid ? dec.text : '⚠ decode-back failed: ${dec.error}';
    } else if (!enc.isValid) {}

    setState(() {
      _enc = enc;
      _png = png;
      _decoded = decoded;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // ── Left: controls ───────────────────────────────────────────────────
      SizedBox(
        width: 460,
        child: _Card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _SectionTitle('BARCODE SETTINGS', Icons.tune),
            const SizedBox(height: 16),

            _Label('Format'),
            DropdownButtonFormField<int>(
              value: _fmt,
              dropdownColor: _kCard,
              style: const TextStyle(color: _kTextP),
              decoration: _inputDeco(),
              items: _formats
                  .map((f) => DropdownMenuItem(
                      value: f.value,
                      child:
                          Text(f.name, style: const TextStyle(color: _kTextP))))
                  .toList(),
              onChanged: (v) => setState(() => _fmt = v!),
            ),
            const SizedBox(height: 14),

            _Label('Content'),
            TextField(
              controller: _textCtrl,
              style: const TextStyle(color: _kTextP),
              decoration: _inputDeco(hint: 'Text / URL to encode'),
            ),
            const SizedBox(height: 14),

            _Label('Size: ${_size}px'),
            SliderTheme(
              data: _sliderTheme(context),
              child: Slider(
                  value: _size.toDouble(),
                  min: 100,
                  max: 600,
                  divisions: 10,
                  onChanged: (v) => setState(() => _size = v.round())),
            ),

            _Label('Margin: $_margin'),
            SliderTheme(
              data: _sliderTheme(context),
              child: Slider(
                  value: _margin.toDouble(),
                  min: 0,
                  max: 40,
                  divisions: 8,
                  onChanged: (v) => setState(() => _margin = v.round())),
            ),
            const SizedBox(height: 4),

            _Label('ECC Level'),
            DropdownButtonFormField<EccLevel>(
              value: _ecc,
              dropdownColor: _kCard,
              style: const TextStyle(color: _kTextP),
              decoration: _inputDeco(),
              items: EccLevel.values
                  .map((e) => DropdownMenuItem(
                      value: e,
                      child: Text(e.name[0].toUpperCase() + e.name.substring(1),
                          style: const TextStyle(color: _kTextP))))
                  .toList(),
              onChanged: (v) => setState(() => _ecc = v!),
            ),
            const SizedBox(height: 24),

            // Generate button
            GestureDetector(
              onTap: _busy ? null : _generate,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 52,
                decoration: BoxDecoration(
                  gradient: _busy
                      ? const LinearGradient(colors: [_kSurface, _kSurface])
                      : const LinearGradient(
                          colors: [Color(0xFF7C4DFF), Color(0xFF651FFF)]),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: _busy
                      ? []
                      : [
                          BoxShadow(
                              color: _kAccent.withAlpha(80),
                              blurRadius: 16,
                              offset: const Offset(0, 4))
                        ],
                ),
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (_busy)
                    const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: _kAccent))
                  else
                    const Icon(Icons.qr_code_2, color: Colors.white),
                  const SizedBox(width: 10),
                  Text(_busy ? 'Generating…' : 'Generate & Verify',
                      style: TextStyle(
                          color: _busy ? _kTextS : Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold)),
                ]),
              ),
            ),

            // Encode result info
            if (_enc != null) ...[
              const SizedBox(height: 20),
              const _HDivider(),
              const SizedBox(height: 14),
              _StatusBadge(
                  ok: _enc!.isValid,
                  label: _enc!.isValid
                      ? 'Encoded successfully'
                      : _enc!.error ?? 'Failed'),
              if (_enc!.isValid) ...[
                const SizedBox(height: 8),
                _InfoRow(
                    Icons.aspect_ratio, '${_enc!.width}×${_enc!.height} px'),
                _InfoRow(Icons.label_outline,
                    zxWebOS.barcodeFormatName(_enc!.format ?? 0)),
                if (_decoded != null)
                  _InfoRow(Icons.search, 'Decode-back: $_decoded'),
              ],
            ],
          ]),
        ),
      ),

      const SizedBox(width: 28),

      // ── Right: barcode image ──────────────────────────────────────────────
      Expanded(
        child: _Card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _SectionTitle('BARCODE PREVIEW', Icons.image_outlined),
            const SizedBox(height: 16),
            Expanded(
              child: _png != null
                  ? Center(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                                color: _kAccent.withAlpha(40),
                                blurRadius: 30,
                                spreadRadius: 2)
                          ],
                        ),
                        padding: const EdgeInsets.all(16),
                        child: Image.memory(_png!,
                            filterQuality: FilterQuality.none),
                      ),
                    )
                  : Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.qr_code,
                          size: 80, color: _kTextS.withAlpha(60)),
                      const SizedBox(height: 16),
                      const Text('Press "Generate & Verify"',
                          style: TextStyle(color: _kTextS, fontSize: 16)),
                    ])),
            ),
          ]),
        ),
      ),
    ]);
  }
}

// ── Validate Panel ────────────────────────────────────────────────────────────
class _ValidatePanel extends StatefulWidget {
  const _ValidatePanel();
  @override
  State<_ValidatePanel> createState() => _ValidatePanelState();
}

class _ValidatePanelState extends State<_ValidatePanel>
    with SingleTickerProviderStateMixin {
  final List<_TR> _results = [];
  bool _running = false;
  int _pass = 0, _fail = 0;

  late final AnimationController _pulse;
  late final Animation<double> _pulseA;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _pulseA = Tween(begin: 0.4, end: 1.0)
        .animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _add(_TR r) => setState(() {
        _results.add(r);
        _pass = _results.where((x) => x.ok).length;
        _fail = _results.where((x) => !x.ok).length;
      });

  Future<void> _runAll() async {
    setState(() {
      _results.clear();
      _pass = 0;
      _fail = 0;
      _running = true;
    });
    await _tVersion();
    await _tLogEnabled();
    await _tFormatName();
    await _tEncodeQR();
    await _tEncodeFormats();
    await _tDecodeRoundTrip();
    await _tDecodeMulti();
    await _tDecodeParams();
    await _tCameraGuards();
    final summary =
        _fail == 0 ? 'All $_pass tests PASSED' : '$_fail FAILED, $_pass passed';
    setState(() => _running = false);
  }

  void _pass_(_TR r) {
    _add(r);
  }

  void _fail_(_TR r) {
    _add(r);
  }

  // ── Tests ─────────────────────────────────────────────────────────────────

  Future<void> _tVersion() async {
    try {
      final v = zxWebOS.version();
      _pass_(_TR.pass('version()', 'ZXing-C++ version = "$v"'));
    } catch (e, st) {
      _fail_(_TR.fail('version()', '$e'));
    }
  }

  Future<void> _tLogEnabled() async {
    try {
      zxWebOS.setLogEnabled(true);
      zxWebOS.setLogEnabled(false);
      _pass_(_TR.pass('setLogEnabled()', 'true → false  no crash'));
    } catch (e, st) {
      _fail_(_TR.fail('setLogEnabled()', '$e'));
    }
  }

  Future<void> _tFormatName() async {
    try {
      final name = zxWebOS.barcodeFormatName(Format.qrCode);
      _pass_(_TR.pass('barcodeFormatName(Format.qrCode)', '"$name"'));
    } catch (e, st) {
      _fail_(_TR.fail('barcodeFormatName()', '$e'));
    }
  }

  Future<void> _tEncodeQR() async {
    try {
      final r = zxWebOS.encodeBarcode(
        contents: 'webOS zxing test',
        params: EncodeParams(
            format: Format.qrCode,
            width: 200,
            height: 200,
            margin: 5,
            eccLevel: EccLevel.medium),
      );
      if (!r.isValid) {
        _fail_(_TR.fail('encodeBarcode(QR)', r.error ?? 'failed'));
        return;
      }
      _pass_(_TR.pass('encodeBarcode(QR Code, 200×200)',
          '${r.width}×${r.height} px  ${r.data?.length ?? 0} bytes'));
    } catch (e, st) {
      _fail_(_TR.fail('encodeBarcode(QR)', '$e'));
    }
  }

  Future<void> _tEncodeFormats() async {
    for (final (name, fmt, text) in [
      ('Aztec', Format.aztec, 'AZTEC TEST'),
      ('Code 128', Format.code128, 'CODE128'),
      ('Data Matrix', Format.dataMatrix, 'DATAMATRIX'),
      ('PDF417', Format.pdf417, 'PDF417 webOS'),
    ]) {
      try {
        final r = zxWebOS.encodeBarcode(
          contents: text,
          params: EncodeParams(format: fmt, width: 200, height: 200, margin: 4),
        );
        if (r.isValid) {
          _pass_(_TR.pass('encodeBarcode($name)', '${r.width}×${r.height}  ✓'));
        } else {
          _fail_(_TR.fail('encodeBarcode($name)', r.error ?? 'failed'));
        }
      } catch (e, st) {
        _fail_(_TR.fail('encodeBarcode($name)', '$e'));
      }
    }
  }

  Future<void> _tDecodeRoundTrip() async {
    const text = 'webOS barcode round-trip test 🇰🇷';
    try {
      final enc = zxWebOS.encodeBarcode(
        contents: text,
        params: EncodeParams(
            format: Format.qrCode,
            width: 400,
            height: 400,
            margin: 10,
            eccLevel: EccLevel.medium),
      );
      if (!enc.isValid || enc.data == null) {
        _fail_(_TR.fail('readBarcode round-trip', 'encode failed'));
        return;
      }
      final dec = zxWebOS.readBarcode(
        enc.data!,
        DecodeParams(
            imageFormat: ImageFormat.lum,
            width: enc.width!,
            height: enc.height!,
            format: Format.qrCode,
            tryHarder: true,
            tryInverted: true),
      );
      if (!dec.isValid) {
        _fail_(_TR.fail('readBarcode round-trip', dec.error ?? 'invalid'));
        return;
      }
      if (dec.text != text) {
        _fail_(
            _TR.fail('readBarcode round-trip', 'mismatch: got "${dec.text}"'));
        return;
      }
      _pass_(_TR.pass('encodeBarcode → readBarcode round-trip',
          '"${dec.text}"  format=${zxWebOS.barcodeFormatName(dec.format ?? 0)}'));
    } catch (e, st) {
      _fail_(_TR.fail('readBarcode round-trip', '$e'));
    }
  }

  Future<void> _tDecodeMulti() async {
    try {
      final e1 = zxWebOS.encodeBarcode(
          contents: 'FIRST',
          params: EncodeParams(
              format: Format.qrCode, width: 200, height: 200, margin: 5));
      final e2 = zxWebOS.encodeBarcode(
          contents: 'SECOND',
          params: EncodeParams(
              format: Format.qrCode, width: 200, height: 200, margin: 5));
      if (!e1.isValid || !e2.isValid) {
        _fail_(_TR.fail('readBarcodes multi', 'encode failed'));
        return;
      }
      final w1 = e1.width!;
      final h = e1.height!;
      final w2 = e2.width!;
      final combined = Uint8List((w1 + w2) * h);
      for (var y = 0; y < h; y++) {
        combined.setRange(y * (w1 + w2), y * (w1 + w2) + w1,
            e1.data!.sublist(y * w1, y * w1 + w1));
        combined.setRange(y * (w1 + w2) + w1, y * (w1 + w2) + w1 + w2,
            e2.data!.sublist(y * w2, y * w2 + w2));
      }
      final codes = zxWebOS.readBarcodes(
        combined,
        DecodeParams(
            imageFormat: ImageFormat.lum,
            width: w1 + w2,
            height: h,
            format: Format.qrCode,
            maxNumberOfSymbols: 2,
            tryHarder: true),
      );
      _pass_(_TR.pass(
          'readBarcodes() multi-decode  (${codes.codes.length} found)',
          codes.codes.map((c) => '"${c.text}"').join(', ')));
    } catch (e, st) {
      _fail_(_TR.fail('readBarcodes multi', '$e'));
    }
  }

  Future<void> _tDecodeParams() async {
    try {
      final base = DecodeParams(
          format: Format.qrCode, tryHarder: false, tryRotate: false);
      final mod = base.copyWith(tryHarder: true, tryRotate: true);
      if (mod.tryHarder && mod.tryRotate && mod.format == Format.qrCode) {
        _pass_(_TR.pass('DecodeParams.copyWith()',
            'Fields correctly copied/overridden  ✓'));
      } else {
        _fail_(_TR.fail('DecodeParams.copyWith()', 'Unexpected field values'));
      }
    } catch (e, st) {
      _fail_(_TR.fail('DecodeParams.copyWith()', '$e'));
    }
  }

  Future<void> _tCameraGuards() async {
    int fired = 0;
    try {
      await zxWebOS.startCameraProcessing();
    } on UnsupportedError catch (e) {
      fired++;
    }
    try {
      zxWebOS.stopCameraProcessing();
    } on UnsupportedError catch (e) {
      fired++;
    }
    if (fired == 2) {
      _pass_(_TR.pass('Camera UnsupportedError guards (2/2)',
          'Both camera methods throw UnsupportedError on webOS  ✓'));
    } else {
      _fail_(
          _TR.fail('Camera guards', 'Expected 2 UnsupportedError, got $fired'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // ── Left: info + run button ───────────────────────────────────────────
      SizedBox(
        width: 380,
        child: Column(children: [
          _Card(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionTitle('TEST COVERAGE', Icons.checklist),
                  const SizedBox(height: 12),
                  for (final f in _kFeatures)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Icon(f.icon, color: _kTextS, size: 14),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(f.name,
                                style: const TextStyle(
                                    color: _kTextP, fontSize: 12))),
                      ]),
                    ),
                  if (_pass + _fail > 0) ...[
                    const SizedBox(height: 16),
                    const _HDivider(),
                    const SizedBox(height: 12),
                    _ProgressBar(
                        passed: _pass, failed: _fail, total: _kFeatures.length),
                    const SizedBox(height: 8),
                    Row(children: [
                      _Badge(_pass.toString(), _kGreen, Icons.check),
                      const SizedBox(width: 8),
                      _Badge(_fail.toString(), _kRed, Icons.close),
                      const Spacer(),
                      Text('${_pass + _fail}/${_kFeatures.length}',
                          style: const TextStyle(color: _kTextS, fontSize: 12)),
                    ]),
                  ],
                ]),
          ),
          const SizedBox(height: 16),
          // Status dot
          Row(children: [
            AnimatedBuilder(
              animation: _pulseA,
              builder: (_, __) => Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _running
                      ? _kAccent.withAlpha((_pulseA.value * 255).round())
                      : (_fail == 0 && _pass > 0 ? _kGreen : _kTextS),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _running
                    ? 'Running tests…'
                    : _pass + _fail == 0
                        ? 'Ready'
                        : _fail == 0
                            ? 'All $_pass tests passed ✓'
                            : '$_fail failed, $_pass passed',
                style: const TextStyle(color: _kTextP, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
          const SizedBox(height: 12),
          // Run button
          GestureDetector(
            onTap: _running ? null : _runAll,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 52,
              decoration: BoxDecoration(
                gradient: _running
                    ? const LinearGradient(colors: [_kSurface, _kSurface])
                    : const LinearGradient(
                        colors: [Color(0xFF7C4DFF), Color(0xFF651FFF)]),
                borderRadius: BorderRadius.circular(14),
                boxShadow: _running
                    ? []
                    : [
                        BoxShadow(
                            color: _kAccent.withAlpha(80),
                            blurRadius: 16,
                            offset: const Offset(0, 4))
                      ],
              ),
              child:
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (_running)
                  const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _kAccent))
                else
                  const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 24),
                const SizedBox(width: 10),
                Text(_running ? 'Running tests…' : 'Run All Tests',
                    style: TextStyle(
                        color: _running ? _kTextS : Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
              ]),
            ),
          ),
        ]),
      ),

      const SizedBox(width: 28),

      // ── Right: result cards ───────────────────────────────────────────────
      Expanded(
        child: _Card(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.science, color: _kAccent, size: 18),
              const SizedBox(width: 8),
              const Text('TEST RESULTS',
                  style: TextStyle(
                      color: _kTextS,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2)),
              const Spacer(),
              if (_results.isNotEmpty)
                Text('${_results.length} / ${_kFeatures.length}',
                    style: const TextStyle(color: _kTextS, fontSize: 12)),
            ]),
            const SizedBox(height: 8),
            const Divider(color: _kDivider, height: 1),
            Expanded(
              child: _results.isEmpty
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.play_circle_outline,
                          color: _kTextS.withAlpha(80), size: 64),
                      const SizedBox(height: 12),
                      const Text('Press "Run All Tests" to begin',
                          style: TextStyle(color: _kTextS, fontSize: 16)),
                      const SizedBox(height: 6),
                      Text('${_kFeatures.length} tests covering the full API',
                          style: const TextStyle(color: _kTextS, fontSize: 13)),
                    ]))
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _results.length,
                      itemBuilder: (_, i) {
                        final r = _results[i];
                        final accent = r.ok ? _kGreen : _kRed;
                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: accent.withAlpha(15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: accent.withAlpha(60)),
                          ),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: accent.withAlpha(30),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text('${i + 1}',
                                      style: TextStyle(
                                          color: accent,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(r.name,
                                            style: const TextStyle(
                                                color: _kTextP,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600)),
                                        const SizedBox(height: 4),
                                        Text(r.detail,
                                            style: TextStyle(
                                                color: r.ok
                                                    ? _kTextS
                                                    : _kRed.withAlpha(200),
                                                fontSize: 12,
                                                fontFamily: 'monospace'),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis),
                                      ]),
                                ),
                                const SizedBox(width: 8),
                                Icon(r.ok ? Icons.check_circle : Icons.cancel,
                                    color: accent, size: 20),
                              ]),
                        );
                      }),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _Feat {
  const _Feat(this.name, this.icon);
  final String name;
  final IconData icon;
}

const _kFeatures = [
  _Feat('version()', Icons.info_outline),
  _Feat('setLogEnabled()', Icons.bug_report_outlined),
  _Feat('barcodeFormatName()', Icons.label_outline),
  _Feat('encodeBarcode(QR Code)', Icons.qr_code),
  _Feat('encodeBarcode(4 formats)', Icons.tune),
  _Feat('encode → readBarcode RT', Icons.swap_horiz),
  _Feat('readBarcodes() multi-decode', Icons.filter_none),
  _Feat('DecodeParams.copyWith()', Icons.copy_all),
  _Feat('Camera UnsupportedError (×2)', Icons.no_photography),
];

// ── Shared widgets ────────────────────────────────────────────────────────────
class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _kDivider),
          boxShadow: [
            BoxShadow(
                color: _kAccent.withAlpha(20),
                blurRadius: 20,
                offset: const Offset(0, 4))
          ],
        ),
        child: child,
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, this.icon);
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, color: _kAccent, size: 16),
        const SizedBox(width: 8),
        Text(text,
            style: const TextStyle(
                color: _kTextS,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 2)),
      ]);
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(color: _kTextS, fontSize: 12)),
      );
}

class _HDivider extends StatelessWidget {
  const _HDivider();
  @override
  Widget build(_) => const Divider(color: _kDivider, height: 1, thickness: 1);
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.ok, required this.label});
  final bool ok;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: (ok ? _kGreen : _kRed).withAlpha(20),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: (ok ? _kGreen : _kRed).withAlpha(80)),
        ),
        child: Row(children: [
          Icon(ok ? Icons.check_circle : Icons.cancel,
              color: ok ? _kGreen : _kRed, size: 16),
          const SizedBox(width: 8),
          Expanded(
              child: Text(label,
                  style: TextStyle(
                      color: ok ? _kGreen : _kRed,
                      fontSize: 12,
                      fontWeight: FontWeight.w600))),
        ]),
      );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Icon(icon, color: _kTextS, size: 14),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: const TextStyle(color: _kTextP, fontSize: 12),
                  overflow: TextOverflow.ellipsis)),
        ]),
      );
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar(
      {required this.passed, required this.failed, required this.total});
  final int passed, failed, total;
  @override
  Widget build(BuildContext context) {
    final pF = total > 0 ? passed / total : 0.0;
    final fF = total > 0 ? failed / total : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: Row(children: [
          if (pF > 0)
            Expanded(
                flex: (pF * 1000).round(), child: Container(color: _kGreen)),
          if (fF > 0)
            Expanded(flex: (fF * 1000).round(), child: Container(color: _kRed)),
          if (pF + fF < 1.0)
            Expanded(
                flex: ((1.0 - pF - fF) * 1000).round().clamp(1, 1000),
                child: Container(color: _kDivider)),
        ]),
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
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withAlpha(25),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withAlpha(80)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

InputDecoration _inputDeco({String? hint}) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _kTextS),
      filled: true,
      fillColor: _kSurface,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kDivider)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kDivider)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kAccent, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );

SliderThemeData _sliderTheme(BuildContext context) =>
    SliderTheme.of(context).copyWith(
      activeTrackColor: _kAccent,
      inactiveTrackColor: _kDivider,
      thumbColor: _kAccent,
      overlayColor: _kAccent.withAlpha(30),
      trackHeight: 2,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
    );

// ── Data models ───────────────────────────────────────────────────────────────
class _TR {
  const _TR({required this.name, required this.detail, required this.ok});
  factory _TR.pass(String n, String d) => _TR(name: n, detail: d, ok: true);
  factory _TR.fail(String n, String d) => _TR(name: n, detail: d, ok: false);
  final String name, detail;
  final bool ok;
}

class _Fmt {
  const _Fmt(this.name, this.value);
  final String name;
  final int value;
}

// ── Background grid ───────────────────────────────────────────────────────────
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
  bool shouldRepaint(covariant CustomPainter _) => false;
}
