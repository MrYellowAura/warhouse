import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// The castle behind the title, drawn in the colours of the theme. It never
/// moves, so it is painted once and costs neither storage nor time.
class HomeScene extends StatelessWidget {
  const HomeScene({super.key});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      isComplex: true,
      size: Size.infinite,
      painter: _ScenePainter(
        top: Brand.isDark ? Brand.nightDeep : Brand.slate,
        middle: Brand.isDark ? Brand.glow : Brand.night,
        ground: Brand.isDark ? Brand.nightDeep : Brand.slateHi,
        light: Brand.isDark ? const Color(0xFFF3DDA6) : const Color(0xFFF2B84B),
        dark: Brand.isDark,
      ),
    ),
  );
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter({
    required this.top,
    required this.middle,
    required this.ground,
    required this.light,
    required this.dark,
  });

  final Color top;
  final Color middle;
  final Color ground;
  final Color light;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizon = h * 0.5;
    final unit = min(w * 0.62, h * 0.5) / 100;
    final all = Offset.zero & size;

    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, middle, ground],
          stops: const [0, 0.5, 1],
        ).createShader(all),
    );

    final moon = Offset(w * 0.68, h * 0.075);
    final glow = Rect.fromCircle(center: moon, radius: unit * 60);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            light.withValues(alpha: dark ? 0.22 : 0.3),
            light.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
    canvas.drawCircle(
      moon,
      unit * 6,
      Paint()..color = light.withValues(alpha: dark ? 0.75 : 0.45),
    );

    if (dark) {
      final random = Random(11);
      final star = Paint();
      for (var i = 0; i < 70; i++) {
        final y = random.nextDouble() * horizon * 0.85;
        star.color = light.withValues(
          alpha: (0.1 + 0.4 * random.nextDouble()) * (1 - y / horizon),
        );
        canvas.drawCircle(
          Offset(random.nextDouble() * w, y),
          0.5 + random.nextDouble(),
          star,
        );
      }
    }

    Color shade(double t) => Color.lerp(middle, ground, t)!;
    _hill(canvas, size, horizon - unit * 10, unit * 9, 0.6, shade(0.35));
    canvas
      ..save()
      ..translate(w / 2, horizon + unit * 2)
      ..scale(unit);
    _castle(canvas, shade(0.68));
    canvas.restore();
    _hill(canvas, size, horizon + unit * 3, unit * 5, 2.4, shade(0.9));
  }

  void _hill(
    Canvas canvas,
    Size size,
    double y,
    double height,
    double phase,
    Color color,
  ) {
    final path = Path()..moveTo(0, size.height);
    for (var i = 0; i <= 48; i++) {
      final x = i / 48;
      final wave = sin(x * 7 + phase) * 0.7 + sin(x * 15 + phase * 2) * 0.3;
      path.lineTo(x * size.width, y - wave * height);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  /// Walls and towers around a keep. The ground is at 0, and up is negative.
  void _castle(Canvas canvas, Color color) {
    final path = Path();
    void tower(double x, double width, double height, int merlons) {
      path
        ..addRect(Rect.fromLTRB(x - width / 2, -height, x + width / 2, 6))
        ..addRect(
          Rect.fromLTRB(
            x - width / 2 - 1.5,
            -height - 4,
            x + width / 2 + 1.5,
            -height + 1,
          ),
        );
      final full = width + 3;
      final step = full / (merlons * 2 - 1);
      for (var i = 0; i < merlons; i++) {
        path.addRect(
          Rect.fromLTWH(x - full / 2 + step * 2 * i, -height - 7.5, step, 4),
        );
      }
    }

    tower(-35, 46, 14, 9);
    tower(35, 46, 14, 9);
    tower(0, 24, 40, 5);
    tower(-19, 12, 28, 3);
    tower(19, 12, 28, 3);
    tower(-58, 13, 25, 3);
    tower(58, 13, 25, 3);
    tower(0, 10, 54, 3);
    // Flags.
    for (final (x, y) in const [(0.0, -61.5), (-58.0, -32.5), (58.0, -32.5)]) {
      path
        ..addRect(Rect.fromLTRB(x - 0.4, y - 11, x + 0.4, y))
        ..moveTo(x + 0.4, y - 11)
        ..lineTo(x + 10, y - 8.4)
        ..lineTo(x + 0.4, y - 5.5)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = color);

    final window = Paint()..color = light.withValues(alpha: dark ? 0.55 : 0.7);
    for (final (x, y) in const [
      (0.0, -48.0),
      (-6.0, -31.0),
      (6.0, -31.0),
      (-19.0, -20.0),
      (19.0, -20.0),
      (-58.0, -17.0),
      (58.0, -17.0),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromCenter(center: Offset(x, y), width: 1.8, height: 4.2),
          topLeft: const Radius.circular(0.9),
          topRight: const Radius.circular(0.9),
        ),
        window,
      );
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.top != top ||
      old.middle != middle ||
      old.ground != ground ||
      old.light != light;
}
