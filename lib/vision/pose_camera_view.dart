import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../engine/geometry.dart';
import '../engine/pose.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'skeleton_painter.dart';

const _mlkitJoints = {
  PoseLandmarkType.nose: Joint.nose,
  PoseLandmarkType.leftShoulder: Joint.leftShoulder,
  PoseLandmarkType.rightShoulder: Joint.rightShoulder,
  PoseLandmarkType.leftElbow: Joint.leftElbow,
  PoseLandmarkType.rightElbow: Joint.rightElbow,
  PoseLandmarkType.leftWrist: Joint.leftWrist,
  PoseLandmarkType.rightWrist: Joint.rightWrist,
  PoseLandmarkType.leftHip: Joint.leftHip,
  PoseLandmarkType.rightHip: Joint.rightHip,
  PoseLandmarkType.leftKnee: Joint.leftKnee,
  PoseLandmarkType.rightKnee: Joint.rightKnee,
  PoseLandmarkType.leftAnkle: Joint.leftAnkle,
  PoseLandmarkType.rightAnkle: Joint.rightAnkle,
};

const _deviceRotation = {
  DeviceOrientation.portraitUp: 0,
  DeviceOrientation.landscapeLeft: 90,
  DeviceOrientation.portraitDown: 180,
  DeviceOrientation.landscapeRight: 270,
};

/// Full-bleed camera preview with on-device pose detection (Google ML Kit,
/// BlazePose). Calls [onPose] for every processed frame, with null when no
/// body is found. Frames that arrive while the detector is busy are dropped.
class PoseCameraView extends StatefulWidget {
  const PoseCameraView({
    super.key,
    required this.onPose,
    this.useFrontCamera = true,
    this.highlight = const {},
  });

  final ValueChanged<PoseFrame?> onPose;
  final bool useFrontCamera;
  final Set<Joint> highlight;

  @override
  State<PoseCameraView> createState() => _PoseCameraViewState();
}

class _PoseCameraViewState extends State<PoseCameraView> with WidgetsBindingObserver {
  final _detector = PoseDetector(options: PoseDetectorOptions(mode: PoseDetectionMode.stream));
  final _clock = Stopwatch()..start();

  List<CameraDescription> _cameras = const [];
  CameraController? _controller;
  CameraDescription? _camera;
  PoseFrame? _latest;
  bool _busy = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didUpdateWidget(PoseCameraView old) {
    super.didUpdateWidget(old);
    if (old.useFrontCamera != widget.useFrontCamera) _restart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _stop();
    } else if (state == AppLifecycleState.resumed && _controller == null) {
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    _detector.close();
    super.dispose();
  }

  Future<void> _restart() async {
    await _stop();
    await _start();
  }

  Future<void> _start() async {
    try {
      if (_cameras.isEmpty) _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _problem = 'This phone has no camera the app can use.');
        return;
      }
      final wanted = widget.useFrontCamera ? CameraLensDirection.front : CameraLensDirection.back;
      final camera = _cameras.firstWhere(
        (c) => c.lensDirection == wanted,
        orElse: () => _cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
      _controller = controller;
      _camera = camera;
      await controller.initialize();
      if (!mounted || _controller != controller) return;
      await controller.startImageStream(_process);
      setState(() => _problem = null);
    } on CameraException catch (e, stack) {
      debugPrint('Camera failed: ${e.code}: ${e.description}\n$stack');
      if (!mounted) return;
      setState(
        () => _problem = switch (e.code) {
          'CameraAccessDenied' || 'CameraAccessDeniedWithoutPrompt' || 'CameraAccessRestricted' =>
            'Camera access is off. Turn it on for Plumb in your phone settings, then come back.',
          _ => 'The camera did not start (${e.code}). Close other camera apps and try again.',
        },
      );
    }
  }

  Future<void> _stop() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    try {
      if (controller.value.isStreamingImages) await controller.stopImageStream();
    } on CameraException {
      // Already stopped.
    }
    await controller.dispose();
  }

  Future<void> _process(CameraImage image) async {
    if (_busy) return;
    final controller = _controller, camera = _camera;
    if (controller == null || camera == null) return;
    _busy = true;
    try {
      final rotation = _rotation(controller, camera);
      final input = _toInputImage(image, rotation);
      if (input == null) return;
      final poses = await _detector.processImage(input);
      if (!mounted) return;

      final sideways =
          rotation == InputImageRotation.rotation90deg ||
          rotation == InputImageRotation.rotation270deg;
      final width = (sideways ? image.height : image.width).toDouble();
      final height = (sideways ? image.width : image.height).toDouble();
      final frame = poses.isEmpty ? null : _toFrame(poses.first, width, height);

      setState(() => _latest = frame);
      widget.onPose(frame);
    } catch (e, stack) {
      debugPrint('Pose detection failed: $e\n$stack');
    } finally {
      _busy = false;
    }
  }

  InputImageRotation _rotation(CameraController controller, CameraDescription camera) {
    final sensor = camera.sensorOrientation;
    if (Platform.isIOS) {
      return InputImageRotationValue.fromRawValue(sensor) ?? InputImageRotation.rotation0deg;
    }
    final device = _deviceRotation[controller.value.deviceOrientation] ?? 0;
    final degrees = camera.lensDirection == CameraLensDirection.front
        ? (sensor + device) % 360
        : (sensor - device + 360) % 360;
    return InputImageRotationValue.fromRawValue(degrees) ?? InputImageRotation.rotation0deg;
  }

  InputImage? _toInputImage(CameraImage image, InputImageRotation rotation) {
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;
    if (Platform.isAndroid && format != InputImageFormat.nv21) return null;
    if (Platform.isIOS && format != InputImageFormat.bgra8888) return null;
    if (image.planes.length != 1) return null;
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

  PoseFrame _toFrame(Pose pose, double width, double height) {
    final points = <Joint, Landmark>{};
    for (final MapEntry(key: type, value: joint) in _mlkitJoints.entries) {
      final lm = pose.landmarks[type];
      if (lm != null) points[joint] = Landmark(lm.x, lm.y, visibility: lm.likelihood);
    }
    return PoseFrame(points: points, timestamp: _clock.elapsed, width: width, height: height);
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    if (problem != null) {
      return ColoredBox(
        color: Palette.slate,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(Space.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(problem, style: AppType.body.copyWith(color: Palette.chalk)),
                const SizedBox(height: Space.l),
                OutlinedButton(
                  onPressed: () {
                    setState(() => _problem = null);
                    _restart();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Palette.chalk,
                    side: const BorderSide(color: Palette.chalk),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Radii.control),
                    ),
                    textStyle: AppType.bodyStrong,
                  ),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final controller = _controller;
    final previewSize = controller?.value.previewSize;
    if (controller == null || !controller.value.isInitialized || previewSize == null) {
      return const ColoredBox(color: Palette.slate);
    }
    // The preview size is reported in landscape; the app is portrait-only.
    final w = previewSize.height, h = previewSize.width;
    return ColoredBox(
      color: Palette.slate,
      child: ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(controller),
                CustomPaint(
                  painter: SkeletonPainter(
                    frame: _latest,
                    mirror: _camera?.lensDirection == CameraLensDirection.front,
                    highlight: widget.highlight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
