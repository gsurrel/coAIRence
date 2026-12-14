import 'dart:async';
import 'dart:ui' as ui;

import 'package:coairence/ui/painters/shader_painter.dart';
import 'package:material_ui/material_ui.dart';

/// Paints the particle shader live while a page transition is in progress.
class ShaderBackdrop extends StatefulWidget {
  const ShaderBackdrop({
    required this.animationValue,
    required this.isAnimating,
    this.zoom = 1,
    super.key,
  });

  /// Current progress/value of the page transition animation.
  final double animationValue;

  /// True for every frame the page-transition animation is actively
  /// running (forward or reverse); false once it has stopped.
  final bool isAnimating;

  /// Zoom applied around the canvas center while painting the shader.
  final double zoom;

  @override
  State<ShaderBackdrop> createState() => _ShaderBackdropState();
}

class _ShaderBackdropState extends State<ShaderBackdrop> {
  ui.FragmentShader? _shader;

  /// Cached bitmap shown while `.isAnimating` is false.
  ui.Image? _frozenImage;

  /// Layout size for which [_frozenImage] was captured.
  Size? _frozenForSize;

  /// Guards against a stale async capture applying itself after being
  /// superseded (a new transition started, or the widget was disposed).
  int _captureRequestId = 0;

  /// True while an async snapshot capture is in flight.
  bool _isCapturing = false;

  Size? _lastLayoutSize;

  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    // A GPU-backed snapshot taken before the app was backgrounded can be
    // invalid after Android recreates the surface. Drop it on resume so the
    // next frame paints the shader live and then re-captures a fresh image.
    _lifecycleListener = AppLifecycleListener(onResume: _handleResume);
    unawaited(_loadShader());
  }

  void _handleResume() {
    if (!mounted) return;

    _captureRequestId++;
    _isCapturing = false;
    final stale = _frozenImage;
    setState(() {
      _frozenImage = null;
      _frozenForSize = null;
    });

    // The previous frame's layer may still reference the old bitmap; release
    // it only after the resumed frame has been drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) => stale?.dispose());
  }

  Future<void> _loadShader() async {
    const path = 'lib/cosmic_warp.frag';
    final program = await ui.FragmentProgram.fromAsset(path);
    if (!mounted) return;
    setState(() => _shader = program.fragmentShader());
  }

  @override
  void didUpdateWidget(ShaderBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.isAnimating && !widget.isAnimating) {
      // Transition stopped: capture final frame.
      _startCapture();
    } else if (!oldWidget.isAnimating && widget.isAnimating) {
      // A new transition just started, capture is stale.
      _captureRequestId++;
      _isCapturing = false;
    }
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _frozenImage?.dispose();
    super.dispose();
  }

  void _startCapture() {
    if (_isCapturing) return;
    _isCapturing = true;
    unawaited(_captureSnapshot());
  }

  Future<void> _captureSnapshot() async {
    final shader = _shader;
    final fullSize = _lastLayoutSize;

    if (shader == null || fullSize == null || fullSize.isEmpty) {
      if (mounted) setState(() => _isCapturing = false);
      return;
    }

    final requestId = ++_captureRequestId;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    _paintShader(canvas, shader, fullSize);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      fullSize.width.ceil(),
      fullSize.height.ceil(),
    );
    picture.dispose();

    if (!mounted || requestId != _captureRequestId) {
      image.dispose();
      return;
    }

    final previousImage = _frozenImage;
    setState(() {
      _frozenImage = image;
      _frozenForSize = fullSize;
      _isCapturing = false;
    });
    previousImage?.dispose();
  }

  void _paintShader(ui.Canvas canvas, ui.FragmentShader shader, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      // uTime uniform: mapped from animationValue as per original tuning.
      ..setFloat(2, 23 + widget.animationValue);

    _applyZoom(canvas, size, widget.zoom);

    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..shader = shader,
    );
  }

  /// Magnifies everything painted afterwards around the canvas center.
  static void _applyZoom(ui.Canvas canvas, Size size, double zoom) {
    if (zoom == 1) return;
    final center = size.center(Offset.zero);
    canvas
      ..translate(center.dx, center.dy)
      ..scale(zoom)
      ..translate(-center.dx, -center.dy);
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) return const SizedBox.expand();

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullSize = Size(constraints.maxWidth, constraints.maxHeight);
        _lastLayoutSize = fullSize;

        final frozen = _frozenImage;
        final needsCapture = frozen == null || _frozenForSize != fullSize;

        // Covers first-ever build and resize/rotation while idle.
        if (needsCapture && !widget.isAnimating) {
          _startCapture();
        }

        // The transition is actively running, OR a capture is in flight.
        if (widget.isAnimating || _isCapturing) {
          return CustomPaint(
            painter: _LiveShaderPainter(
              shader: shader,
              fullSize: fullSize,
              animationValue: widget.animationValue,
              zoom: widget.zoom,
            ),
            size: fullSize,
          );
        }

        // Blit the cached snapshot. No shader execution here.
        return CustomPaint(
          painter: ShaderPainter(image: frozen!, fullSize: fullSize),
          size: fullSize,
        );
      },
    );
  }
}

/// Paints the shader live, every frame, at native resolution.
class _LiveShaderPainter extends CustomPainter {
  _LiveShaderPainter({
    required this.shader,
    required this.fullSize,
    required this.animationValue,
    required this.zoom,
  });

  final ui.FragmentShader shader;
  final Size fullSize;
  final double animationValue;
  final double zoom;
  final Paint _paint = Paint();

  @override
  void paint(ui.Canvas canvas, Size size) {
    shader
      ..setFloat(0, fullSize.width)
      ..setFloat(1, fullSize.height)
      ..setFloat(2, 23 + animationValue);

    _ShaderBackdropState._applyZoom(canvas, fullSize, zoom);

    _paint.shader = shader;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, fullSize.width, fullSize.height),
      _paint,
    );
  }

  @override
  bool shouldRepaint(covariant _LiveShaderPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue ||
      oldDelegate.shader != shader ||
      oldDelegate.fullSize != fullSize ||
      oldDelegate.zoom != zoom;
}
