import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'pressable.dart';

enum ButtonKind { primary, secondary, danger, quiet }

/// The app's text button.
class AppButton extends StatelessWidget {
  const AppButton(
    this.text, {
    super.key,
    required this.onTap,
    this.kind = ButtonKind.secondary,
    this.icon,
    this.expand = false,
    this.height = 52,
    this.label,
    this.busy = false,
  });

  final String text;
  final VoidCallback? onTap;
  final ButtonKind kind;
  final IconData? icon;

  /// Fill the available width.
  final bool expand;
  final double height;

  /// Spoken instead of [text].
  final String? label;

  /// Shows a spinner and ignores taps.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: busy ? null : onTap,
      label: label ?? text,
      focusRadius: 14,
      builder: (context, state) {
        final dim = !state.enabled && !busy;
        final foreground = switch (kind) {
          ButtonKind.primary => Brand.onBrass,
          ButtonKind.quiet => state.active ? Brand.brassHi : Brand.brass,
          ButtonKind.danger => Felt.ivory,
          ButtonKind.secondary => Brand.text,
        };
        return AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: dim ? 0.4 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            constraints: BoxConstraints(
              minHeight: height,
              minWidth: expand ? double.infinity : 0,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            decoration: surface(kind, state),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: foreground,
                      ),
                    ),
                  )
                else if (icon != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(icon, size: 20, color: foreground),
                  ),
                Flexible(
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium!
                        .copyWith(color: foreground),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static BoxDecoration surface(
    ButtonKind kind,
    PressState state, {
    double radius = 14,
  }) {
    final lift = state.active ? 0.08 : 0.0;
    Color hi(Color c) => Color.lerp(
      c,
      Brand.palette.isDark ? Colors.white : Colors.black,
      lift,
    )!;
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: switch (kind) {
        ButtonKind.primary => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [for (final c in Brand.brassGradient.colors) hi(c)],
        ),
        ButtonKind.danger => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [hi(const Color(0xFFBE3B54)), hi(const Color(0xFF9A2A40))],
        ),
        ButtonKind.secondary => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [hi(Brand.palette.buttonTop), hi(Brand.palette.buttonBottom)],
        ),
        ButtonKind.quiet => null,
      },
      border: switch (kind) {
        ButtonKind.primary => Border.all(color: Brand.brassHi, width: 0.8),
        ButtonKind.secondary => Border.all(color: Brand.palette.buttonLine),
        ButtonKind.danger => Border.all(color: const Color(0xFFD0566C)),
        ButtonKind.quiet => null,
      },
      boxShadow: kind == ButtonKind.quiet || !state.enabled
          ? null
          : softShadow(
              BoxShadow(
                color: Color(Brand.palette.isDark ? 0x59000000 : 0x26000000),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ),
    );
  }
}

/// A round icon-only button with a tooltip.
class AppIconButton extends StatelessWidget {
  const AppIconButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.size = kTouchTarget,
    this.iconSize = 24,
    this.color,
    this.filled = false,
  });

  final IconData icon;

  /// Tooltip and spoken name.
  final String label;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final Color? color;

  /// On a solid disc, for use on top of pictures.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Pressable(
        onTap: onTap,
        label: label,
        focusRadius: size / 2,
        builder: (context, state) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: state.active
                ? Brand.slateHi
                : filled
                ? Brand.slate.withValues(alpha: 0.85)
                : Brand.slateHi.withValues(alpha: 0),
            border: filled ? Border.all(color: Brand.line) : null,
          ),
          child: Icon(
            icon,
            size: iconSize,
            color: (color ?? Brand.text).withValues(
              alpha: state.enabled ? 1 : 0.35,
            ),
          ),
        ),
      ),
    );
  }
}
