import 'package:flutter/widgets.dart';

import '../core/blackjack/duel_config.dart';
import '../core/game_config.dart';
import '../core/room_rules.dart';
import '../core/truce/truce_config.dart';
import '../game/duel_session.dart';
import '../game/table_session.dart';
import '../game/truce_session.dart';
import '../net/room.dart';
import 'blackjack/blackjack_screen.dart';
import 'blackjack/duel_screen.dart';
import 'format.dart';
import 'screens/single_player_screen.dart';
import 'screens/truce_setup_screen.dart';
import 'table/table_game.dart';
import 'table/table_screen.dart';
import 'truce/truce_screen.dart';
import 'widgets/duel_config_editor.dart';
import 'widgets/game_config_editor.dart';
import 'widgets/truce_config_editor.dart';

/// Everything the menus have to know about a game. A new game adds a
/// [GameKind] and one of these, and appears in the menus by itself.
abstract class GameUi {
  const GameUi();

  static GameUi of(GameKind kind) => switch (kind) {
    GameKind.poker => const _Poker(),
    GameKind.blackjack => const _Blackjack(),
    GameKind.truce => const _Truce(),
  };

  static List<GameUi> get all => [for (final k in GameKind.values) of(k)];

  GameKind get kind;
  String get title => kind.title;

  /// Poster in the menus, 640x480.
  String get picture;

  /// How many can play together, or null when it is for one player only.
  String? get players;

  /// Where a single player begins, or null when it is for several only.
  Widget? get single;

  /// The rules for hosting it, as a form.
  Widget editor(
    RoomRules rules,
    ValueChanged<RoomRules> onChanged, {
    int playersInRoom = 0,
  });

  /// The rules in one line, and one by one with their names.
  String summary(RoomRules rules);
  List<(String, String)> details(RoomRules rules);

  /// The table, for the host of [room] and for a guest with a [session].
  Widget hostTable(HostedRoom room);
  Widget guestTable(GameSession session);
}

String _clock(int seconds) => seconds == 0 ? 'Off' : '$seconds seconds';

class _Poker extends GameUi {
  const _Poker();

  @override
  GameKind get kind => GameKind.poker;

  @override
  String get picture => 'assets/ui/game_poker.webp';

  @override
  String get players => '${GameConfig.minSeats}–${GameConfig.seatLimit}';

  @override
  Widget get single => const SinglePlayerScreen();

  @override
  Widget editor(
    RoomRules rules,
    ValueChanged<RoomRules> onChanged, {
    int playersInRoom = 0,
  }) => GameConfigEditor(
    config: rules as GameConfig,
    showSeats: true,
    minSeats: playersInRoom.clamp(GameConfig.minSeats, GameConfig.seatLimit),
    onChanged: onChanged,
  );

  @override
  String summary(RoomRules rules) => (rules as GameConfig).summary;

  @override
  List<(String, String)> details(RoomRules rules) {
    final config = rules as GameConfig;
    return [
      ('Format', config.formatLabel),
      ('Betting', config.limitLabel),
      ('Blinds', config.blindsLabel),
      if (config.ante > 0) ('Ante', Chips.full(config.ante)),
      ('Starting chips', Chips.full(config.startingStack)),
      if (config.handsPerLevel > 0)
        ('Blinds go up', 'Every ${config.handsPerLevel} hands'),
      ('Turn clock', _clock(config.turnSeconds)),
      if (config.format == GameFormat.cash)
        ('Rebuys', config.allowRebuy ? 'Allowed' : 'No'),
    ];
  }

  @override
  Widget hostTable(HostedRoom room) {
    TableSession start() => room.startGame() as TableSession;
    return TableScreen(TableGame(open: start, playAgain: (_) => start()));
  }

  @override
  Widget guestTable(GameSession session) =>
      TableScreen(TableGame(open: () => session as TableSession));
}

class _Blackjack extends GameUi {
  const _Blackjack();

  @override
  GameKind get kind => GameKind.blackjack;

  @override
  String get picture => 'assets/ui/game_blackjack.webp';

  @override
  String get players => '1v1';

  @override
  Widget get single => const BlackjackScreen();

  @override
  Widget editor(
    RoomRules rules,
    ValueChanged<RoomRules> onChanged, {
    int playersInRoom = 0,
  }) => DuelConfigEditor(config: rules as DuelConfig, onChanged: onChanged);

  @override
  String summary(RoomRules rules) {
    final config = rules as DuelConfig;
    return '${config.rounds} rounds  ·  '
        '${Chips.short(config.startingChips)} chips';
  }

  @override
  List<(String, String)> details(RoomRules rules) {
    final config = rules as DuelConfig;
    return [
      ('Rounds', '${config.rounds}'),
      ('Starting chips', Chips.full(config.startingChips)),
      ('Decks', '${config.decks}'),
      ('Dealer', config.hitsSoft17 ? 'Hits soft 17' : 'Stands on 17'),
      ('Turn clock', _clock(config.turnSeconds)),
    ];
  }

  @override
  Widget hostTable(HostedRoom room) => DuelScreen.host(room);

  @override
  Widget guestTable(GameSession session) =>
      DuelScreen.guest(session as DuelSession);
}

class _Truce extends GameUi {
  const _Truce();

  @override
  GameKind get kind => GameKind.truce;

  @override
  String get picture => 'assets/ui/game_truce.webp';

  @override
  String get players => '2–${TruceConfig.councilMax}';

  @override
  Widget get single => const TruceSetupScreen();

  @override
  Widget editor(
    RoomRules rules,
    ValueChanged<RoomRules> onChanged, {
    int playersInRoom = 0,
  }) => TruceConfigEditor(
    config: rules as TruceConfig,
    players: playersInRoom,
    onChanged: onChanged,
  );

  static String _mode(TruceConfig config) =>
      config.council ? 'War Council' : 'Duel';

  @override
  String summary(RoomRules rules) {
    final config = rules as TruceConfig;
    return '${_mode(config)}  ·  ${config.lengthLabel}';
  }

  @override
  List<(String, String)> details(RoomRules rules) {
    final config = rules as TruceConfig;
    return [
      ('Mode', _mode(config)),
      ('Length', config.lengthLabel),
      if (config.random) ('Ends', '20% a round, from round 3'),
      ('Clock', _clock(config.turnSeconds)),
    ];
  }

  @override
  Widget hostTable(HostedRoom room) => TruceScreen.host(room);

  @override
  Widget guestTable(GameSession session) =>
      TruceScreen.guest(session as TruceSession);
}
