import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/game_config.dart';
import '../format.dart';
import 'controls.dart';

extension GameConfigText on GameConfig {
  String get formatLabel =>
      format == GameFormat.cash ? 'Cash game' : 'Tournament';

  String get limitLabel => limitName(limit);

  String get blindsLabel =>
      '${Chips.compact(smallBlind)} / ${Chips.compact(bigBlind)}';

  /// One line for lists and lobbies.
  String get summary => [
    formatLabel,
    limitLabel,
    'Blinds $blindsLabel',
    '${Chips.short(startingStack)} chips',
  ].join('  ·  ');
}

String limitName(BettingLimit limit) => switch (limit) {
  BettingLimit.noLimit => 'No limit',
  BettingLimit.potLimit => 'Pot limit',
  BettingLimit.fixedLimit => 'Fixed limit',
};

/// Every rule of a game, for single player, hosting and the lobby.
class GameConfigEditor extends StatelessWidget {
  const GameConfigEditor({
    super.key,
    required this.config,
    required this.onChanged,
    this.showSeats = false,
    this.minSeats = GameConfig.minSeats,
  });

  final GameConfig config;
  final ValueChanged<GameConfig> onChanged;

  /// Multiplayer only: single player has exactly as many seats as players.
  final bool showSeats;

  /// Players already in the room.
  final int minSeats;

  static const _stacks = [
    200, 500, 1000, 1500, 2000, 3000, 5000, 10000, 20000, 50000, 100000, //
  ];
  static const _blinds = [
    (1, 2), (2, 5), (5, 10), (10, 20), (15, 30), (25, 50), (50, 100), //
    (100, 200), (250, 500), (500, 1000),
  ];
  static const _levels = [0, 4, 6, 8, 10, 15, 20, 30];
  static const _clocks = [0, 10, 15, 20, 30, 45, 60, 90];

  /// The offered values plus the current one, should it be unusual.
  static List<int> _with(List<int> values, int current) =>
      {...values, current}.toList()..sort();

  static List<int> antes(int bigBlind) => {
    0,
    for (final f in const [0.1, 0.25, 0.5, 1.0])
      if ((bigBlind * f).round() > 0) (bigBlind * f).round(),
  }.toList();

  void _setBlinds((int, int) blinds) {
    // Keep the ante in proportion to the big blind.
    final before = antes(config.bigBlind);
    final after = antes(blinds.$2);
    final step = before.indexOf(config.ante);
    onChanged(
      config.copyWith(
        smallBlind: blinds.$1,
        bigBlind: blinds.$2,
        ante: step < 0 ? 0 : after[step.clamp(0, after.length - 1)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tournament = config.format == GameFormat.tournament;
    final blinds = {..._blinds, (config.smallBlind, config.bigBlind)}.toList()
      ..sort((a, b) => a.$2.compareTo(b.$2));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingRow(
          title: 'Format',
          detail: tournament
              ? 'Blinds rise and the last player standing wins.'
              : 'Steady blinds. Leave whenever you like.',
          below: true,
          control: ChoiceBar(
            values: GameFormat.values,
            selected: config.format,
            labelOf: (f) => f == GameFormat.cash ? 'Cash game' : 'Tournament',
            onChanged: (f) => onChanged(
              config.copyWith(
                format: f,
                handsPerLevel: f == GameFormat.cash
                    ? 0
                    : config.handsPerLevel == 0
                    ? 8
                    : null,
              ),
            ),
          ),
        ),
        SettingRow(
          title: 'Betting',
          detail: switch (config.limit) {
            BettingLimit.noLimit => 'Bet anything up to your whole stack.',
            BettingLimit.potLimit => 'Bet up to the size of the pot.',
            BettingLimit.fixedLimit => 'Every bet and raise has a set size.',
          },
          below: true,
          control: ChoiceBar(
            values: BettingLimit.values,
            selected: config.limit,
            labelOf: limitName,
            onChanged: (l) => onChanged(config.copyWith(limit: l)),
          ),
        ),
        SettingRow(
          title: 'Speed',
          below: true,
          control: ChoiceBar(
            values: GameSpeed.values,
            selected: config.speed,
            labelOf: (s) => switch (s) {
              GameSpeed.relaxed => 'Relaxed',
              GameSpeed.normal => 'Normal',
              GameSpeed.fast => 'Fast',
            },
            onChanged: (s) => onChanged(config.copyWith(speed: s)),
          ),
        ),
        const SizedBox(height: Gap.s),
        const Divider(),
        const SizedBox(height: Gap.s),
        if (showSeats)
          StepperRow(
            title: 'Seats',
            values: [for (var n = minSeats; n <= GameConfig.seatLimit; n++) n],
            selected: config.maxSeats.clamp(minSeats, GameConfig.seatLimit),
            labelOf: (n) => '$n players',
            onChanged: (n) => onChanged(config.copyWith(maxSeats: n)),
          ),
        StepperRow(
          title: 'Starting chips',
          detail:
              '${Chips.full(config.startingStack ~/ config.bigBlind)} big blinds',
          values: _with(_stacks, config.startingStack),
          selected: config.startingStack,
          labelOf: Chips.full,
          onChanged: (v) => onChanged(config.copyWith(startingStack: v)),
        ),
        StepperRow(
          title: 'Blinds',
          values: blinds,
          selected: (config.smallBlind, config.bigBlind),
          labelOf: (b) => '${b.$1} / ${b.$2}',
          onChanged: _setBlinds,
        ),
        StepperRow(
          title: 'Ante',
          detail: 'Paid by everyone, every hand',
          values: _with(antes(config.bigBlind), config.ante),
          selected: config.ante,
          labelOf: (v) => v == 0 ? 'None' : Chips.full(v),
          onChanged: (v) => onChanged(config.copyWith(ante: v)),
        ),
        StepperRow(
          title: 'Blinds go up',
          values: _with(_levels, config.handsPerLevel),
          selected: config.handsPerLevel,
          labelOf: (v) => v == 0 ? 'Never' : 'Every $v hands',
          onChanged: (v) => onChanged(config.copyWith(handsPerLevel: v)),
        ),
        StepperRow(
          title: 'Turn clock',
          values: _with(_clocks, config.turnSeconds),
          selected: config.turnSeconds,
          labelOf: (v) => v == 0 ? 'Off' : '$v seconds',
          onChanged: (v) => onChanged(config.copyWith(turnSeconds: v)),
        ),
        if (!tournament)
          ToggleRow(
            title: 'Rebuys',
            detail: 'Buy in again after losing everything',
            value: config.allowRebuy,
            onChanged: (v) => onChanged(config.copyWith(allowRebuy: v)),
          ),
      ],
    );
  }
}
