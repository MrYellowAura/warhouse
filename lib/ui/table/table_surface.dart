import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../services/settings.dart';

/// Colours of the felt. By default they go with the app's theme.
FeltColours feltColors(TableTheme theme) => switch (theme) {
  TableTheme.auto => Brand.palette.felt,
  TableTheme.garnet => Palette.of(ThemeColour.burgundy, dark: true).felt,
  TableTheme.classic => Palette.of(ThemeColour.green, dark: true).felt,
  TableTheme.river => (
    light: const Color(0xFF1B6A61),
    dark: const Color(0xFF0A3733),
    glow: const Color(0xFF173F3E),
  ),
  TableTheme.midnight => Palette.of(ThemeColour.navy, dark: true).felt,
  TableTheme.charcoal => Palette.of(ThemeColour.black, dark: true).felt,
};

/// Lamplight falling on the room around the table.
class RoomBackground extends StatelessWidget {
  const RoomBackground({super.key, required this.theme, required this.child});
  final TableTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(0, -0.1),
        radius: 1.15,
        colors: [
          Brand.palette.isDark ? feltColors(theme).glow : Brand.glow,
          Brand.night,
        ],
      ),
    ),
    child: child,
  );
}

/// The table itself: leather rail, brass inlay and felt, at any proportions.
class TableSurface extends StatefulWidget {
  const TableSurface({
    super.key,
    required this.table,
    required this.theme,
    required this.scale,
  });

  /// Outer edge of the rail, in this widget's coordinates.
  final Rect table;
  final TableTheme theme;
  final double scale;

  @override
  State<TableSurface> createState() => _TableSurfaceState();
}

class _TableSurfaceState extends State<TableSurface> {
  final Map<String, ui.Image> _images = {};
  final Map<ImageStream, ImageStreamListener> _streams = {};
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requested) return;
    _requested = true;
    for (final name in const ['felt', 'rail']) {
      final stream = AssetImage('assets/table/$name.webp')
          .resolve(createLocalImageConfiguration(context));
      // Without a texture the painter falls back to plain colour.
      final listener = ImageStreamListener(
        (info, _) => setState(() {
          _images[name]?.dispose();
          _images[name] = info.image;
        }),
        onError: (_, _) {},
      );
      _streams[stream] = listener;
      stream.addListener(listener);
    }
  }

  @override
  void dispose() {
    _streams.forEach((stream, listener) => stream.removeListener(listener));
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _SurfacePainter(
        table: widget.table,
        colors: feltColors(widget.theme),
        scale: widget.scale,
        lite: Brand.lite,
        felt: _images['felt'],
        rail: _images['rail'],
      ),
    ),
  );
}

class _SurfacePainter extends CustomPainter {
  const _SurfacePainter({
    required this.table,
    required this.colors,
    required this.scale,
    required this.lite,
    required this.felt,
    required this.rail,
  });

  final Rect table;
  final FeltColours colors;
  final bool lite;
  final double scale;
  final ui.Image? felt;
  final ui.Image? rail;

  RRect _ring(double inset) {
    final r = table.deflate(inset);
    // Slightly less than a half circle keeps the long sides straight.
    return RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide * 0.5));
  }

  ui.Shader _tile(ui.Image image, double size) => ImageShader(
    image,
    TileMode.repeated,
    TileMode.repeated,
    (Matrix4.identity()
          ..scaleByDouble(size / image.width, size / image.height, 1, 1))
        .storage,
    filterQuality: FilterQuality.medium,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final railWidth = (15 * scale).clamp(9.0, 26.0);
    final outer = _ring(0);
    final inner = _ring(railWidth);

    if (!lite) {
      canvas.drawRRect(
        outer.shift(Offset(0, 8 * scale)),
        Paint()
          ..color = Color(Brand.palette.isDark ? 0xB3000000 : 0x66000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 16 * scale),
      );
    }

    // Rail.
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3A2A22), Color(0xFF211612), Color(0xFF17100D)],
        ).createShader(outer.outerRect),
    );
    if (rail case final image? when !lite) {
      canvas.drawRRect(outer, Paint()..shader = _tile(image, 220));
      canvas.drawRRect(
        outer,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0.10),
              Colors.black.withValues(alpha: 0.05),
              Colors.black.withValues(alpha: 0.35),
            ],
          ).createShader(outer.outerRect),
      );
    }
    canvas.drawRRect(
      outer.deflate(0.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.10),
    );

    // Brass inlay between rail and felt.
    canvas.drawRRect(
      inner.inflate(1.6 * scale.clamp(0.8, 1.4)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Felt.brassHi, Felt.brassDeep, Felt.brass],
        ).createShader(inner.outerRect),
    );

    // Felt.
    canvas
      ..save()
      ..clipRRect(inner);
    final area = inner.outerRect;
    canvas.drawRect(
      area,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.15),
          radius: 0.9,
          colors: [colors.light, colors.dark],
          transform: _FillAspect(area),
        ).createShader(area),
    );
    if (felt case final image? when !lite) {
      canvas.drawRect(
        area,
        Paint()
          ..shader = _tile(image, 256)
          ..blendMode = BlendMode.softLight,
      );
    }
    // Shade cast by the rail.
    if (!lite) {
      canvas.drawRRect(
        inner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14 * scale
          ..color = const Color(0x73000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * scale),
      );
    }
    canvas.restore();

    // Betting line.
    canvas.drawRRect(
      _ring(railWidth + 13 * scale),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * scale.clamp(0.8, 1.3)
        ..color = Felt.ivory.withValues(alpha: 0.13),
    );
  }

  @override
  bool shouldRepaint(_SurfacePainter old) =>
      old.table != table ||
      old.colors != colors ||
      old.lite != lite ||
      old.scale != scale ||
      old.felt != felt ||
      old.rail != rail;
}

/// Stretches a radial gradient to the shape of its box.
class _FillAspect extends GradientTransform {
  const _FillAspect(this.box);
  final Rect box;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final c = box.center;
    final unit = box.shortestSide;
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(box.width / unit * 0.85, box.height / unit * 0.85, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }
}
