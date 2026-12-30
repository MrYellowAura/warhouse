import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// A bundled picture that shows [fallback] when the file cannot be loaded, and
/// [whileLoading] also until it has been.
class AssetPicture extends StatelessWidget {
  const AssetPicture(
    this.path, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.fallback = const SizedBox.shrink(),
    this.whileLoading = false,
    this.decodeWidth,
  });

  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;
  final Widget fallback;
  final bool whileLoading;

  /// Pixels to keep in memory per line, if that is less than the file has.
  final int? decodeWidth;

  Widget get _stand => SizedBox(
    width: width,
    height: height,
    child: ExcludeSemantics(child: fallback),
  );

  @override
  Widget build(BuildContext context) => Image.asset(
    path,
    width: width,
    height: height,
    fit: fit,
    alignment: alignment,
    cacheWidth: decodeWidth,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => _stand,
    frameBuilder: whileLoading
        ? (_, picture, frame, atOnce) =>
              atOnce || frame != null ? picture : _stand
        : null,
  );
}

/// A player's or bot's face in a circle.
class Avatar extends StatelessWidget {
  const Avatar(
    this.id, {
    super.key,
    this.size = 56,
    this.ring,
    this.ringWidth = 1.5,
  });

  final String id;
  final double size;
  final Color? ring;
  final double ringWidth;

  /// In steps, so that similar sizes share one picture in memory.
  int _pixels(BuildContext context) =>
      ((size * MediaQuery.devicePixelRatioOf(context) / 80).ceil() * 80).clamp(
        80,
        320,
      );

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: ring ?? Brand.line,
    ),
    padding: EdgeInsets.all(ringWidth),
    child: ClipOval(
      child: AssetPicture(
        'assets/avatars/$id.webp',
        width: size,
        height: size,
        fit: BoxFit.cover,
        decodeWidth: _pixels(context),
        fallback: ColoredBox(
          color: Brand.slateHi,
          child: Icon(Icons.person, size: size * 0.6, color: Brand.mist),
        ),
      ),
    ),
  );
}
