part of '../boopify.dart';

class _BopPainter extends CustomPainter {
  _BopPainter({
    required this.data,
    required this.style,
    required this.clock,
    required this.state,
    required this.motion,
    required this.dark,
    required this.ink,
    required this.fill,
    required this.opacity,
    required this.progress,
  }) : super(repaint: clock);

  final _IconData data;
  final BopStyle style;
  final AnimationController clock;
  final BopState state;
  final bool motion, dark;
  final Color ink, fill;
  final double opacity;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final variant = data.styles[style._key]!;
    final phase = progress ?? clock.value;
    final cue = variant.response(state, phase, motion && progress == null);
    final action =
        phase < 1 && (progress != null || (motion && state == BopState.action));
    final scene = variant.scene(dark, cue != null || action);
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    if (cue != null) {
      canvas.translate(50 + cue[1], 50 + cue[2]);
      canvas.rotate(cue[3] * math.pi / 180);
      canvas.scale(cue[4], cue[5]);
      canvas.translate(-50, -50);
    }
    canvas.scale(100 / scene.size);
    final time = cue != null
        ? cue[0] * variant.duration
        : action
        ? phase * variant.duration
        : null;
    _drawScene(canvas, scene, time);
    canvas.restore();
  }

  void _drawScene(Canvas canvas, _Scene scene, double? time) {
    for (final node in scene.nodes) {
      _node(canvas, node, scene, time, null, 0);
    }
  }

  double _alpha(double value) =>
      (value == -1 ? opacity : value).clamp(0, 1).toDouble();

  void _node(
    Canvas canvas,
    _Node node,
    _Scene scene,
    double? time,
    List<double>? dash,
    double phase,
  ) {
    final sampled = node.sample(time);
    final group = node.children != null;
    final transform = group && sampled != null ? sampled : node.matrix;
    final alpha = _alpha(group && sampled != null ? sampled[6] : node.alpha);
    if (alpha == 0) return;
    canvas.save();
    if (transform != null) canvas.transform(_matrix(transform));
    if (node.clip case final clip?) {
      canvas.clipRect(Rect.fromLTWH(clip[0], clip[1], clip[2], clip[3]));
    }
    final layer = alpha != 1 || node.isolate;
    if (layer) {
      final composite = Paint()..color = Color.fromRGBO(255, 255, 255, alpha);
      if (node.intersect) composite.blendMode = BlendMode.dstIn;
      if (node.blur > 0) {
        composite.imageFilter = ui.ImageFilter.blur(
          sigmaX: node.blur,
          sigmaY: node.blur,
        );
      }
      canvas.saveLayer(null, composite);
    }
    final inheritedDash = node.dash ?? dash;
    final inheritedPhase = group && sampled != null ? sampled[7] : phase;

    void contents() {
      if (group) {
        for (final child in node.children!) {
          _node(canvas, child, scene, time, inheritedDash, inheritedPhase);
        }
      } else {
        final path = sampled == null ? node.path! : node.makePath(sampled);
        void draw(String? token, bool stroke) {
          if (token == null) return;
          final paint = _paint(token, path.getBounds(), scene);
          if (stroke) {
            paint
              ..style = PaintingStyle.stroke
              ..strokeWidth = node.width
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round;
          }
          final fillAlpha = stroke ? 1.0 : _alpha(node.fillAlpha);
          if (fillAlpha != 1)
            canvas.saveLayer(
              null,
              Paint()..color = Color.fromRGBO(255, 255, 255, fillAlpha),
            );
          canvas.drawPath(
            stroke && inheritedDash != null
                ? _dashed(path, inheritedDash, inheritedPhase)
                : path,
            paint,
          );
          if (fillAlpha != 1) canvas.restore();
        }

        if (node.first) draw(node.stroke, true);
        draw(node.fill, false);
        if (!node.first) draw(node.stroke, true);
      }
    }

    // Filter the composite silhouette, never each internal path independently.
    if (node.shadow case final shadow?) {
      canvas.save();
      canvas.translate(shadow[0], shadow[1]);
      canvas.saveLayer(
        null,
        Paint()
          ..colorFilter = ColorFilter.mode(
            (node.shadowColor ?? const Color(0xff000000)).withValues(
              alpha: shadow[3],
            ),
            BlendMode.srcIn,
          )
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: shadow[2],
            sigmaY: shadow[2],
          ),
      );
      contents();
      canvas.restore();
      canvas.restore();
    }
    if (node.rim case final rim?) {
      canvas.saveLayer(
        null,
        Paint()
          ..colorFilter = ColorFilter.mode(rim, BlendMode.srcIn)
          ..imageFilter = ui.ImageFilter.dilate(radiusX: 1.5, radiusY: 1.5),
      );
      contents();
      canvas.restore();
    }
    contents();
    if (layer) canvas.restore();
    canvas.restore();
  }

  Paint _paint(String token, Rect bounds, _Scene scene) {
    final paint = Paint()..isAntiAlias = true;
    switch (token) {
      case 'cut':
        paint
          ..color = const Color(0xff000000)
          ..blendMode = BlendMode.dstOut;
      case 'half':
        paint
          ..color = ink.withValues(alpha: ink.a * 0.522)
          ..blendMode = BlendMode.src;
      case 'ink':
        paint.color = ink;
      case 'fill':
        paint.color = fill;
      default:
        if (token.startsWith('#')) {
          paint.color = _hex(token);
        } else if (!bounds.isEmpty) {
          paint.shader = scene.paints[token]!.shader(bounds);
        } else {
          paint.color = scene.paints[token]!.colors.last;
        }
    }
    return paint;
  }

  Path _dashed(Path source, List<double> dash, double phase) {
    final pattern = dash.length.isOdd ? [...dash, ...dash] : dash;
    final total = pattern.fold(0.0, (a, b) => a + b);
    if (total <= 0) return source;
    final result = Path();
    for (final metric in source.computeMetrics()) {
      var offset = ((phase % total) + total) % total;
      var index = 0;
      while (offset >= pattern[index]) {
        offset -= pattern[index];
        index = (index + 1) % pattern.length;
      }
      var distance = 0.0;
      while (distance < metric.length) {
        final length = pattern[index] - offset;
        final end = math.min(distance + length, metric.length);
        if (index.isEven && end > distance)
          result.addPath(metric.extractPath(distance, end), Offset.zero);
        distance = end;
        offset = 0;
        index = (index + 1) % pattern.length;
      }
    }
    return result;
  }

  @override
  bool shouldRepaint(_BopPainter old) =>
      old.data != data ||
      old.style != style ||
      old.state != state ||
      old.motion != motion ||
      old.dark != dark ||
      old.ink != ink ||
      old.fill != fill ||
      old.opacity != opacity ||
      old.progress != progress;
}
