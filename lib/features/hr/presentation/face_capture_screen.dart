import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../application/face_liveness.dart';

/// «التحقق من الوجه» for a punch, «تسجيل الوجه» for enrolment: the front
/// camera behind a face-shaped frame, one step at a time ([FaceLiveness]). Each
/// photo is checked on the phone as soon as it is taken and retaken on the
/// spot when it is not clear, so the whole capture ends in one go. Pops with a
/// [FaceCapture], or null when the employee closed it.
class FaceCaptureScreen extends StatefulWidget {
  const FaceCaptureScreen({super.key, required this.poses});

  final List<FacePose> poses;

  static Future<FaceCapture?> open(
    BuildContext context, {
    required List<FacePose> poses,
  }) => Navigator.of(context, rootNavigator: true).push<FaceCapture>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => FaceCaptureScreen(poses: poses),
    ),
  );

  @override
  State<FaceCaptureScreen> createState() => _FaceCaptureScreenState();
}

class _FaceCaptureScreenState extends State<FaceCaptureScreen> {
  /// How long the ✓ after a good photo, or the reason a photo is retaken, stays.
  static const _pause = Duration(milliseconds: 800);

  final _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableTracking: true,
      minFaceSize: .2,
    ),
  );
  late final _liveness = FaceLiveness(poses: widget.poses, strict: !_enrolling);
  final _clock = Stopwatch();
  final _paths = <String>[];
  CameraController? _camera;
  Timer? _deadline;
  String _prompt = 'جارٍ تشغيل الكاميرا…';
  String? _failure;
  bool _aligned = false;
  bool _confirmed = false;
  bool _working = false;
  bool _shooting = false;

  /// Whether the camera takes a flash at all; the button shows only then.
  bool _flashSupported = false;

  /// The employee's choice for a dark place, kept while the app runs. On an
  /// iPhone the front camera's flash lights the whole screen white.
  static bool _flashOn = false;

  bool get _enrolling => widget.poses.length > 2;

  /// Three poses with a retake or two take longer than one action and a photo.
  Duration get _timeLimit =>
      _enrolling ? const Duration(seconds: 90) : const Duration(seconds: 40);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _deadline?.cancel();
    final camera = _camera;
    _camera = null;
    unawaited(_close(camera));
    unawaited(_detector.close());
    super.dispose();
  }

  Future<void> _close(CameraController? camera) async {
    if (camera == null) return;
    try {
      if (camera.value.isStreamingImages) await camera.stopImageStream();
    } catch (_) {}
    await camera.dispose();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      final front = cameras
          .where((camera) => camera.lensDirection == CameraLensDirection.front)
          .firstOrNull;
      if (front == null) {
        return _unavailable('لا توجد كاميرا أمامية على هذا الجهاز');
      }
      final camera = CameraController(
        front,
        // 720p keeps each photo well under the server's 2MB.
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await camera.initialize();
      // The plugin's flash is auto, which surprised people with a white
      // screen: it is off unless the employee turns it on.
      try {
        await camera.setFlashMode(_flashOn ? FlashMode.always : FlashMode.off);
        _flashSupported = true;
      } on CameraException catch (_) {}
      await camera.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (!mounted) return camera.dispose();
      setState(() => _camera = camera);
      await _watch();
    } on CameraException catch (error) {
      _unavailable(
        error.code.contains('Access')
            ? 'لم يُسمح للتطبيق باستخدام الكاميرا'
            : 'تعذّر تشغيل الكاميرا',
      );
    } catch (_) {
      _unavailable('تعذّر تشغيل الكاميرا');
    }
  }

  Future<void> _toggleFlash() async {
    final camera = _camera;
    if (camera == null) return;
    final on = !_flashOn;
    try {
      await camera.setFlashMode(on ? FlashMode.always : FlashMode.off);
      if (!mounted) return;
      setState(() => _flashOn = on);
    } on CameraException catch (_) {
      if (mounted) setState(() => _flashSupported = false);
    }
  }

  void _unavailable(String problem) {
    if (!mounted) return;
    // A punch goes on without the photo; enrolment cannot.
    if (!_enrolling) {
      Navigator.pop(context, FaceCapture.unavailable(problem));
    } else {
      setState(() => _failure = problem);
    }
  }

  Future<void> _watch() async {
    final camera = _camera;
    if (camera == null) return;
    _deadline?.cancel();
    _deadline = Timer(_timeLimit, () {
      if (mounted && !_liveness.done) _fail('انتهى الوقت قبل اكتمال التحقق');
    });
    _clock.start();
    await camera.startImageStream(_frame);
  }

  Future<void> _frame(CameraImage image) async {
    if (_working || _shooting || _failure != null) return;
    final camera = _camera;
    final input = camera == null ? null : _input(image, camera);
    if (input == null) return;
    _working = true;
    try {
      final faces = await _detector.processImage(input);
      if (!mounted || _shooting) return;
      // The stream is in the sensor's orientation; portrait swaps the sides.
      final step = _liveness.see(
        _frameOf(
          faces,
          width: math.min(image.width, image.height).toDouble(),
          height: math.max(image.width, image.height).toDouble(),
        ),
      );
      // A strict capture that started over drops the photos it had taken.
      if (_liveness.taken < _paths.length) {
        for (final path in _paths.sublist(_liveness.taken)) {
          unawaited(File(path).delete().then((_) {}, onError: (_) {}));
        }
        _paths.removeRange(_liveness.taken, _paths.length);
      }
      if (step.prompt != _prompt || step.aligned != _aligned) {
        setState(() {
          _prompt = step.prompt;
          _aligned = step.aligned;
        });
      }
      final pose = step.shoot;
      if (pose != null) await _shoot(pose);
    } catch (error) {
      debugPrint('Face detection failed: $error');
    } finally {
      _working = false;
    }
  }

  /// What liveness needs of the detected faces, in the upright frame.
  FaceFrame _frameOf(
    List<Face> faces, {
    required double width,
    required double height,
  }) {
    final face = faces.length == 1 ? faces.first : null;
    final box = face?.boundingBox;
    return FaceFrame(
      faces: faces.length,
      trackingId: face?.trackingId,
      leftEyeOpen: face?.leftEyeOpenProbability,
      rightEyeOpen: face?.rightEyeOpenProbability,
      // An iPhone's live frames read the turn the other way round from
      // Android's (tested on a device, 12 Dec), so the right stays the
      // employee's own right on both.
      yaw: face?.headEulerAngleY == null
          ? null
          : face!.headEulerAngleY! * (Platform.isIOS ? -1 : 1),
      width: box == null ? 0 : box.width / width,
      centerX: box == null ? .5 : box.center.dx / width,
      centerY: box == null ? .5 : box.center.dy / height,
      at: _clock.elapsed,
    );
  }

  Future<void> _shoot(FacePose pose) async {
    final camera = _camera;
    if (camera == null) return;
    _shooting = true;
    try {
      await camera.stopImageStream();
      final photo = await camera.takePicture();
      final problem = await _check(pose, photo.path);
      if (!mounted) return;
      if (problem != null) {
        unawaited(File(photo.path).delete().then((_) {}, onError: (_) {}));
        HapticFeedback.mediumImpact();
        _liveness.retake();
        setState(() {
          _prompt = problem;
          _aligned = false;
        });
      } else {
        HapticFeedback.lightImpact();
        _paths.add(photo.path);
        _liveness.shot(pose);
        setState(() {
          _confirmed = true;
          _prompt = 'تمام';
        });
      }
      await Future<void>.delayed(_pause);
      if (!mounted) return;
      if (_liveness.done) {
        _deadline?.cancel();
        Navigator.pop(
          context,
          FaceCapture(paths: _paths, livenessOk: true, poses: widget.poses),
        );
        return;
      }
      setState(() {
        _confirmed = false;
        _prompt = _liveness.prompt;
      });
      _shooting = false;
      await camera.startImageStream(_frame);
    } catch (_) {
      _fail('تعذّر التقاط الصورة');
    } finally {
      _shooting = false;
    }
  }

  /// The detector's reading of the still itself; a problem keeps the pose.
  Future<String?> _check(FacePose pose, String path) async {
    try {
      final faces = await _detector.processImage(InputImage.fromFilePath(path));
      // On an iPhone the detector often finds no face in the still although
      // the live frame that took it showed one in the pose: the photo goes
      // on and the server, which reads it fully, decides.
      if (faces.isEmpty && Platform.isIOS) return null;
      final image = await decodeImageFromList(await File(path).readAsBytes());
      final width = math.min(image.width, image.height).toDouble();
      final height = math.max(image.width, image.height).toDouble();
      image.dispose();
      // The still's own side is not proven on an iPhone: the live frame
      // that took it already held the pose, so the still answers only for
      // one clear face.
      return FaceLiveness.problemWith(
        pose,
        _frameOf(faces, width: width, height: height),
        checkPose: !Platform.isIOS,
      );
    } catch (error) {
      debugPrint('Face photo check failed: $error');
      return 'تعذّر فحص الصورة؛ أعدها';
    }
  }

  void _fail(String problem) {
    _deadline?.cancel();
    final camera = _camera;
    if (camera != null && camera.value.isStreamingImages) {
      unawaited(camera.stopImageStream().catchError((_) {}));
    }
    if (mounted) setState(() => _failure = problem);
  }

  Future<void> _retry() async {
    _liveness.reset();
    _paths.clear();
    _clock
      ..stop()
      ..reset();
    setState(() {
      _failure = null;
      _aligned = false;
      _confirmed = false;
      _prompt = 'ضع وجهك داخل الإطار';
    });
    if (_camera == null) {
      await _start();
    } else {
      await _watch();
    }
  }

  /// The stream frame as ML Kit reads it: NV21 on Android, BGRA on iOS.
  InputImage? _input(CameraImage image, CameraController camera) {
    // Capture is locked to portrait, so the sensor's own angle is the rotation.
    final rotation = InputImageRotationValue.fromRawValue(
      camera.description.sensorOrientation,
    );
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (rotation == null || format == null || image.planes.length != 1) {
      return null;
    }
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final frameColor = _confirmed || _aligned
        ? AppTokens.success
        : Colors.white;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_enrolling ? 'تسجيل الوجه' : 'التحقق من الوجه'),
        leading: IconButton(
          tooltip: 'إغلاق',
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_flashSupported)
            IconButton(
              tooltip: _flashOn ? 'إيقاف الفلاش' : 'تشغيل الفلاش',
              icon: Icon(_flashOn ? LucideIcons.zap : LucideIcons.zapOff),
              color: _flashOn ? AppTokens.warning : Colors.white,
              onPressed: _toggleFlash,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (camera == null || !camera.value.isInitialized)
                          const ColoredBox(color: Color(0xFF1A1A1A))
                        else
                          FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              // The preview is in the sensor's landscape size.
                              width: camera.value.previewSize!.height,
                              height: camera.value.previewSize!.width,
                              child: CameraPreview(camera),
                            ),
                          ),
                        CustomPaint(painter: _FaceFramePainter(frameColor)),
                        if (_confirmed)
                          const Center(
                            child: Icon(
                              LucideIcons.circleCheck,
                              size: 72,
                              color: AppTokens.success,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_enrolling)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: _Progress(
                  total: widget.poses.length,
                  taken: _liveness.taken,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 28),
              child: _failure == null
                  ? Column(
                      children: [
                        Text(
                          _prompt,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _confirmed
                                ? AppTokens.success
                                : Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _enrolling
                              ? 'الصورة ${math.min(_liveness.taken + 1, widget.poses.length)} من ${widget.poses.length} · تُطابق على الخادم فقط'
                              : 'تُرسل الصورتان مع البصمة ويتحقق منهما الخادم',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xB8FFFFFF),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        const Icon(
                          LucideIcons.scanFace,
                          size: 30,
                          color: AppTokens.warning,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _failure!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        AppPrimaryButton(
                          label: 'إعادة المحاولة',
                          icon: LucideIcons.refreshCw,
                          expand: false,
                          onPressed: _retry,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A face-shaped template the face goes in, like a passport photo guide: a
/// rounded forehead, the cheeks and a tapered chin, no ears. Faint dashed
/// lines mark where the eyes and the middle of the face go. The dark mask
/// around it leaves only the face lit. White while the face is out of place,
/// green once it fits; it sits where [FaceLiveness] wants the face: centred,
/// about half the frame wide.
class _FaceFramePainter extends CustomPainter {
  const _FaceFramePainter(this.color);

  final Color color;

  /// Where the eyes sit in the template, from its top.
  static const _eyeLine = .45;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * .62,
      height: size.height * .66,
    );
    final face = _outline(box);
    final mask = Path()
      ..addRect(Offset.zero & size)
      ..addPath(face, Offset.zero)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(mask, Paint()..color = const Color(0x99000000));

    final guide = Paint()
      ..color = const Color(0x73FFFFFF)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final eyes = box.top + box.height * _eyeLine;
    _dashed(
      canvas,
      Offset(box.left + box.width * .14, eyes),
      Offset(box.right - box.width * .14, eyes),
      guide,
    );
    _dashed(
      canvas,
      Offset(box.center.dx, box.top + box.height * .14),
      Offset(box.center.dx, box.bottom - box.height * .14),
      guide,
    );

    canvas.drawPath(
      face,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// The template inside [box], drawn clockwise from the top of the head; the
  /// left half mirrors the right.
  static Path _outline(Rect box) {
    Offset at(double x, double y) =>
        Offset(box.left + box.width * x, box.top + box.height * y);
    void curve(Path path, List<double> p) {
      final a = at(p[0], p[1]), b = at(p[2], p[3]), c = at(p[4], p[5]);
      path.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
    }

    final start = at(.5, 0);
    final path = Path()..moveTo(start.dx, start.dy);
    curve(path, [.84, 0, 1, .18, 1, .42]); // forehead to cheekbone
    curve(path, [1, .70, .78, 1, .5, 1]); // cheek and jaw to the chin
    curve(path, [.22, 1, 0, .70, 0, .42]);
    curve(path, [0, .18, .16, 0, .5, 0]);
    return path..close();
  }

  /// A straight line drawn as short dashes.
  static void _dashed(Canvas canvas, Offset from, Offset to, Paint paint) {
    const dash = 4.0, gap = 5.0;
    final length = (to - from).distance;
    final step = (to - from) / length;
    for (var d = 0.0; d < length; d += dash + gap) {
      final end = math.min(d + dash, length);
      canvas.drawLine(from + step * d, from + step * end, paint);
    }
  }

  @override
  bool shouldRepaint(_FaceFramePainter old) => old.color != color;
}

/// One dot per enrolment photo: filled once taken, outlined while waiting.
class _Progress extends StatelessWidget {
  const _Progress({required this.total, required this.taken});

  final int total;
  final int taken;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < total; i++)
        Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < taken ? AppTokens.success : Colors.transparent,
            border: Border.all(
              color: i < taken ? AppTokens.success : Colors.white70,
              width: 2,
            ),
          ),
        ),
    ],
  );
}
