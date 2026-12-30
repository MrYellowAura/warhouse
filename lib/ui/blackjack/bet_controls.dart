import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../services/settings.dart';
import '../format.dart';
import '../table/action_bar.dart';
import '../widgets/asset_image.dart';
import '../widgets/playing_card.dart';
import '../widgets/pressable.dart';

// The controls below a blackjack table, alone or in a duel.

/// Loads the pictures of the table. The chips come first: without them nobody
/// can bet. The 52 cards take a slow device a moment longer.
Future<void> precacheTable(BuildContext context, Settings settings) async {
  await Future.wait([
    for (final value in {...BetChips.small, ...BetChips.large})
      for (final kind in const ['', 'tilt_'])
        precacheImage(
          AssetImage('assets/chips/$kind$value.webp'),
          context,
          onError: (_, _) {},
        ),
  ]);
  if (context.mounted) await precacheCards(context, settings);
}

/// Keeps the controls together on wide screens.
class ControlFrame extends StatelessWidget {
  const ControlFrame({super.key, required this.style, required this.child});
  final BarStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: style == BarStyle.strip ? 1040 : 680,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: child,
      ),
    ),
  );
}

/// Buttons with something above them, or beside them on phones held sideways.
class ControlRows extends StatelessWidget {
  const ControlRows({
    super.key,
    required this.top,
    required this.buttons,
    required this.style,
    this.lastFlex = 1,
  });

  final Widget top;
  final List<Widget> buttons;
  final BarStyle style;

  /// How much wider the last button is.
  final int lastFlex;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, b) in buttons.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(flex: i == buttons.length - 1 ? lastFlex : 1, child: b),
        ],
      ],
    );
    if (style == BarStyle.strip) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 2, child: Center(child: top)),
          const SizedBox(width: 8),
          Expanded(flex: 3, child: row),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: Center(child: top)),
        const SizedBox(height: 4),
        SizedBox(height: 56, child: row),
      ],
    );
  }
}

/// What is being asked, above the buttons.
class ControlLine extends StatelessWidget {
  const ControlLine(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium!
            .copyWith(color: Brand.brassHi),
      ),
    ),
  );
}

/// Chips to add to the bet.
class BetChips extends StatelessWidget {
  const BetChips({
    super.key,
    required this.values,
    required this.canAdd,
    required this.onAdd,
  });

  final List<int> values;
  final bool Function(int value) canAdd;
  final void Function(int value) onAdd;

  static const small = [5, 25, 100, 500, 1000];
  static const large = [100, 500, 1000, 5000, 25000];

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final value in values)
          Pressable(
            onTap: canAdd(value) ? () => onAdd(value) : null,
            label: 'Bet ${Chips.full(value)} more',
            sound: false,
            focusRadius: 24,
            builder: (context, state) => Opacity(
              opacity: state.enabled ? 1 : 0.35,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                child: AssetPicture(
                  'assets/chips/$value.webp',
                  width: 46,
                  height: 46,
                  fallback: Center(child: Text(Chips.compact(value))),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
