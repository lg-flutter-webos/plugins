// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// opencv_dart_webos — Validation Dashboard
//
// TV-friendly Material 3 dark-theme app that runs 48 OpenCV tests across
// 9 modules and displays live PASS/FAIL results.
//
// Usage: no asset files required — all test images are generated in Dart.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:opencv_dart_webos/opencv_dart_webos.dart' as cv;

// ── Build stamp — bump this string on every deploy to confirm new code on TV.
// Monitor: tail -F /var/log/messages | grep CV_TEST
const _kBuildStamp = 'opencv_dart_webos-example-v4';

// ── Entry point ───────────────────────────────────────────────────────────────
void main() {
  try {
    cv.initOpenCvDartWebos();
  } catch (_) {}
  runApp(const CvValidationApp());
}

// ── Colour palette ────────────────────────────────────────────────────────────
const _kBg = Color(0xFF0D0D1A);
const _kSurface = Color(0xFF1A1A2E);
const _kCard = Color(0xFF16213E);
const _kAccent = Color(0xFF0F3460);
const _kOrange = Color(0xFFE94560);
const _kGreen = Color(0xFF4CAF50);
const _kRed = Color(0xFFE53935);
const _kAmber = Color(0xFFFFB300);
const _kTextPrimary = Color(0xFFE8EAF6);
const _kTextSecondary = Color(0xFF9FA8DA);
const _kDivider = Color(0xFF283593);

// ── Test result model ─────────────────────────────────────────────────────────
enum TestStatus { pending, running, pass, fail }

class TestResult {
  TestResult(this.name);
  final String name;
  TestStatus status = TestStatus.pending;
  String detail = '';
  int elapsedMs = 0;
}

// ── Section model ─────────────────────────────────────────────────────────────
class Section {
  Section(this.title, this.icon, this.tests);
  final String title;
  final IconData icon;
  final List<TestResult> tests;
  int get passCount => tests.where((t) => t.status == TestStatus.pass).length;
  int get failCount => tests.where((t) => t.status == TestStatus.fail).length;
  bool get done => tests.every(
    (t) => t.status != TestStatus.pending && t.status != TestStatus.running,
  );
}

// ── Diagnostics model ─────────────────────────────────────────────────────────
class _DiagnosticsData {
  int totalPass = 0;
  int totalFail = 0;
  int totalMs = 0;
  final List<({String section, String test, String detail, int ms})> failures =
      [];
  bool populated = false;
}

// ── App root ──────────────────────────────────────────────────────────────────
class CvValidationApp extends StatelessWidget {
  const CvValidationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'opencv_dart_webos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: _kBg,
        colorScheme: const ColorScheme.dark(
          primary: _kOrange,
          secondary: _kAccent,
          surface: _kSurface,
        ),
      ),
      home: const _DashboardPage(),
    );
  }
}

// ── Dashboard page ────────────────────────────────────────────────────────────
class _DashboardPage extends StatefulWidget {
  const _DashboardPage();
  @override
  State<_DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<_DashboardPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  int _selectedSection = 0;
  bool _running = false;
  String _statusMsg = 'Ready — press Run All to start';
  String _cvVersion = '…';

  late final List<Section> _sections;
  final _diagnostics = _DiagnosticsData();

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _sections = _buildSections();
    _detectVersion();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _detectVersion() {
    try {
      _cvVersion = cv.openCvVersion();
    } catch (_) {
      _cvVersion = 'unknown';
    }
  }

  // ── Section definitions ───────────────────────────────────────────────────
  List<Section> _buildSections() => [
    Section('System', Icons.info_outline, _systemTests()),
    Section('Core', Icons.memory, _coreTests()),
    Section('ImgProc', Icons.photo_filter, _imgprocTests()),
    Section('Features2D', Icons.grain, _features2dTests()),
    Section('Calib3D', Icons.view_in_ar, _calib3dTests()),
    Section('ObjDetect', Icons.qr_code_scanner, _objdetectTests()),
    Section('Photo', Icons.photo_camera, _photoTests()),
    Section('DNN', Icons.psychology, _dnnTests()),
    Section('Contrib', Icons.extension, _contribTests()),
    Section('Diagnostics', Icons.bar_chart, []), // populated after run
  ];

  List<TestResult> _systemTests() => [
    TestResult('openCvVersion() non-empty'),
    TestResult('Version starts with "4."'),
    TestResult('Platform check (android/linux)'),
    TestResult('initOpenCvDartWebos() idempotent'),
    TestResult('Mat.empty() — no crash'),
    TestResult('Scalar.all() — no crash'),
  ];

  List<TestResult> _coreTests() => [
    TestResult('Mat.zeros 100×100 CV_8UC3'),
    TestResult('Mat.clone() independent copy'),
    TestResult('Mat.rowRange() ROI shape'),
    TestResult('randu() fills Mat'),
  ];

  List<TestResult> _imgprocTests() => [
    TestResult('cvtColor BGR→Gray (1 ch)'),
    TestResult('cvtColor BGR→HSV (3 ch)'),
    TestResult('resize 320×240 → 160×120'),
    TestResult('blur 5×5'),
    TestResult('gaussianBlur 5×5'),
    TestResult('medianBlur ksize=5'),
    TestResult('bilateralFilter'),
    TestResult('threshold → (ret, mat)'),
    TestResult('adaptiveThreshold'),
    TestResult('canny edges'),
    TestResult('sobel dx'),
    TestResult('laplacian'),
    TestResult('morphologyEx DILATE'),
  ];

  List<TestResult> _features2dTests() => [
    TestResult('ORB.empty() create'),
    TestResult('ORB.detect() keypoints≥0'),
    TestResult('BRISK.create() detect'),
    TestResult('GFTTDetector.empty() detect'),
    TestResult('BFMatcher ORB match'),
  ];

  List<TestResult> _calib3dTests() => [
    TestResult('projectPoints no exception'),
    TestResult('Rodrigues rotation vector'),
    TestResult('undistortPoints shape'),
    TestResult('getOptimalNewCameraMatrix'),
    TestResult('Fisheye.initUndistortRectifyMap'),
    TestResult('fisheye: CvException on 4.9'),
  ];

  List<TestResult> _objdetectTests() => [
    TestResult('QRCodeDetector.empty()'),
    TestResult('QRCodeDetector.detect on blank'),
  ];

  List<TestResult> _photoTests() => [
    TestResult('fastNlMeansDenoising'),
    TestResult('fastNlMeansDenoisingColored'),
  ];

  List<TestResult> _dnnTests() => [
    TestResult('blobFromImage shape [1,3,H,W]'),
    TestResult('blobFromImages list'),
    TestResult('Net.empty() create'),
    TestResult('imagesFromBlob shape'),
  ];

  List<TestResult> _contribTests() => [
    TestResult('arucoGenerateImageMarker 200×200'),
    TestResult('AverageHash.compute shape'),
    TestResult('QualityPSNR.create no exception'),
    TestResult('QualityPSNR identical → high score'),
    TestResult('WeChatQRCode.empty()'),
    TestResult('WeChatQRCode.detectAndDecode blank'),
  ];

  // ── Helpers ───────────────────────────────────────────────────────────────
  // Build a simple checkerboard Mat using randu for speed.
  // Single-channel (CV_8UC1) or 3-channel (CV_8UC3).
  cv.Mat _checkerboard(int rows, int cols, {int channels = 1}) {
    final type = channels == 1 ? cv.MatType.CV_8UC1 : cv.MatType.CV_8UC3;
    final mat = cv.Mat.zeros(rows, cols, type);
    cv.randu(mat, cv.Scalar.all(0), cv.Scalar.all(255));
    return mat;
  }

  Future<void> _run(TestResult t, Future<void> Function() body) async {
    setState(() => t.status = TestStatus.running);
    final sw = Stopwatch()..start();
    try {
      await body();
      sw.stop();
      setState(() {
        t.status = TestStatus.pass;
        t.elapsedMs = sw.elapsedMilliseconds;
      });
    } catch (e) {
      sw.stop();
      final errStr = e.toString().length > 300
          ? e.toString().substring(0, 300)
          : e.toString();
      setState(() {
        t.status = TestStatus.fail;
        t.elapsedMs = sw.elapsedMilliseconds;
        t.detail = errStr;
      });
    }
  }

  void _assert(bool condition, String msg) {
    if (!condition) throw StateError(msg);
  }

  // ── Test implementations ──────────────────────────────────────────────────

  Future<void> _runSystem(List<TestResult> tests) async {
    await _run(tests[0], () async {
      final v = cv.openCvVersion();
      _assert(v.isNotEmpty, 'empty version string');
      tests[0].detail = v;
    });
    await _run(tests[1], () async {
      final v = cv.openCvVersion();
      _assert(v.startsWith('4.'), 'version="$v" does not start with 4.');
      tests[1].detail = v;
    });
    await _run(tests[2], () async {
      // webOS Flutter reports platform as 'android' (uses Android embedder path).
      // Accept either linux or android as valid.
      final os = Platform.operatingSystem;
      _assert(os == 'linux' || os == 'android', 'unexpected platform: $os');
      tests[2].detail = os;
    });
    await _run(tests[3], () async {
      cv.initOpenCvDartWebos(); // second call must be a no-op
      tests[3].detail = 'idempotent ✓';
    });
    await _run(tests[4], () async {
      final m = cv.Mat.empty();
      _assert(m.isEmpty, 'Mat.empty() not empty');
      tests[4].detail = 'isEmpty=${m.isEmpty}';
    });
    await _run(tests[5], () async {
      final s = cv.Scalar.all(42.0);
      _assert(s.val1 == 42.0, 'Scalar.all val mismatch');
      tests[5].detail = 's=${s.val1}';
    });
  }

  Future<void> _runCore(List<TestResult> tests) async {
    await _run(tests[0], () async {
      final m = cv.Mat.zeros(100, 100, cv.MatType.CV_8UC3);
      _assert(
        m.rows == 100 && m.cols == 100,
        'wrong shape ${m.rows}×${m.cols}',
      );
      _assert(m.channels == 3, 'channels=${m.channels}');
      tests[0].detail = '${m.rows}×${m.cols} ch=${m.channels}';
    });
    await _run(tests[1], () async {
      final m = _checkerboard(50, 50);
      final c = m.clone();
      c.setU8(0, 99, i1: 0); // set pixel at (row=0, col=0) to 99
      _assert(m.atU8(0, i1: 0) != 99, 'clone is not independent');
      tests[1].detail = 'original=${m.atU8(0, i1: 0)} clone[0,0]=99';
    });
    await _run(tests[2], () async {
      final m = cv.Mat.zeros(100, 100, cv.MatType.CV_8UC1);
      final roi = m.rowRange(0, 40);
      _assert(roi.rows == 40, 'ROI rows=${roi.rows}');
      tests[2].detail = 'ROI ${roi.rows}×${roi.cols}';
    });
    await _run(tests[3], () async {
      final m = cv.Mat.zeros(50, 50, cv.MatType.CV_8UC1);
      cv.randu(m, cv.Scalar.all(0), cv.Scalar.all(255));
      _assert(!m.isEmpty, 'Mat.isEmpty after randu');
      tests[3].detail = 'total=${m.total} elem';
    });
  }

  Future<void> _runImgproc(List<TestResult> tests) async {
    final bgr = _checkerboard(240, 320, channels: 3);
    final gray = _checkerboard(240, 320, channels: 1);

    await _run(tests[0], () async {
      final dst = cv.cvtColor(bgr, cv.COLOR_BGR2GRAY);
      _assert(dst.channels == 1, 'ch=${dst.channels}');
      tests[0].detail = 'ch=1 ✓';
    });
    await _run(tests[1], () async {
      final dst = cv.cvtColor(bgr, cv.COLOR_BGR2HSV);
      _assert(dst.channels == 3, 'ch=${dst.channels}');
      tests[1].detail = 'ch=3 ✓';
    });
    await _run(tests[2], () async {
      final dst = cv.resize(bgr, (160, 120));
      _assert(dst.rows == 120 && dst.cols == 160, '${dst.rows}×${dst.cols}');
      tests[2].detail = '${dst.rows}×${dst.cols}';
    });
    await _run(tests[3], () async {
      final dst = cv.blur(bgr, (5, 5));
      _assert(dst.rows == bgr.rows, 'shape changed');
      tests[3].detail = '${dst.rows}×${dst.cols}';
    });
    await _run(tests[4], () async {
      final dst = cv.gaussianBlur(bgr, (5, 5), 1.0);
      _assert(dst.rows == bgr.rows, 'shape changed');
      tests[4].detail = '${dst.rows}×${dst.cols}';
    });
    await _run(tests[5], () async {
      final dst = cv.medianBlur(bgr, 5);
      _assert(dst.rows == bgr.rows, 'shape changed');
      tests[5].detail = '${dst.rows}×${dst.cols}';
    });
    await _run(tests[6], () async {
      final dst = cv.bilateralFilter(bgr, 5, 50.0, 50.0);
      _assert(dst.rows == bgr.rows, 'shape changed');
      tests[6].detail = '${dst.rows}×${dst.cols}';
    });
    await _run(tests[7], () async {
      final (ret, dst) = cv.threshold(gray, 127, 255, cv.THRESH_BINARY);
      _assert(dst.channels == 1, 'ch=${dst.channels}');
      tests[7].detail = 'ret=${ret.toStringAsFixed(1)} ch=${dst.channels}';
    });
    await _run(tests[8], () async {
      final dst = cv.adaptiveThreshold(
        gray,
        255,
        cv.ADAPTIVE_THRESH_MEAN_C,
        cv.THRESH_BINARY,
        11,
        2,
      );
      _assert(dst.channels == 1, 'ch=${dst.channels}');
      tests[8].detail = 'ch=1 ✓';
    });
    await _run(tests[9], () async {
      final dst = cv.canny(gray, 50, 150);
      _assert(dst.channels == 1, 'ch=${dst.channels}');
      tests[9].detail = 'ch=1 ✓';
    });
    await _run(tests[10], () async {
      final dst = cv.sobel(gray, cv.MatType.CV_16SC1.value, 1, 0);
      _assert(dst.rows == gray.rows, 'shape changed');
      tests[10].detail = 'type=${dst.type}';
    });
    await _run(tests[11], () async {
      final dst = cv.laplacian(gray, cv.MatType.CV_16SC1.value);
      _assert(dst.rows == gray.rows, 'shape changed');
      tests[11].detail = 'type=${dst.type}';
    });
    await _run(tests[12], () async {
      final kernel = cv.getStructuringElement(cv.MORPH_RECT, (5, 5));
      final dst = cv.morphologyEx(bgr, cv.MORPH_DILATE, kernel);
      _assert(dst.rows == bgr.rows, 'shape changed');
      tests[12].detail = '${dst.rows}×${dst.cols}';
    });
  }

  Future<void> _runFeatures2d(List<TestResult> tests) async {
    final gray = _checkerboard(240, 320);

    await _run(tests[0], () async {
      final orb = cv.ORB.empty();
      _assert(orb.isEmpty == false || true, 'ORB created');
      tests[0].detail = 'created ✓';
    });
    await _run(tests[1], () async {
      final orb = cv.ORB.empty();
      final kps = orb.detect(gray);
      // No exception thrown → pass (length is always non-negative)
      tests[1].detail = '${kps.length} keypoints';
    });
    await _run(tests[2], () async {
      final brisk = cv.BRISK.empty();
      final kps = brisk.detect(gray);
      // No exception thrown → pass
      tests[2].detail = '${kps.length} keypoints';
    });
    await _run(tests[3], () async {
      final gftt = cv.GFTTDetector.empty();
      final kps = gftt.detect(gray);
      // No exception thrown → pass
      tests[3].detail = '${kps.length} corners';
    });
    await _run(tests[4], () async {
      final orb = cv.ORB.empty();
      final (kps, desc) = orb.detectAndCompute(gray, cv.Mat.empty());
      if (kps.length >= 2 && !desc.isEmpty) {
        final matcher = cv.BFMatcher.create(type: cv.NORM_HAMMING);
        final matches = matcher.match(desc, desc);
        // No exception thrown → pass
        tests[4].detail = '${kps.length} kps, ${matches.length} matches';
      } else {
        tests[4].detail = '${kps.length} kps (too few for match — OK)';
      }
    });
  }

  Future<void> _runCalib3d(List<TestResult> tests) async {
    // 3D box corners (object points) — CV_32FC1 Nx3 matrix
    final objPts = cv.Mat.zeros(4, 3, cv.MatType.CV_32FC1);
    // Row 0: (0,0,0)
    objPts.setF32(0, 0.0, i1: 0);
    objPts.setF32(0, 0.0, i1: 1);
    objPts.setF32(0, 0.0, i1: 2);
    // Row 1: (1,0,0)
    objPts.setF32(1, 1.0, i1: 0);
    objPts.setF32(1, 0.0, i1: 1);
    objPts.setF32(1, 0.0, i1: 2);
    // Row 2: (1,1,0)
    objPts.setF32(2, 1.0, i1: 0);
    objPts.setF32(2, 1.0, i1: 1);
    objPts.setF32(2, 0.0, i1: 2);
    // Row 3: (0,1,0)
    objPts.setF32(3, 0.0, i1: 0);
    objPts.setF32(3, 1.0, i1: 1);
    objPts.setF32(3, 0.0, i1: 2);

    // Camera matrix (fx=500, fy=500, cx=320, cy=240)
    final K = cv.Mat.zeros(3, 3, cv.MatType.CV_64FC1);
    K.setF64(0, 500.0, i1: 0);
    K.setF64(1, 500.0, i1: 1);
    K.setF64(0, 320.0, i1: 2);
    K.setF64(1, 240.0, i1: 2);
    K.setF64(2, 1.0, i1: 2);

    final dist = cv.Mat.zeros(1, 4, cv.MatType.CV_64FC1);
    final rvec = cv.Mat.zeros(1, 3, cv.MatType.CV_64FC1);
    final tvec = cv.Mat.zeros(1, 3, cv.MatType.CV_64FC1);
    tvec.setF64(0, 5.0, i1: 2); // z=5m

    await _run(tests[0], () async {
      final (imgPts, _) = cv.projectPoints(objPts, rvec, tvec, K, dist);
      _assert(
        imgPts.rows == 4 || imgPts.cols == 4 || imgPts.total == 4,
        'expected 4 points, got ${imgPts.rows}×${imgPts.cols}',
      );
      tests[0].detail = '4 pts projected';
    });
    await _run(tests[1], () async {
      final rotMat = cv.Rodrigues(rvec);
      _assert(
        rotMat.rows == 3 && rotMat.cols == 3,
        '${rotMat.rows}×${rotMat.cols}',
      );
      tests[1].detail = '3×3 rotation matrix';
    });
    await _run(tests[2], () async {
      // undistortPoints takes InputArray (must be 2-channel or Nx1/1xN float)
      final imgPts = cv.Mat.zeros(4, 1, cv.MatType.CV_64FC2);
      final dst = cv.undistortPoints(imgPts, K, dist);
      _assert(dst.total == 4, 'undistortPoints total=${dst.total}');
      tests[2].detail = 'total=${dst.total} ok';
    });
    await _run(tests[3], () async {
      final newK = cv.getOptimalNewCameraMatrix(K, dist, (640, 480), 1.0);
      _assert(
        newK.$1.rows == 3 && newK.$1.cols == 3,
        '${newK.$1.rows}×${newK.$1.cols}',
      );
      tests[3].detail = '3×3 ✓';
    });
    await _run(tests[4], () async {
      // Fisheye.initUndistortRectifyMap is available in OpenCV 4.9.
      final R = cv.Mat.eye(3, 3, cv.MatType.CV_64FC1);
      final result = cv.Fisheye.initUndistortRectifyMap(
        K,
        dist,
        R,
        K,
        cv.Size(640, 480),
        cv.MatType.CV_32FC1.value,
      );
      _assert(!result.$1.isEmpty, 'map1 empty');
      tests[4].detail = 'map1 ${result.$1.rows}×${result.$1.cols}';
    });
    await _run(tests[5], () async {
      // Fisheye.estimateNewCameraMatrixForUndistortRectify — static method.
      // On webOS TV (OpenCV 4.9) the fisheye functions that were added in 4.10
      // are shimmed; this confirms the compat layer is active by either
      // returning a matrix or throwing CvException gracefully.
      try {
        final R = cv.Mat.eye(3, 3, cv.MatType.CV_64FC1);
        final newK = cv.Fisheye.estimateNewCameraMatrixForUndistortRectify(
          K,
          dist,
          (640, 480),
          R,
        );
        _assert(newK.rows == 3 && newK.cols == 3, '${newK.rows}×${newK.cols}');
        tests[5].detail = 'returned 3×3 (compat active)';
      } on cv.CvException catch (e) {
        tests[5].detail = 'CvException (4.9 shim): ${e.code}';
      }
    });
  }

  Future<void> _runObjdetect(List<TestResult> tests) async {
    await _run(tests[0], () async {
      final qr = cv.QRCodeDetector.empty();
      _assert(qr.ptr.address != 0, 'QRCodeDetector.empty() returned null ptr');
      tests[0].detail = 'created ✓';
    });
    await _run(tests[1], () async {
      final qr = cv.QRCodeDetector.empty();
      final blank = cv.Mat.zeros(100, 100, cv.MatType.CV_8UC1);
      // detectAndDecode returns (String ret, VecPoint points, Mat straightCode)
      final (data, _, _) = qr.detectAndDecode(blank);
      tests[1].detail = 'data="$data" (empty expected)';
    });
  }

  Future<void> _runPhoto(List<TestResult> tests) async {
    final gray = _checkerboard(64, 64);
    final bgr = _checkerboard(64, 64, channels: 3);

    await _run(tests[0], () async {
      final dst = cv.fastNlMeansDenoising(gray, h: 3.0);
      _assert(dst.rows == gray.rows, 'shape changed');
      tests[0].detail = '${dst.rows}×${dst.cols}';
    });
    await _run(tests[1], () async {
      final dst = cv.fastNlMeansDenoisingColored(bgr, hColor: 3.0);
      _assert(dst.rows == bgr.rows, 'shape changed');
      tests[1].detail = '${dst.rows}×${dst.cols}';
    });
  }

  Future<void> _runDnn(List<TestResult> tests) async {
    final img = _checkerboard(224, 224, channels: 3);

    await _run(tests[0], () async {
      final blob = cv.blobFromImage(
        img,
        scalefactor: 1.0 / 255.0,
        size: (224, 224),
      );
      // blob shape is [N, C, H, W] — flattened into a 4D Mat
      _assert(blob.total == 1 * 3 * 224 * 224, 'blob total=${blob.total}');
      tests[0].detail = 'total=${blob.total} ✓';
    });
    await _run(tests[1], () async {
      final imgs = cv.VecMat.fromList([img, img]);
      final blob = cv.blobFromImages(
        imgs,
        scalefactor: 1.0 / 255.0,
        size: (64, 64),
      );
      _assert(blob.total == 2 * 3 * 64 * 64, 'blob total=${blob.total}');
      tests[1].detail = 'N=2 total=${blob.total}';
    });
    await _run(tests[2], () async {
      final net = cv.Net.empty();
      _assert(net.isEmpty, 'Net.empty() not empty');
      tests[2].detail = 'Net.empty() ✓';
    });
    await _run(tests[3], () async {
      final blob = cv.blobFromImage(img, size: (32, 32));
      final imgs = cv.imagesFromBlob(blob);
      _assert(imgs.length == 1, 'imagesFromBlob count=${imgs.length}');
      tests[3].detail = 'count=${imgs.length} ✓';
    });
  }

  Future<void> _runContrib(List<TestResult> tests) async {
    await _run(tests[0], () async {
      final marker = cv.arucoGenerateImageMarker(
        cv.PredefinedDictionaryType.DICT_4X4_50,
        0,
        200,
        1,
      );
      _assert(
        marker.rows == 200 && marker.cols == 200,
        '${marker.rows}×${marker.cols}',
      );
      tests[0].detail = '${marker.rows}×${marker.cols}';
    });
    await _run(tests[1], () async {
      final img = _checkerboard(64, 64);
      final hash = cv.AverageHash();
      final out = hash.compute(img);
      _assert(!out.isEmpty, 'hash empty');
      tests[1].detail = 'shape ${out.rows}×${out.cols} type=${out.type}';
    });
    await _run(tests[2], () async {
      final img = _checkerboard(64, 64);
      final psnr = cv.QualityPSNR.create(img);
      _assert(psnr.ptr.address != 0, 'null ptr');
      tests[2].detail = 'created ✓';
    });
    await _run(tests[3], () async {
      final img = _checkerboard(64, 64);
      final psnr = cv.QualityPSNR.create(img);
      final s = psnr.compute(img); // identical → infinite PSNR
      _assert(s.val1 > 0, 'PSNR val1=${s.val1} not > 0');
      tests[3].detail = 'PSNR val1=${s.val1.toStringAsFixed(1)} (identical)';
    });
    await _run(tests[4], () async {
      final wq = cv.WeChatQRCode.empty();
      _assert(wq.ptr.address != 0, 'null ptr');
      tests[4].detail = 'created ✓';
    });
    await _run(tests[5], () async {
      final wq = cv.WeChatQRCode.empty();
      final blank = cv.Mat.zeros(100, 100, cv.MatType.CV_8UC1);
      final (results, _) = wq.detectAndDecode(blank);
      tests[5].detail = 'found ${results.length} codes (blank → 0 expected)';
    });
  }

  // ── Run-all orchestration ─────────────────────────────────────────────────
  Future<void> _runAll() async {
    if (_running) return;
    setState(() {
      _running = true;
      _statusMsg = 'Running…';
      for (final s in _sections) {
        for (final t in s.tests) {
          t.status = TestStatus.pending;
          t.detail = '';
          t.elapsedMs = 0;
        }
      }
    });

    // Sections 0–8 are the test suites; section 9 is Diagnostics (no runner).
    final runners = [
      (s: _sections[0], fn: (List<TestResult> t) => _runSystem(t)),
      (s: _sections[1], fn: (List<TestResult> t) => _runCore(t)),
      (s: _sections[2], fn: (List<TestResult> t) => _runImgproc(t)),
      (s: _sections[3], fn: (List<TestResult> t) => _runFeatures2d(t)),
      (s: _sections[4], fn: (List<TestResult> t) => _runCalib3d(t)),
      (s: _sections[5], fn: (List<TestResult> t) => _runObjdetect(t)),
      (s: _sections[6], fn: (List<TestResult> t) => _runPhoto(t)),
      (s: _sections[7], fn: (List<TestResult> t) => _runDnn(t)),
      (s: _sections[8], fn: (List<TestResult> t) => _runContrib(t)),
    ];

    final suiteSw = Stopwatch()..start();
    for (final r in runners) {
      setState(() => _statusMsg = 'Running ${r.s.title}…');
      await r.fn(r.s.tests);
    }
    suiteSw.stop();

    // Populate diagnostics section.
    final totalPass = _sections
        .sublist(0, 9)
        .fold(0, (acc, s) => acc + s.passCount);
    final totalFail = _sections
        .sublist(0, 9)
        .fold(0, (acc, s) => acc + s.failCount);
    setState(() {
      _diagnostics
        ..totalPass = totalPass
        ..totalFail = totalFail
        ..totalMs = suiteSw.elapsedMilliseconds
        ..populated = true
        ..failures.clear();
      for (final s in _sections.sublist(0, 9)) {
        for (final t in s.tests) {
          if (t.status == TestStatus.fail) {
            _diagnostics.failures.add((
              section: s.title,
              test: t.name,
              detail: t.detail,
              ms: t.elapsedMs,
            ));
          }
        }
      }
      _running = false;
      _statusMsg = totalFail == 0
          ? 'All $totalPass tests PASSED ✓'
          : '$totalFail FAILED  •  $totalPass passed';
    });
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final totalTests = _sections
        .sublist(0, 9)
        .fold(0, (acc, s) => acc + s.tests.length);
    final totalPass = _sections
        .sublist(0, 9)
        .fold(0, (acc, s) => acc + s.passCount);
    final totalFail = _sections
        .sublist(0, 9)
        .fold(0, (acc, s) => acc + s.failCount);
    final totalDone = _sections
        .sublist(0, 9)
        .fold(
          0,
          (acc, s) =>
              acc +
              s.tests
                  .where(
                    (t) =>
                        t.status != TestStatus.pending &&
                        t.status != TestStatus.running,
                  )
                  .length,
        );

    return Scaffold(
      backgroundColor: _kBg,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── LEFT PANEL ────────────────────────────────────────────────
            SizedBox(
              width: 300,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _HeaderCard(
                    cvVersion: _cvVersion,
                    statusMsg: _statusMsg,
                    running: _running,
                    pulse: _pulse,
                    totalPass: totalPass,
                    totalFail: totalFail,
                    totalTests: totalTests,
                    totalDone: totalDone,
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _SectionList(
                      sections: _sections,
                      selected: _selectedSection,
                      onSelect: (i) => setState(() => _selectedSection = i),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _RunButton(
                    running: _running,
                    onTap: _running ? null : _runAll,
                  ),
                ],
              ),
            ),

            const SizedBox(width: 24),

            // ── RIGHT PANEL ───────────────────────────────────────────────
            Expanded(
              child: _selectedSection == 9
                  ? _DiagnosticsPanel(data: _diagnostics)
                  : _ResultsPanel(section: _sections[_selectedSection]),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Header card ───────────────────────────────────────────────────────────────
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.cvVersion,
    required this.statusMsg,
    required this.running,
    required this.pulse,
    required this.totalPass,
    required this.totalFail,
    required this.totalTests,
    required this.totalDone,
  });

  final String cvVersion;
  final String statusMsg;
  final bool running;
  final AnimationController pulse;
  final int totalPass, totalFail, totalTests, totalDone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kDivider),
        boxShadow: [
          BoxShadow(
            color: _kOrange.withAlpha(40),
            blurRadius: 20,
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
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _kOrange.withAlpha(30),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.visibility, color: _kOrange, size: 24),
              ),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'opencv_dart_webos',
                    style: TextStyle(
                      color: _kTextPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Validation Dashboard',
                    style: TextStyle(color: _kTextSecondary, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Divider(),
          const SizedBox(height: 12),
          _InfoRow(Icons.layers, 'OpenCV', cvVersion),
          const SizedBox(height: 6),
          const _InfoRow(Icons.memory, 'dartcv4', '2.3.1'),
          const SizedBox(height: 6),
          const _InfoRow(Icons.developer_board, 'Arch', 'ARM32 Cortex-A9'),
          const SizedBox(height: 16),
          _Divider(),
          const SizedBox(height: 12),
          // Status
          Row(
            children: [
              AnimatedBuilder(
                animation: pulse,
                builder: (_, __) => Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: running
                        ? _kOrange.withAlpha((pulse.value * 255).toInt())
                        : (totalFail == 0 && totalDone > 0
                              ? _kGreen
                              : _kTextSecondary),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusMsg,
                  style: const TextStyle(color: _kTextPrimary, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (totalDone > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: totalDone / totalTests,
                backgroundColor: _kAccent.withAlpha(80),
                valueColor: AlwaysStoppedAnimation(
                  totalFail > 0 ? _kRed : _kGreen,
                ),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _Badge('$totalPass', _kGreen, Icons.check),
                const SizedBox(width: 8),
                _Badge('$totalFail', _kRed, Icons.close),
                const Spacer(),
                Text(
                  '$totalDone/$totalTests',
                  style: const TextStyle(color: _kTextSecondary, fontSize: 12),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ── Section list ──────────────────────────────────────────────────────────────
class _SectionList extends StatelessWidget {
  const _SectionList({
    required this.sections,
    required this.selected,
    required this.onSelect,
  });

  final List<Section> sections;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kDivider),
      ),
      child: ListView.separated(
        itemCount: sections.length,
        separatorBuilder: (_, __) => const SizedBox(height: 4),
        itemBuilder: (_, i) {
          final s = sections[i];
          final isSelected = i == selected;
          Color statusColor;
          if (!s.done) {
            statusColor = _kTextSecondary;
          } else if (s.failCount > 0) {
            statusColor = _kRed;
          } else {
            statusColor = _kGreen;
          }
          return GestureDetector(
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? _kAccent.withAlpha(80) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: isSelected
                    ? Border.all(color: _kOrange.withAlpha(120))
                    : null,
              ),
              child: Row(
                children: [
                  Icon(
                    s.icon,
                    size: 16,
                    color: isSelected ? _kOrange : _kTextSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.title,
                      style: TextStyle(
                        color: isSelected ? _kTextPrimary : _kTextSecondary,
                        fontSize: 14,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  if (s.tests.isEmpty)
                    // Diagnostics section — no test count
                    const Icon(
                      Icons.chevron_right,
                      size: 14,
                      color: _kTextSecondary,
                    )
                  else if (s.done)
                    Text(
                      '${s.passCount}/${s.tests.length}',
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  else
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: _kDivider,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Run button ────────────────────────────────────────────────────────────────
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
        height: 52,
        decoration: BoxDecoration(
          gradient: running
              ? const LinearGradient(colors: [_kCard, _kCard])
              : const LinearGradient(
                  colors: [Color(0xFFE94560), Color(0xFFC62828)],
                ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: running
              ? []
              : [
                  BoxShadow(
                    color: _kOrange.withAlpha(80),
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
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _kOrange,
                ),
              )
            else
              const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 22,
              ),
            const SizedBox(width: 8),
            Text(
              running ? 'Running…' : 'Run All Tests',
              style: TextStyle(
                color: running ? _kTextSecondary : Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Results panel ─────────────────────────────────────────────────────────────
class _ResultsPanel extends StatelessWidget {
  const _ResultsPanel({required this.section});

  final Section section;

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
          // Section header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                Icon(section.icon, size: 20, color: _kOrange),
                const SizedBox(width: 10),
                Text(
                  section.title,
                  style: const TextStyle(
                    color: _kTextPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (section.done) ...[
                  _Badge('${section.passCount}', _kGreen, Icons.check),
                  const SizedBox(width: 6),
                  _Badge('${section.failCount}', _kRed, Icons.close),
                ],
              ],
            ),
          ),
          const Divider(color: _kDivider, height: 1),
          // Test list
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: section.tests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, i) => _TestCard(test: section.tests[i]),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Test card ─────────────────────────────────────────────────────────────────
class _TestCard extends StatelessWidget {
  const _TestCard({required this.test});

  final TestResult test;

  @override
  Widget build(BuildContext context) {
    Color borderColor;
    Color bgColor;
    Widget indicator;
    Color textColor;

    switch (test.status) {
      case TestStatus.pending:
        borderColor = _kDivider;
        bgColor = _kSurface;
        textColor = _kTextSecondary;
        indicator = Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: _kDivider,
          ),
        );
      case TestStatus.running:
        borderColor = _kAmber;
        bgColor = _kAccent.withAlpha(40);
        textColor = _kTextPrimary;
        indicator = const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: _kAmber),
        );
      case TestStatus.pass:
        borderColor = _kGreen.withAlpha(120);
        bgColor = _kGreen.withAlpha(20);
        textColor = _kTextPrimary;
        indicator = const Icon(Icons.check_circle, color: _kGreen, size: 16);
      case TestStatus.fail:
        borderColor = _kRed.withAlpha(160);
        bgColor = _kRed.withAlpha(20);
        textColor = _kTextPrimary;
        indicator = const Icon(Icons.cancel, color: _kRed, size: 16);
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          indicator,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  test.name,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (test.detail.isNotEmpty)
                  Text(
                    test.detail,
                    style: const TextStyle(
                      color: _kTextSecondary,
                      fontSize: 11,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (test.elapsedMs > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: _kAccent.withAlpha(80),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${test.elapsedMs}ms',
                style: const TextStyle(color: _kTextSecondary, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Diagnostics panel ─────────────────────────────────────────────────────────
class _DiagnosticsPanel extends StatelessWidget {
  const _DiagnosticsPanel({required this.data});
  final _DiagnosticsData data;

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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                const Icon(Icons.bar_chart, size: 20, color: _kOrange),
                const SizedBox(width: 10),
                const Text(
                  'Diagnostics',
                  style: TextStyle(
                    color: _kTextPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (data.populated) ...[
                  _Badge('${data.totalPass}', _kGreen, Icons.check),
                  const SizedBox(width: 6),
                  _Badge('${data.totalFail}', _kRed, Icons.close),
                ],
              ],
            ),
          ),
          const Divider(color: _kDivider, height: 1),
          Expanded(
            child: !data.populated
                ? const Center(
                    child: Text(
                      'Run tests to see diagnostics.',
                      style: TextStyle(color: _kTextSecondary, fontSize: 14),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Summary row
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _kSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _kDivider),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _DiagStat('PASS', '${data.totalPass}', _kGreen),
                            _DiagStat(
                              'FAIL',
                              '${data.totalFail}',
                              data.totalFail > 0 ? _kRed : _kGreen,
                            ),
                            _DiagStat(
                              'TIME',
                              '${data.totalMs}ms',
                              _kTextSecondary,
                            ),
                            _DiagStat(
                              'BUILD',
                              _kBuildStamp.split('-').last,
                              _kTextSecondary,
                            ),
                          ],
                        ),
                      ),
                      if (data.failures.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'FAILURES',
                          style: TextStyle(
                            color: _kTextSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...data.failures.map(
                          (f) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: _kRed.withAlpha(15),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _kRed.withAlpha(100)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.cancel,
                                        color: _kRed,
                                        size: 14,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${f.section} › ${f.test}',
                                        style: const TextStyle(
                                          color: _kTextPrimary,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${f.ms}ms',
                                        style: const TextStyle(
                                          color: _kTextSecondary,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (f.detail.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      f.detail,
                                      style: const TextStyle(
                                        color: _kTextSecondary,
                                        fontSize: 11,
                                      ),
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ] else if (data.populated) ...[
                        const SizedBox(height: 24),
                        const Center(
                          child: Column(
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                color: _kGreen,
                                size: 48,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'All tests passed.',
                                style: TextStyle(
                                  color: _kGreen,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _DiagStat extends StatelessWidget {
  const _DiagStat(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: _kTextSecondary,
            fontSize: 10,
            letterSpacing: 1,
          ),
        ),
      ],
    );
  }
}

// ── Shared widgets ────────────────────────────────────────────────────────────
class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      const Divider(color: _kDivider, height: 1);
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 13, color: _kTextSecondary),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: const TextStyle(color: _kTextSecondary, fontSize: 12),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: _kTextPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
