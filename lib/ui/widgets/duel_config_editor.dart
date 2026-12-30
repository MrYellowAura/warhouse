import 'package:flutter/material.dart';

import '../../core/blackjack/blackjack.dart';
import '../../core/blackjack/duel_config.dart';
import '../format.dart';
import 'controls.dart';

/// Every rule of a blackjack duel.
class DuelConfigEditor extends StatelessWidget {
  const DuelConfigEditor({
    super.key,
    required this.config,
    required this.onChanged,
  });

  final DuelConfig config;
  final ValueChanged<DuelConfig> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StepperRow(
        title: 'Rounds',
        values: DuelConfig.roundChoices,
        selected: config.rounds,
        labelOf: (n) => '$n',
        onChanged: (n) => onChanged(config.copyWith(rounds: n)),
      ),
      StepperRow(
        title: 'Starting chips',
        values: DuelConfig.chipChoices,
        selected: config.startingChips,
        labelOf: Chips.full,
        onChanged: (n) => onChanged(config.copyWith(startingChips: n)),
      ),
      StepperRow(
        title: 'Turn clock',
        values: DuelConfig.clockChoices,
        selected: config.turnSeconds,
        labelOf: (n) => n == 0 ? 'Off' : '$n seconds',
        onChanged: (n) => onChanged(config.copyWith(turnSeconds: n)),
      ),
      StepperRow(
        title: 'Decks',
        values: BlackjackRules.deckChoices,
        selected: config.decks,
        labelOf: (n) => '$n',
        onChanged: (n) => onChanged(config.copyWith(decks: n)),
      ),
      ToggleRow(
        title: 'Dealer hits soft 17',
        value: config.hitsSoft17,
        onChanged: (v) => onChanged(config.copyWith(hitsSoft17: v)),
      ),
    ],
  );
}
