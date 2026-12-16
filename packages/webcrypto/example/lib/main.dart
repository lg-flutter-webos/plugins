// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// webcrypto_webos example — full cryptography demo for webOS TV.
//
// Two-panel 1920×1080 UI:
//   Left  — test suite selector + run button
//   Right — live results with pass/fail per operation
//
// D-pad navigation: OK / → runs the selected test suite, ↑↓ selects suite,
// ← goes back, Escape exits.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webcrypto_webos/webcrypto_webos.dart';

// ── Entry point ───────────────────────────────────────────────────────────────

void main() {
  initWebcryptoWebos();
  runApp(const WebcryptoExampleApp());
}

// ── App shell ─────────────────────────────────────────────────────────────────

class WebcryptoExampleApp extends StatelessWidget {
  const WebcryptoExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WebCrypto webOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0A0A),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
          brightness: Brightness.dark,
        ),
      ),
      home: const _DemoScreen(),
    );
  }
}

// ── Test result model ─────────────────────────────────────────────────────────

class _TestResult {
  final String name;
  final bool passed;
  final String detail;
  final Duration elapsed;

  const _TestResult({
    required this.name,
    required this.passed,
    required this.detail,
    required this.elapsed,
  });
}

// ── Test suites ───────────────────────────────────────────────────────────────

typedef _TestFn = Future<List<_TestResult>> Function();

class _Suite {
  final String title;
  final String icon;
  final _TestFn run;

  const _Suite({required this.title, required this.icon, required this.run});
}

// ── Main screen ───────────────────────────────────────────────────────────────

enum _ScreenState { idle, running, done, error }

class _DemoScreen extends StatefulWidget {
  const _DemoScreen();

  @override
  State<_DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<_DemoScreen> {
  late final List<_Suite> _suites;
  int _selectedIdx = 0;
  _ScreenState _state = _ScreenState.idle;
  List<_TestResult> _results = [];
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _suites = [
      _Suite(title: 'Random + Hash', icon: '🔀', run: _runRandomAndHash),
      _Suite(title: 'AES (CBC/CTR/GCM)', icon: '🔐', run: _runAes),
      _Suite(title: 'HMAC', icon: '🔏', run: _runHmac),
      _Suite(title: 'ECDSA / ECDH', icon: '📐', run: _runEc),
      _Suite(title: 'HKDF + PBKDF2', icon: '🧂', run: _runKdf),
      _Suite(title: 'Key Import/Export', icon: '📦', run: _runKeyImportExport),
      _Suite(title: 'All Suites', icon: '✅', run: _runAll),
    ];
  }

  Future<void> _run() async {
    if (_state == _ScreenState.running) return;
    setState(() {
      _state = _ScreenState.running;
      _results = [];
      _errorMessage = '';
    });
    try {
      final results = await _suites[_selectedIdx].run();
      final failed = results.where((r) => !r.passed).length;
      setState(() {
        _state = _ScreenState.done;
        _results = results;
      });
    } catch (e, st) {
      setState(() {
        _state = _ScreenState.error;
        _errorMessage = e.toString();
      });
    }
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent ev) {
    if (ev is! KeyDownEvent) return KeyEventResult.ignored;
    switch (ev.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        setState(() {
          _selectedIdx = (_selectedIdx + 1) % _suites.length;
        });
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
        setState(() {
          _selectedIdx = (_selectedIdx - 1 + _suites.length) % _suites.length;
        });
        return KeyEventResult.handled;
      case LogicalKeyboardKey.select:
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.gameButtonA:
      case LogicalKeyboardKey.arrowRight:
        _run();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
      case LogicalKeyboardKey.goBack:
        exit(0);
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        body: Row(
          children: [
            _SuitePanel(
              suites: _suites,
              selectedIdx: _selectedIdx,
              state: _state,
              onSelect: (i) => setState(() => _selectedIdx = i),
              onRun: _run,
            ),
            const VerticalDivider(width: 1, color: Color(0xFF1E1E1E)),
            Expanded(
              child: _ResultPanel(
                state: _state,
                results: _results,
                errorMessage: _errorMessage,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Left panel ────────────────────────────────────────────────────────────────

class _SuitePanel extends StatelessWidget {
  const _SuitePanel({
    required this.suites,
    required this.selectedIdx,
    required this.state,
    required this.onSelect,
    required this.onRun,
  });

  final List<_Suite> suites;
  final int selectedIdx;
  final _ScreenState state;
  final ValueChanged<int> onSelect;
  final VoidCallback onRun;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 360,
      color: const Color(0xFF101010),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          const Text(
            'WebCrypto',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Color(0xFF42A5F5),
              letterSpacing: 1.2,
            ),
          ),
          const Text(
            'webOS Cryptography Demo',
            style: TextStyle(fontSize: 13, color: Colors.white38),
          ),
          const SizedBox(height: 28),
          const _Label('TEST SUITES'),
          const SizedBox(height: 10),
          // Suite list
          Expanded(
            child: ListView.builder(
              itemCount: suites.length,
              itemBuilder: (_, i) {
                final selected = i == selectedIdx;
                return GestureDetector(
                  onTap: () {
                    onSelect(i);
                    onRun();
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFF1565C0).withOpacity(0.3)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: selected
                            ? const Color(0xFF42A5F5)
                            : const Color(0xFF1E1E1E),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(suites[i].icon,
                            style: const TextStyle(fontSize: 18)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            suites[i].title,
                            style: TextStyle(
                              fontSize: 14,
                              color: selected
                                  ? const Color(0xFF42A5F5)
                                  : Colors.white70,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                        if (selected)
                          const Icon(Icons.chevron_right,
                              color: Color(0xFF42A5F5), size: 16),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          // Run button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: state != _ScreenState.running ? onRun : null,
              icon: state == _ScreenState.running
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.play_arrow, size: 20),
              label: Text(
                  state == _ScreenState.running ? 'Running…' : 'Run  [OK / →]'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1565C0),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF1E1E1E),
                disabledForegroundColor: Colors.white24,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '↑↓ select   OK/→ run   ESC exit',
            style: TextStyle(fontSize: 10, color: Colors.white24),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ── Right panel ───────────────────────────────────────────────────────────────

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({
    required this.state,
    required this.results,
    required this.errorMessage,
  });

  final _ScreenState state;
  final List<_TestResult> results;
  final String errorMessage;

  @override
  Widget build(BuildContext context) {
    if (state == _ScreenState.idle) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 72, color: Colors.white12),
            SizedBox(height: 20),
            Text('Select a test suite and press OK',
                style: TextStyle(color: Colors.white38, fontSize: 18)),
          ],
        ),
      );
    }
    if (state == _ScreenState.running) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Color(0xFF42A5F5)),
            SizedBox(height: 20),
            Text('Running cryptographic tests…',
                style: TextStyle(color: Colors.white54, fontSize: 16)),
          ],
        ),
      );
    }
    if (state == _ScreenState.error) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF3A0000),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red.withOpacity(0.5)),
            ),
            child: Text(
              'Fatal error:\n$errorMessage',
              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
            ),
          ),
        ),
      );
    }

    // Done — show results.
    final passed = results.where((r) => r.passed).length;
    final failed = results.length - passed;
    final totalMs =
        results.fold<int>(0, (s, r) => s + r.elapsed.inMilliseconds);

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Summary
          Row(
            children: [
              _SummaryBadge(
                  label: '$passed passed',
                  color: const Color(0xFF2E7D32),
                  icon: Icons.check_circle),
              const SizedBox(width: 12),
              if (failed > 0)
                _SummaryBadge(
                    label: '$failed failed',
                    color: const Color(0xFFC62828),
                    icon: Icons.cancel),
              const Spacer(),
              Text(
                '${totalMs} ms total',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // Test list
          Expanded(
            child: ListView.builder(
              itemCount: results.length,
              itemBuilder: (_, i) => _ResultRow(result: results[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryBadge extends StatelessWidget {
  const _SummaryBadge(
      {required this.label, required this.color, required this.icon});

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.result});

  final _TestResult result;

  @override
  Widget build(BuildContext context) {
    final color =
        result.passed ? const Color(0xFF43A047) : const Color(0xFFE53935);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color:
            result.passed ? const Color(0xFF0D1F0D) : const Color(0xFF1F0D0D),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(
            result.passed ? Icons.check_circle_outline : Icons.error_outline,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(result.name,
                    style: TextStyle(
                        color:
                            result.passed ? Colors.white70 : Colors.redAccent,
                        fontSize: 13,
                        fontWeight: FontWeight.w500)),
                if (result.detail.isNotEmpty)
                  Text(result.detail,
                      style:
                          const TextStyle(color: Colors.white38, fontSize: 11),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${result.elapsed.inMilliseconds} ms',
            style: const TextStyle(color: Colors.white24, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: Color(0xFF42A5F5),
        letterSpacing: 1.4,
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Test implementations
// ═════════════════════════════════════════════════════════════════════════════

// Helper to run a single test and capture result + timing.
Future<_TestResult> _test(
  String name,
  Future<String> Function() body,
) async {
  final sw = Stopwatch()..start();
  try {
    final detail = await body();
    sw.stop();
    return _TestResult(
        name: name, passed: true, detail: detail, elapsed: sw.elapsed);
  } catch (e, st) {
    sw.stop();
    return _TestResult(
        name: name, passed: false, detail: e.toString(), elapsed: sw.elapsed);
  }
}

// ── Utility ───────────────────────────────────────────────────────────────────

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

String _hexShort(List<int> bytes) {
  final h = _hex(bytes);
  return h.length > 32 ? '${h.substring(0, 32)}…' : h;
}

// ── Random + Hash ─────────────────────────────────────────────────────────────

Future<List<_TestResult>> _runRandomAndHash() async {
  return [
    await _test('fillRandomBytes (32 bytes)', () async {
      final buf = Uint8List(32);
      fillRandomBytes(buf);
      // Verify it's not all zeros (astronomically unlikely to fail).
      if (buf.every((b) => b == 0)) throw StateError('all zeros!');
      return 'hex: ${_hexShort(buf)}';
    }),
    await _test('fillRandomBytes (1024 bytes)', () async {
      final buf = Uint8List(1024);
      fillRandomBytes(buf);
      if (buf.every((b) => b == 0)) throw StateError('all zeros!');
      return '${buf.length} bytes generated';
    }),
    await _test('SHA-1', () async {
      final digest =
          await Hash.sha1.digestBytes(utf8.encode('The quick brown fox'));
      return _hexShort(digest);
    }),
    await _test('SHA-256', () async {
      final digest =
          await Hash.sha256.digestBytes(utf8.encode('Hello, webOS!'));
      return _hexShort(digest);
    }),
    await _test('SHA-384', () async {
      final digest =
          await Hash.sha384.digestBytes(utf8.encode('SHA-384 test on webOS'));
      return _hexShort(digest);
    }),
    await _test('SHA-512', () async {
      final digest =
          await Hash.sha512.digestBytes(utf8.encode('SHA-512 test on webOS'));
      return _hexShort(digest);
    }),
    await _test('SHA-256 streaming', () async {
      final data = Stream.fromIterable(
          [utf8.encode('Hello, '), utf8.encode('streaming world!')]);
      final digest = await Hash.sha256.digestStream(data);
      return _hexShort(digest);
    }),
  ];
}

// ── AES ───────────────────────────────────────────────────────────────────────

Future<List<_TestResult>> _runAes() async {
  return [
    // AES-CBC 128
    await _test('AES-CBC-128 encrypt/decrypt', () async {
      final key = await AesCbcSecretKey.generateKey(128);
      final iv = Uint8List(16);
      fillRandomBytes(iv);
      final plaintext = utf8.encode('AES-CBC-128 test plaintext on webOS!');
      final ct = await key.encryptBytes(plaintext, iv);
      final pt = await key.decryptBytes(ct, iv);
      if (utf8.decode(pt) != utf8.decode(plaintext)) {
        throw StateError('decrypt mismatch');
      }
      return 'ct: ${_hexShort(ct)}';
    }),
    // AES-CBC 256
    await _test('AES-CBC-256 encrypt/decrypt', () async {
      final key = await AesCbcSecretKey.generateKey(256);
      final iv = Uint8List(16)..fillRange(0, 16, 0xAB);
      final plaintext = utf8.encode('AES-CBC-256 webOS test');
      final ct = await key.encryptBytes(plaintext, iv);
      final pt = await key.decryptBytes(ct, iv);
      if (utf8.decode(pt) != utf8.decode(plaintext)) {
        throw StateError('decrypt mismatch');
      }
      return 'ct len=${ct.length}';
    }),
    // AES-CBC key export/import (raw)
    await _test('AES-CBC raw key export/import', () async {
      final key = await AesCbcSecretKey.generateKey(256);
      final rawKey = await key.exportRawKey();
      final key2 = await AesCbcSecretKey.importRawKey(rawKey);
      final iv = Uint8List(16);
      fillRandomBytes(iv);
      final pt = utf8.encode('export/import roundtrip');
      final ct = await key.encryptBytes(pt, iv);
      final pt2 = await key2.decryptBytes(ct, iv);
      if (!_bytesEqual(pt, pt2)) throw StateError('roundtrip failed');
      return 'key: ${_hexShort(rawKey)}';
    }),
    // AES-CTR 256
    await _test('AES-CTR-256 encrypt/decrypt', () async {
      final key = await AesCtrSecretKey.generateKey(256);
      final counter = Uint8List(16);
      fillRandomBytes(counter);
      final plaintext = utf8.encode('AES-CTR counter mode test!');
      final ct = await key.encryptBytes(plaintext, counter, 64);
      final pt = await key.decryptBytes(ct, counter, 64);
      if (!_bytesEqual(plaintext, pt)) throw StateError('CTR mismatch');
      return 'ct: ${_hexShort(ct)}';
    }),
    // AES-GCM 128
    await _test('AES-GCM-128 encrypt/decrypt', () async {
      final key = await AesGcmSecretKey.generateKey(128);
      final iv = Uint8List(12);
      fillRandomBytes(iv);
      final aad = utf8.encode('additional authenticated data');
      final plaintext = utf8.encode('AES-GCM authenticated encryption!');
      final ct = await key.encryptBytes(plaintext, iv,
          additionalData: aad, tagLength: 128);
      final pt =
          await key.decryptBytes(ct, iv, additionalData: aad, tagLength: 128);
      if (!_bytesEqual(plaintext, pt)) throw StateError('GCM mismatch');
      return 'ct len=${ct.length} (includes 16-byte tag)';
    }),
    // AES-GCM 256 + tag tamper check
    await _test('AES-GCM-256 tag tamper detection', () async {
      final key = await AesGcmSecretKey.generateKey(256);
      final iv = Uint8List(12);
      fillRandomBytes(iv);
      final plaintext = utf8.encode('tamper detection test');
      final ct = await key.encryptBytes(plaintext, iv);
      // Flip a bit in the ciphertext to corrupt the auth tag.
      final tampered = Uint8List.fromList(ct);
      tampered[tampered.length - 1] ^= 0x01;
      try {
        await key.decryptBytes(tampered, iv);
        throw StateError('should have thrown OperationError');
      } on OperationError {
        return 'tamper correctly rejected';
      }
    }),
    // AES-GCM JWK export/import
    await _test('AES-GCM JWK export/import', () async {
      final key = await AesGcmSecretKey.generateKey(256);
      final jwk = await key.exportJsonWebKey();
      if (jwk['kty'] != 'oct') throw StateError('wrong kty: ${jwk["kty"]}');
      if (jwk['alg'] != 'A256GCM') throw StateError('wrong alg');
      final key2 = await AesGcmSecretKey.importJsonWebKey(jwk);
      final iv = Uint8List(12);
      fillRandomBytes(iv);
      final pt = utf8.encode('JWK roundtrip');
      final ct = await key.encryptBytes(pt, iv);
      final pt2 = await key2.decryptBytes(ct, iv);
      if (!_bytesEqual(pt, pt2)) throw StateError('JWK roundtrip failed');
      return 'alg=${jwk["alg"]}';
    }),
  ];
}

// ── HMAC ──────────────────────────────────────────────────────────────────────

Future<List<_TestResult>> _runHmac() async {
  return [
    await _test('HMAC-SHA256 sign/verify', () async {
      final key = await HmacSecretKey.generateKey(Hash.sha256);
      final data = utf8.encode('HMAC test message');
      final sig = await key.signBytes(data);
      final ok = await key.verifyBytes(sig, data);
      if (!ok) throw StateError('verify failed');
      return 'sig: ${_hexShort(sig)}';
    }),
    await _test('HMAC-SHA512 sign/verify', () async {
      final key = await HmacSecretKey.generateKey(Hash.sha512);
      final data = utf8.encode('HMAC-SHA512 on webOS');
      final sig = await key.signBytes(data);
      final ok = await key.verifyBytes(sig, data);
      if (!ok) throw StateError('verify failed');
      return 'sig len=${sig.length}';
    }),
    await _test('HMAC-SHA256 tamper detection', () async {
      final key = await HmacSecretKey.generateKey(Hash.sha256);
      final data = utf8.encode('original message');
      final sig = await key.signBytes(data);
      final tampered = utf8.encode('tampered message');
      final ok = await key.verifyBytes(sig, tampered);
      if (ok) throw StateError('tamper not detected');
      return 'tamper correctly rejected';
    }),
    await _test('HMAC raw key export/import', () async {
      final key = await HmacSecretKey.generateKey(Hash.sha256);
      final rawKey = await key.exportRawKey();
      final key2 = await HmacSecretKey.importRawKey(rawKey, Hash.sha256);
      final data = utf8.encode('roundtrip test');
      final sig = await key.signBytes(data);
      final ok = await key2.verifyBytes(sig, data);
      if (!ok) throw StateError('import roundtrip failed');
      return 'keyLen=${rawKey.length}';
    }),
    await _test('HMAC JWK export/import', () async {
      final key = await HmacSecretKey.generateKey(Hash.sha256);
      final jwk = await key.exportJsonWebKey();
      if (jwk['kty'] != 'oct') throw StateError('wrong kty');
      if (jwk['alg'] != 'HS256') throw StateError('wrong alg: ${jwk["alg"]}');
      final key2 = await HmacSecretKey.importJsonWebKey(jwk, Hash.sha256);
      final data = utf8.encode('JWK roundtrip');
      final sig = await key.signBytes(data);
      final ok = await key2.verifyBytes(sig, data);
      if (!ok) throw StateError('JWK roundtrip failed');
      return 'alg=${jwk["alg"]}';
    }),
  ];
}

// ── EC ────────────────────────────────────────────────────────────────────────

Future<List<_TestResult>> _runEc() async {
  return [
    await _test('ECDSA P-256 sign/verify', () async {
      final pair = await EcdsaPrivateKey.generateKey(EllipticCurve.p256);
      final data = utf8.encode('ECDSA P-256 webOS test');
      final sig = await pair.privateKey.signBytes(data, Hash.sha256);
      final ok = await pair.publicKey.verifyBytes(sig, data, Hash.sha256);
      if (!ok) throw StateError('ECDSA P-256 verify failed');
      return 'sig len=${sig.length}';
    }),
    await _test('ECDSA P-384 sign/verify', () async {
      final pair = await EcdsaPrivateKey.generateKey(EllipticCurve.p384);
      final data = utf8.encode('ECDSA P-384 webOS test');
      final sig = await pair.privateKey.signBytes(data, Hash.sha384);
      final ok = await pair.publicKey.verifyBytes(sig, data, Hash.sha384);
      if (!ok) throw StateError('ECDSA P-384 verify failed');
      return 'sig len=${sig.length}';
    }),
    await _test('ECDSA P-521 sign/verify', () async {
      final pair = await EcdsaPrivateKey.generateKey(EllipticCurve.p521);
      final data = utf8.encode('ECDSA P-521 webOS test');
      final sig = await pair.privateKey.signBytes(data, Hash.sha512);
      final ok = await pair.publicKey.verifyBytes(sig, data, Hash.sha512);
      if (!ok) throw StateError('ECDSA P-521 verify failed');
      return 'sig len=${sig.length}';
    }),
    await _test('ECDSA tamper detection', () async {
      final pair = await EcdsaPrivateKey.generateKey(EllipticCurve.p256);
      final data = utf8.encode('original');
      final sig = await pair.privateKey.signBytes(data, Hash.sha256);
      final ok = await pair.publicKey
          .verifyBytes(sig, utf8.encode('tampered'), Hash.sha256);
      if (ok) throw StateError('tamper not detected');
      return 'tamper correctly rejected';
    }),
    await _test('ECDH P-256 derive shared secret', () async {
      final alice = await EcdhPrivateKey.generateKey(EllipticCurve.p256);
      final bob = await EcdhPrivateKey.generateKey(EllipticCurve.p256);
      final aliceSecret = await alice.privateKey.deriveBits(256, bob.publicKey);
      final bobSecret = await bob.privateKey.deriveBits(256, alice.publicKey);
      if (!_bytesEqual(aliceSecret, bobSecret)) {
        throw StateError('ECDH secrets do not match');
      }
      return 'secret: ${_hexShort(aliceSecret)}';
    }),
    await _test('ECDH P-384 derive shared secret', () async {
      final alice = await EcdhPrivateKey.generateKey(EllipticCurve.p384);
      final bob = await EcdhPrivateKey.generateKey(EllipticCurve.p384);
      final aliceSecret = await alice.privateKey.deriveBits(384, bob.publicKey);
      final bobSecret = await bob.privateKey.deriveBits(384, alice.publicKey);
      if (!_bytesEqual(aliceSecret, bobSecret)) {
        throw StateError('ECDH P-384 secrets do not match');
      }
      return 'secret len=${aliceSecret.length}';
    }),
    await _test('ECDSA PKCS8/SPKI export/import roundtrip', () async {
      final pair = await EcdsaPrivateKey.generateKey(EllipticCurve.p256);
      final privBytes = await pair.privateKey.exportPkcs8Key();
      final pubBytes = await pair.publicKey.exportSpkiKey();
      final priv2 =
          await EcdsaPrivateKey.importPkcs8Key(privBytes, EllipticCurve.p256);
      final pub2 =
          await EcdsaPublicKey.importSpkiKey(pubBytes, EllipticCurve.p256);
      final data = utf8.encode('PKCS8/SPKI roundtrip');
      final sig = await priv2.signBytes(data, Hash.sha256);
      final ok = await pub2.verifyBytes(sig, data, Hash.sha256);
      if (!ok) throw StateError('roundtrip verify failed');
      return 'privLen=${privBytes.length} pubLen=${pubBytes.length}';
    }),
    await _test('ECDSA JWK export/import roundtrip', () async {
      final pair = await EcdsaPrivateKey.generateKey(EllipticCurve.p256);
      final privJwk = await pair.privateKey.exportJsonWebKey();
      final pubJwk = await pair.publicKey.exportJsonWebKey();
      if (privJwk['kty'] != 'EC') throw StateError('wrong kty');
      if (privJwk['crv'] != 'P-256') throw StateError('wrong crv');
      final priv2 =
          await EcdsaPrivateKey.importJsonWebKey(privJwk, EllipticCurve.p256);
      final pub2 =
          await EcdsaPublicKey.importJsonWebKey(pubJwk, EllipticCurve.p256);
      final data = utf8.encode('JWK roundtrip');
      final sig = await priv2.signBytes(data, Hash.sha256);
      final ok = await pub2.verifyBytes(sig, data, Hash.sha256);
      if (!ok) throw StateError('JWK roundtrip failed');
      return 'crv=${privJwk["crv"]}';
    }),
  ];
}

// ── KDF ───────────────────────────────────────────────────────────────────────

Future<List<_TestResult>> _runKdf() async {
  return [
    await _test('HKDF-SHA256 deriveBits', () async {
      final ikm = utf8.encode('input key material for HKDF');
      final salt = utf8.encode('webOS salt value');
      final info = utf8.encode('context info');
      final key = await HkdfSecretKey.importRawKey(ikm);
      final derived = await key.deriveBits(256, Hash.sha256, salt, info);
      if (derived.length != 32) throw StateError('wrong length');
      return 'derived: ${_hexShort(derived)}';
    }),
    await _test('HKDF-SHA512 deriveBits', () async {
      final ikm = utf8.encode('another IKM');
      final salt = utf8.encode('different salt');
      final info = utf8.encode('HKDF-SHA512 test');
      final key = await HkdfSecretKey.importRawKey(ikm);
      final derived = await key.deriveBits(512, Hash.sha512, salt, info);
      if (derived.length != 64) throw StateError('wrong length');
      return 'derived len=${derived.length}';
    }),
    await _test('HKDF zero-length salt', () async {
      final ikm = utf8.encode('IKM with empty salt');
      final key = await HkdfSecretKey.importRawKey(ikm);
      final derived = await key.deriveBits(128, Hash.sha256, [], []);
      if (derived.length != 16) throw StateError('wrong length');
      return 'derived: ${_hexShort(derived)}';
    }),
    await _test('PBKDF2-SHA256 deriveBits', () async {
      final password = utf8.encode('mysecretpassword');
      final salt = utf8.encode('webOS PBKDF2 salt');
      final key = await Pbkdf2SecretKey.importRawKey(password);
      final derived = await key.deriveBits(256, Hash.sha256, salt, 10000);
      if (derived.length != 32) throw StateError('wrong length');
      return 'derived: ${_hexShort(derived)}';
    }),
    await _test('PBKDF2-SHA512 deriveBits', () async {
      final password = utf8.encode('anotherpassword');
      final salt = utf8.encode('pbkdf2 sha512 salt');
      final key = await Pbkdf2SecretKey.importRawKey(password);
      final derived = await key.deriveBits(512, Hash.sha512, salt, 1000);
      if (derived.length != 64) throw StateError('wrong length');
      return 'derived len=${derived.length}';
    }),
  ];
}

// ── Key Import/Export ─────────────────────────────────────────────────────────

Future<List<_TestResult>> _runKeyImportExport() async {
  return [
    await _test('AES-CBC raw key round-trip', () async {
      final keyBytes = Uint8List(32);
      fillRandomBytes(keyBytes);
      final key = await AesCbcSecretKey.importRawKey(keyBytes);
      final exported = await key.exportRawKey();
      if (!_bytesEqual(keyBytes, exported)) throw StateError('mismatch');
      return 'keyLen=${keyBytes.length}';
    }),
    await _test('AES-GCM JWK round-trip (A128GCM)', () async {
      final key = await AesGcmSecretKey.generateKey(128);
      final jwk = await key.exportJsonWebKey();
      if (jwk['alg'] != 'A128GCM') throw StateError('wrong alg');
      final key2 = await AesGcmSecretKey.importJsonWebKey(jwk);
      final iv = Uint8List(12);
      fillRandomBytes(iv);
      final pt = utf8.encode('JWK import/export AES-GCM 128');
      final ct = await key.encryptBytes(pt, iv);
      final pt2 = await key2.decryptBytes(ct, iv);
      if (!_bytesEqual(pt, pt2)) throw StateError('roundtrip failed');
      return 'alg=${jwk["alg"]}';
    }),
    await _test('HMAC-SHA1 raw import', () async {
      final keyBytes = Uint8List(20);
      fillRandomBytes(keyBytes);
      final key = await HmacSecretKey.importRawKey(keyBytes, Hash.sha1);
      final data = utf8.encode('sha1 hmac test');
      final sig = await key.signBytes(data);
      final ok = await key.verifyBytes(sig, data);
      if (!ok) throw StateError('verify failed');
      return 'sig len=${sig.length}';
    }),
    await _test('ECDH P-256 raw public key import/export', () async {
      final pair = await EcdhPrivateKey.generateKey(EllipticCurve.p256);
      final rawPub = await pair.publicKey.exportRawKey();
      final pub2 = await EcdhPublicKey.importRawKey(rawPub, EllipticCurve.p256);
      final rawPub2 = await pub2.exportRawKey();
      if (!_bytesEqual(rawPub, rawPub2)) throw StateError('raw pub mismatch');
      return 'rawPubLen=${rawPub.length}';
    }),
  ];
}

// ── All suites ────────────────────────────────────────────────────────────────

Future<List<_TestResult>> _runAll() async {
  final all = <_TestResult>[];
  all.addAll(await _runRandomAndHash());
  all.addAll(await _runAes());
  all.addAll(await _runHmac());
  all.addAll(await _runEc());
  all.addAll(await _runKdf());
  all.addAll(await _runKeyImportExport());
  return all;
}

// ── Byte comparison helper ────────────────────────────────────────────────────

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
