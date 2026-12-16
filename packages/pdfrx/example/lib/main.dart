// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

// pdfrx_webos example — TV-optimised PDF viewer (1920×1080)
//
// Uses pdfrx_webos FFI bindings directly — no pdfrx package dependency.
//
// Layout: dark two-panel UI
//   Left panel  (300 px) — app title, document info, page navigation controls
//   Right panel (fill)   — rendered PDF page (dart:ui Image via RawImage)
//
// Navigation:
//   D-pad Left/Right / Up/Down — previous / next page
//   Back/Escape                — exit
//
// The sample PDF is bundled at assets/sample.pdf.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx_webos/pdfrx_webos.dart';

// ── Logging ───────────────────────────────────────────────────────────────────

// ignore: avoid_print
void _logInfo(String msg) => print('[PDFRX] $msg');
// ignore: avoid_print
void _logError(String msg) => print('[PDFRX][ERR] $msg');

// ── Entry point ───────────────────────────────────────────────────────────────

void main() {
  _logInfo('pdfrx_webos example start');

  try {
    initPdfrxWebos(logInfo: _logInfo, logError: _logError);
  } catch (e) {
    _logError('initPdfrxWebos THREW: $e');
    // Continue — the viewer will show an error state rather than crash.
  }

  runApp(const PdfrxWebOSApp());
}

// ── App ───────────────────────────────────────────────────────────────────────

class PdfrxWebOSApp extends StatelessWidget {
  const PdfrxWebOSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'pdfrx webOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D0D0D),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E90FF),
          brightness: Brightness.dark,
        ),
      ),
      home: const PdfViewerScreen(),
    );
  }
}

// ── Main screen ───────────────────────────────────────────────────────────────

class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({super.key});

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  static const _kAssetPath = 'assets/sample.pdf';

  PdfiumDocument? _doc;
  int _currentPage = 0; // 0-based index
  int _totalPages = 0;

  // Rendered image for the current page
  ui.Image? _pageImage;
  bool _rendering = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadDocument();
  }

  // ── Document loading ────────────────────────────────────────────────────

  Future<void> _loadDocument() async {
    try {
      final bytes = await rootBundle.load(_kAssetPath);
      final doc = PdfiumDocument.load(bytes.buffer.asUint8List());
      if (!mounted) {
        doc.close();
        return;
      }
      setState(() {
        _doc = doc;
        _totalPages = doc.pageCount;
        _currentPage = 0;
      });
      _logInfo('PDF loaded: $_totalPages pages');
      await _renderPage(0);
    } catch (e) {
      _logError('Failed to load PDF: $e');
      if (mounted) setState(() => _errorMessage = e.toString());
    }
  }

  // ── Page rendering ──────────────────────────────────────────────────────

  Future<void> _renderPage(int pageIndex) async {
    final doc = _doc;
    if (doc == null || _rendering) return;

    setState(() => _rendering = true);

    try {
      final page = doc.openPage(pageIndex);

      // Scale to fill the viewer area (1620 px wide — 1920 minus 300 px panel)
      const viewerWidth = 1620.0;
      final scale = viewerWidth / page.width;
      final renderW = viewerWidth.round();
      final renderH = (page.height * scale).round();

      final image = await page.render(width: renderW, height: renderH);
      page.close();

      if (!mounted) {
        image.dispose();
        return;
      }

      final old = _pageImage;
      setState(() {
        _pageImage = image;
        _currentPage = pageIndex;
        _rendering = false;
      });
      old?.dispose();

      _logInfo(
        'Rendered page ${pageIndex + 1}/$_totalPages '
        '(${renderW}×${renderH}px)',
      );
    } catch (e) {
      _logError('Render failed page $pageIndex: $e');
      if (mounted) setState(() => _rendering = false);
    }
  }

  // ── Navigation ──────────────────────────────────────────────────────────

  void _goToPreviousPage() {
    if (_currentPage > 0) _renderPage(_currentPage - 1);
  }

  void _goToNextPage() {
    if (_currentPage < _totalPages - 1) _renderPage(_currentPage + 1);
  }

  // ── D-pad ───────────────────────────────────────────────────────────────

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowUp:
        _goToPreviousPage();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
      case LogicalKeyboardKey.arrowDown:
        _goToNextPage();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
      case LogicalKeyboardKey.goBack:
        exit(0);
    }
    return KeyEventResult.ignored;
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // 1-based page number for display
    final displayPage = _totalPages > 0 ? _currentPage + 1 : 0;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        body: Row(
          children: [
            _ControlPanel(
              currentPage: displayPage,
              totalPages: _totalPages,
              onPreviousPage: _goToPreviousPage,
              onNextPage: _goToNextPage,
            ),
            const VerticalDivider(width: 1, color: Color(0xFF2A2A2A)),
            Expanded(child: _buildViewer()),
          ],
        ),
      ),
    );
  }

  Widget _buildViewer() {
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Error: $_errorMessage',
            style: const TextStyle(color: Colors.redAccent, fontSize: 16),
          ),
        ),
      );
    }

    if (_pageImage == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      children: [
        // Page image — fills the right panel, letterboxed
        Center(child: RawImage(image: _pageImage, fit: BoxFit.contain)),
        // Page badge (bottom-right corner)
        if (_totalPages > 0)
          Positioned(
            right: 16,
            bottom: 16,
            child: _PageBadge(current: _currentPage + 1, total: _totalPages),
          ),
        // Rendering spinner overlay
        if (_rendering)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x66000000),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _pageImage?.dispose();
    _doc?.close();
    super.dispose();
  }
}

// ── Control panel (left sidebar) ──────────────────────────────────────────────

class _ControlPanel extends StatelessWidget {
  const _ControlPanel({
    required this.currentPage,
    required this.totalPages,
    required this.onPreviousPage,
    required this.onNextPage,
  });

  final int currentPage;
  final int totalPages;
  final VoidCallback onPreviousPage;
  final VoidCallback onNextPage;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 300,
      color: const Color(0xFF111111),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // App title
          const Text(
            'pdfrx',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E90FF),
              letterSpacing: 1.2,
            ),
          ),
          const Text(
            'webOS PDF Viewer',
            style: TextStyle(fontSize: 14, color: Colors.white54),
          ),
          const SizedBox(height: 40),

          // Document info
          const _SectionLabel('Document'),
          const SizedBox(height: 8),
          const _InfoRow(label: 'File', value: 'sample.pdf'),
          const SizedBox(height: 4),
          _InfoRow(label: 'Pages', value: totalPages > 0 ? '$totalPages' : '—'),
          const SizedBox(height: 40),

          // Page navigation
          const _SectionLabel('Navigation'),
          const SizedBox(height: 16),
          _PageCounter(current: currentPage, total: totalPages),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _NavButton(
                  icon: Icons.chevron_left,
                  label: 'Prev',
                  enabled: currentPage > 1,
                  onPressed: onPreviousPage,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NavButton(
                  icon: Icons.chevron_right,
                  label: 'Next',
                  enabled: currentPage < totalPages,
                  onPressed: onNextPage,
                ),
              ),
            ],
          ),
          const SizedBox(height: 40),

          // D-pad hints
          const _SectionLabel('Remote Control'),
          const SizedBox(height: 12),
          const _KeyHint(keyLabel: '◀ ▶', action: 'Previous / Next page'),
          const _KeyHint(keyLabel: '▲ ▼', action: 'Previous / Next page'),
          const _KeyHint(keyLabel: 'Back', action: 'Exit'),

          const Spacer(),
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
        color: Color(0xFF1E90FF),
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
          width: 52,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: Colors.white38),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 13, color: Colors.white70),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _PageCounter extends StatelessWidget {
  const _PageCounter({required this.current, required this.total});
  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Column(
        children: [
          Text(
            total > 0 ? '$current' : '—',
            style: const TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              height: 1.0,
            ),
          ),
          Text(
            total > 0 ? 'of $total' : 'loading…',
            style: const TextStyle(fontSize: 13, color: Colors.white38),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF1E90FF),
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFF2A2A2A),
        disabledForegroundColor: Colors.white24,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    );
  }
}

class _KeyHint extends StatelessWidget {
  const _KeyHint({required this.keyLabel, required this.action});
  final String keyLabel;
  final String action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF222222),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF3A3A3A)),
            ),
            child: Text(
              keyLabel,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white70,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              action,
              style: const TextStyle(fontSize: 12, color: Colors.white38),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageBadge extends StatelessWidget {
  const _PageBadge({required this.current, required this.total});
  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xAA000000),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$current / $total',
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
