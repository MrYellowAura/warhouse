import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'buttons.dart';
import 'pressable.dart';

/// A row of mutually exclusive choices.
class ChoiceBar<T> extends StatelessWidget {
  const ChoiceBar({
    super.key,
    required this.values,
    required this.selected,
    required this.onChanged,
    required this.labelOf,
  });

  final List<T> values;
  final T selected;
  final ValueChanged<T>? onChanged;
  final String Function(T) labelOf;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Brand.nightDeep,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Brand.slateHi),
      ),
      child: Row(
        children: [
          for (final value in values)
            Expanded(
              child: Pressable(
                onTap: onChanged == null ? null : () => onChanged!(value),
                label: labelOf(value),
                selected: value == selected,
                focusRadius: 10,
                builder: (context, state) {
                  final on = value == selected;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: on
                          ? Brand.brass
                          : state.active
                          ? Brand.slateHi
                          : Brand.slateHi.withValues(alpha: 0),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        labelOf(value),
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          color: on
                              ? Brand.onBrass
                              : state.enabled
                              ? Brand.ivory
                              : Brand.mist,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// A named setting with its control on the right, or below when [below].
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    required this.control,
    this.detail,
    this.below = false,
  });

  final String title;
  final String? detail;
  final Widget control;
  final bool below;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: theme.labelLarge),
        if (detail != null) Text(detail!, style: theme.bodySmall),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.s),
      child: below
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                const SizedBox(height: Gap.s),
                control,
              ],
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: Gap.m),
                  control,
                ],
              ),
            ),
    );
  }
}

/// An on/off setting. The whole row is the touch target.
class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.detail,
  });

  final String title;
  final String? detail;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onChanged == null ? null : () => onChanged!(!value),
    label: detail == null ? title : '$title. $detail',
    toggled: value,
    scaleOnPress: false,
    builder: (context, state) => Opacity(
      opacity: state.enabled ? 1 : 0.5,
      child: SettingRow(
        title: title,
        detail: detail,
        control: IgnorePointer(
          child: ExcludeFocus(
            child: Switch(value: value, onChanged: (_) {}),
          ),
        ),
      ),
    ),
  );
}

/// Steps through a list of values with minus and plus.
class StepperRow<T> extends StatelessWidget {
  const StepperRow({
    super.key,
    required this.title,
    required this.values,
    required this.selected,
    required this.onChanged,
    required this.labelOf,
    this.detail,
  });

  final String title;
  final String? detail;
  final List<T> values;
  final T selected;
  final ValueChanged<T>? onChanged;
  final String Function(T) labelOf;

  @override
  Widget build(BuildContext context) {
    final index = values.indexOf(selected);
    VoidCallback? step(int by) {
      final next = index + by;
      return onChanged == null || next < 0 || next >= values.length
          ? null
          : () => onChanged!(values[next]);
    }

    return SettingRow(
      title: title,
      detail: detail,
      control: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StepButton(
            Icons.remove_rounded,
            label: '$title, previous',
            onTap: step(-1),
          ),
          Semantics(
            liveRegion: true,
            child: SizedBox(
              width: 92,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  labelOf(selected),
                  style: Type.number.copyWith(fontSize: 18),
                ),
              ),
            ),
          ),
          StepButton(Icons.add_rounded, label: '$title, next', onTap: step(1)),
        ],
      ),
    );
  }
}

/// Square minus or plus button.
class StepButton extends StatelessWidget {
  const StepButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.size = 44,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: label,
    builder: (context, state) => AnimatedOpacity(
      duration: const Duration(milliseconds: 120),
      opacity: state.enabled ? 1 : 0.35,
      child: Container(
        width: size,
        height: size,
        decoration: AppButton.surface(ButtonKind.secondary, state, radius: 12),
        child: Icon(icon, size: 22, color: Brand.ivory),
      ),
    ),
  );
}
