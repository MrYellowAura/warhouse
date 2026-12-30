import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/truce/truce_config.dart';
import 'controls.dart';
import 'layout.dart';

/// Every rule of The Truce.
class TruceConfigEditor extends StatelessWidget {
  const TruceConfigEditor({
    super.key,
    required this.config,
    required this.onChanged,
    this.alone = false,
    this.players = 0,
  });

  final TruceConfig config;
  final ValueChanged<TruceConfig> onChanged;

  /// Only what matters against an enemy.
  final bool alone;

  /// People already in the room.
  final int players;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!alone)
        SettingRow(
          title: 'Players',
          below: true,
          detail: config.council
              ? '4 to 8 players, a new opponent each round'
              : 'Two players',
          control: ChoiceBar<bool>(
            values: const [false, true],
            selected: config.council,
            labelOf: (council) => council ? 'War Council' : 'Duel',
            onChanged: players > 2
                ? null
                : (v) => onChanged(config.copyWith(council: v)),
          ),
        ),
      SettingRow(
        title: 'Length',
        below: true,
        control: ChoiceBar(
          values: const [...TruceConfig.roundChoices, 0],
          selected: config.random ? 0 : config.rounds,
          labelOf: (n) => n == 0 ? 'Random' : '$n rounds',
          onChanged: (n) => onChanged(
            n == 0
                ? config.copyWith(random: true)
                : config.copyWith(random: false, rounds: n),
          ),
        ),
      ),
      if (config.random)
        const Padding(
          padding: EdgeInsets.only(bottom: Gap.s),
          child: Note(
            'At least 3 rounds. Then every round has a 20% chance to be the '
            'last, and nobody can know it before.',
          ),
        ),
      if (!alone)
        StepperRow(
          title: 'Clock',
          detail: 'When it runs out, you share',
          values: TruceConfig.clockChoices,
          selected: config.turnSeconds,
          labelOf: (n) => n == 0 ? 'Off' : '$n seconds',
          onChanged: (n) => onChanged(config.copyWith(turnSeconds: n)),
        ),
    ],
  );
}
