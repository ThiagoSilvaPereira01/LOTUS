import 'package:material_ui/material_ui.dart';

import '../theme/lotus_theme.dart';

/// Bespoke geometric 5-petal Lotus emblem rendered with crisp vector paths.
class LotusLogo extends StatelessWidget {
  const LotusLogo({
    super.key,
    this.size = 32,
    this.color,
    this.withGlow = false,
  });

  final double size;
  final Color? color;
  final bool withGlow;

  @override
  Widget build(BuildContext context) {
    final p = context.lotus;
    final paintWidget = CustomPaint(
      size: Size.square(size),
      painter: _LotusPetalPainter(
        overrideColor: color,
        bright: p.primaryBright,
        main: p.primary,
        deep: p.primaryDeep,
      ),
    );

    if (!withGlow) return paintWidget;

    return Container(
      width: size * 1.55,
      height: size * 1.55,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: <Color>[
            p.primary.withValues(alpha: 0.25),
            p.primary.withValues(alpha: 0.04),
            Colors.transparent,
          ],
        ),
        border: Border.all(
          color: p.primary.withValues(alpha: 0.35),
        ),
      ),
      child: paintWidget,
    );
  }
}

class _LotusPetalPainter extends CustomPainter {
  const _LotusPetalPainter({
    this.overrideColor,
    required this.bright,
    required this.main,
    required this.deep,
  });

  final Color? overrideColor;
  final Color bright;
  final Color main;
  final Color deep;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final baseY = h * 0.84;

    Paint makePaint(double alpha) {
      if (overrideColor != null) {
        return Paint()
          ..color = overrideColor!.withValues(alpha: alpha)
          ..style = PaintingStyle.fill;
      }
      return Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            bright.withValues(alpha: alpha),
            main.withValues(alpha: alpha),
            deep.withValues(alpha: alpha),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h))
        ..style = PaintingStyle.fill;
    }

    final outerLeft = Path()
      ..moveTo(cx, baseY)
      ..cubicTo(w * 0.12, h * 0.80, w * 0.04, h * 0.56, w * 0.14, h * 0.42)
      ..cubicTo(w * 0.28, h * 0.50, w * 0.40, h * 0.66, cx, baseY)
      ..close();

    final outerRight = Path()
      ..moveTo(cx, baseY)
      ..cubicTo(w * 0.88, h * 0.80, w * 0.96, h * 0.56, w * 0.86, h * 0.42)
      ..cubicTo(w * 0.72, h * 0.50, w * 0.60, h * 0.66, cx, baseY)
      ..close();

    final innerLeft = Path()
      ..moveTo(cx, baseY)
      ..cubicTo(w * 0.24, h * 0.70, w * 0.20, h * 0.36, w * 0.33, h * 0.22)
      ..cubicTo(w * 0.46, h * 0.36, w * 0.49, h * 0.60, cx, baseY)
      ..close();

    final innerRight = Path()
      ..moveTo(cx, baseY)
      ..cubicTo(w * 0.76, h * 0.70, w * 0.80, h * 0.36, w * 0.67, h * 0.22)
      ..cubicTo(w * 0.54, h * 0.36, w * 0.51, h * 0.60, cx, baseY)
      ..close();

    final centerPetal = Path()
      ..moveTo(cx, baseY)
      ..cubicTo(w * 0.36, h * 0.60, w * 0.38, h * 0.28, cx, h * 0.10)
      ..cubicTo(w * 0.62, h * 0.28, w * 0.64, h * 0.60, cx, baseY)
      ..close();

    canvas.drawPath(outerLeft, makePaint(0.50));
    canvas.drawPath(outerRight, makePaint(0.50));
    canvas.drawPath(innerLeft, makePaint(0.78));
    canvas.drawPath(innerRight, makePaint(0.78));
    canvas.drawPath(centerPetal, makePaint(1.0));
  }

  @override
  bool shouldRepaint(covariant _LotusPetalPainter oldDelegate) =>
      oldDelegate.overrideColor != overrideColor || oldDelegate.main != main;
}
