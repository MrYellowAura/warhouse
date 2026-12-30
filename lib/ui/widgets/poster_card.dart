import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'asset_image.dart';
import 'pressable.dart';

/// A choice in the menus: a picture from edge to edge with its name on it.
class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.title,
    required this.picture,
    required this.onTap,
    this.icon,
    this.badge,
  });

  final String title;
  final String picture;
  final VoidCallback onTap;

  /// In front of the title.
  final IconData? icon;

  /// A few letters in the corner, such as how many can play.
  final String? badge;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: title,
    focusRadius: 22,
    builder: (context, state) => AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Felt.cloth,
        borderRadius: BorderRadius.circular(22),
        boxShadow: softShadow(
          BoxShadow(
            color: Colors.black.withValues(alpha: Brand.isDark ? 0.5 : 0.25),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: state.active
              ? Felt.brassHi
              : Felt.brass.withValues(alpha: 0.45),
          width: state.active ? 2 : 1.2,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = (box.maxHeight * 0.17).clamp(22.0, 40.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              AnimatedScale(
                scale: state.active ? 1.04 : 1,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: AssetPicture(
                  picture,
                  fit: BoxFit.cover,
                  // Faces are in the upper half, the name covers the rest.
                  alignment: const Alignment(0, -0.35),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x00100508),
                      Color(0x00100508),
                      Color(0xE6100508),
                    ],
                    stops: [0, 0.45, 1],
                  ),
                ),
              ),
              Positioned(
                left: size * 0.6,
                right: size * 0.6,
                bottom: size * 0.42,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: size, color: Felt.brassHi),
                        SizedBox(width: size * 0.3),
                      ],
                      Text(
                        title,
                        style: Type.number.copyWith(
                          fontSize: size,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (badge != null)
                Positioned(top: 12, right: 12, child: _Badge(badge!)),
            ],
          );
        },
      ),
    ),
  );
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(9, 4, 11, 4),
    decoration: const ShapeDecoration(
      color: Color(0xCC100508),
      shape: StadiumBorder(side: BorderSide(color: Color(0x80D9A441))),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.person_rounded, size: 16, color: Felt.brassHi),
        const SizedBox(width: 4),
        Text(text, style: Type.number.copyWith(fontSize: 15)),
      ],
    ),
  );
}
