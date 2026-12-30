import 'dart:math';

import '../core/bots/bot_profile.dart';
import '../core/blackjack/duel_config.dart';
import '../core/game_config.dart';
import '../core/room_rules.dart';
import '../core/truce/truce_config.dart';
import 'store.dart';

/// A single player game ready to start: the rules and who to play against.
class GameSetup {
  const GameSetup({required this.config, required this.bots});

  final GameConfig config;

  /// Bot ids, one to eight of them, in seating order.
  final List<String> bots;

  static const defaults = GameSetup(
    config: GameConfig(),
    bots: ['finn', 'biscuit', 'rocco', 'olive', 'bruno'],
  );

  static const maxBots = GameConfig.seatLimit - 1;

  /// The rules with exactly enough seats for everybody.
  GameConfig get tableConfig => config.copyWith(maxSeats: bots.length + 1);

  List<BotProfile> get profiles => [
    for (final id in bots) ?BotProfile.byId(id),
  ];

  /// Problem in plain words, or null when the game can start.
  String? get problem =>
      bots.isEmpty ? 'Pick at least one opponent.' : config.problem;

  GameSetup copyWith({GameConfig? config, List<String>? bots}) =>
      GameSetup(config: config ?? this.config, bots: bots ?? this.bots);

  /// [count] different bots at random.
  static List<String> randomBots(int count) {
    final ids = [for (final b in BotProfile.all) b.id]..shuffle(Random());
    return ids.take(count.clamp(1, maxBots)).toList();
  }
}

/// Remembers the last game settings for single player and for hosting.
class SetupStore {
  SetupStore(this._store);

  static const _single = 'setup.single';
  static const _host = 'setup.host';
  static const _truce = 'setup.truce';
  final Store _store;

  GameSetup get single {
    final j = _store.read(_single);
    final bots = [
      for (final id in j.items<String>('bots').toSet())
        if (BotProfile.byId(id) != null) id,
    ];
    if (bots.isEmpty) return GameSetup.defaults;
    return GameSetup(
      config: GameConfig.fromJson(j.child('config').map),
      bots: bots.take(GameSetup.maxBots).toList(),
    );
  }

  set single(GameSetup value) => _store.write(_single, {
    'config': value.config.toJson(),
    'bots': value.bots,
  });

  /// The last match of The Truce against an unknown enemy.
  TruceConfig get truce => TruceConfig.fromJson({
    ..._store.read(_truce).map,
    'council': false,
    // Nobody is kept waiting.
    'turn': 0,
  });

  set truce(TruceConfig value) => _store.write(_truce, value.toJson());

  /// Where the rules of each game are kept.
  static String _rulesKey(GameKind game) => switch (game) {
    GameKind.poker => 'config',
    GameKind.blackjack => 'duel',
    GameKind.truce => 'truce',
  };

  ({RoomRules rules, String roomName, bool lan, bool internet}) hosting(
    GameKind game,
  ) {
    final j = _store.read(_host);
    final rules = j.child(_rulesKey(game)).map;
    return (
      rules: switch (game) {
        GameKind.poker => GameConfig.fromJson(rules),
        GameKind.blackjack => DuelConfig.fromJson(rules),
        GameKind.truce => TruceConfig.fromJson(rules),
      },
      roomName: j.text('roomName'),
      lan: j.flag('lan', fallback: true),
      internet: j.flag('internet', fallback: true),
    );
  }

  void saveHosting({
    required RoomRules rules,
    required String roomName,
    required bool lan,
    required bool internet,
  }) => _store.write(_host, {
    // The rules of the other games stay as they are.
    ..._store.read(_host).map,
    _rulesKey(rules.game): rules.toJson(),
    'roomName': roomName,
    'lan': lan,
    'internet': internet,
  });
}
