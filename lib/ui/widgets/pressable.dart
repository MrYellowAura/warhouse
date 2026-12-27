import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../services/audio.dart';

/// How a [Pressable] is being used right now.
class PressState {
  const PressState({
    this.enabled = true,
    this.hovered = false,
    this.pressed = false,
    this.focused = false,
  });

  final bool enabled;
  final bool hovered;
  final bool pressed;
  final bool focused;

  bool get active => enabled && (hovered || pressed);
}

/// The base of every custom control: tap, hover, keyboard focus, semantics
/// and the tap sound in one place.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.builder,
    required this.onTap,
    this.label,
    this.hint,
    this.selected,
    this.toggled,
    this.sound = true,
    this.scaleOnPress = true,
    this.focusRadius = 12,
  });

  final Widget Function(BuildContext context, PressState state) builder;

  /// Null disables the control.
  final VoidCallback? onTap;

  /// Replaces what a screen reader would read from the child.
  final String? label;
  final String? hint;
  final bool? selected;
  final bool? toggled;
  final bool sound;
  final bool scaleOnPress;
  final double focusRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  void _activate() {
    if (widget.onTap == null) return;
    if (widget.sound) context.read<AudioService>().play(Sfx.tap);
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final state = PressState(
      enabled: enabled,
      hovered: _hovered,
      pressed: _pressed,
      focused: _focused,
    );
    Widget child = widget.builder(context, state);
    if (widget.scaleOnPress) {
      child = AnimatedScale(
        scale: _pressed && enabled ? 0.97 : 1,
        duration: const Duration(milliseconds: 90),
        child: child,
      );
    }
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      label: widget.label,
      hint: widget.hint,
      onTap: enabled ? _activate : null,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _activate(),
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) => _activate(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: enabled ? _activate : null,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.focusRadius),
              border: _focused
                  ? Border.all(color: Brand.brassHi, width: 2)
                  : null,
            ),
            child: widget.label == null
                ? child
                : ExcludeSemantics(child: child),
          ),
        ),
      ),
    );
  }
}
