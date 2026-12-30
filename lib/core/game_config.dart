import 'dart:math';

import 'room_rules.dart';

enum GameFormat {
  /// Fixed blinds, players may rebuy when they run out of chips.
  cash,

  /// Rising blinds, no rebuys, last player standing wins.
  tournament,
}

enum BettingLimit { noLimit, potLimit, fixedLimit }

enum GameSpeed { relaxed, normal, fast }

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

int _int(Object? v, int fallback, int min, int max) =>
    v is num && v.isFinite ? v.toInt().clamp(min, max) : fallback;

/// Everything that can be customised about a game. Immutable and serialisable.
class GameConfig implements RoomRules {
  const GameConfig({
    this.format = GameFormat.cash,
    this.limit = BettingLimit.noLimit,
    this.speed = GameSpeed.normal,
    this.startingStack = 2000,
    this.smallBlind = 10,
    this.bigBlind = 20,
    this.ante = 0,
    this.handsPerLevel = 0,
    this.turnSeconds = 30,
    this.maxSeats = 6,
    this.allowRebuy = true,
  });

  static const minSeats = 2;
  static const seatLimit = 9;

  @override
  GameKind get game => GameKind.poker;

  @override
  int get minPlayers => minSeats;

  final GameFormat format;
  final BettingLimit limit;
  final GameSpeed speed;
  final int startingStack;
  final int smallBlind;
  final int bigBlind;
  final int ante;

  /// Blinds go up after this many hands. Zero keeps them fixed.
  final int handsPerLevel;

  /// Seconds to act before an automatic check or fold. Zero means no clock.
  final int turnSeconds;

  /// Seats at the table, from [minSeats] to [seatLimit].
  @override
  final int maxSeats;

  /// Cash games only: may a broke player buy another starting stack?
  final bool allowRebuy;

  bool get rebuysEnabled => format == GameFormat.cash && allowRebuy;

  static const List<double> _levels = [
    1, 1.5, 2, 3, 4, 6, 8, 10, 15, 20, 30, 40, 60, 80, 100, 150, 200, 300, //
    400, 600, 800, 1000,
  ];

  int levelForHand(int handNumber) => handsPerLevel <= 0 || handNumber < 1
      ? 0
      : min((handNumber - 1) ~/ handsPerLevel, _levels.length - 1);

  int bigBlindAt(int level) => _scaled(bigBlind, level);
  int smallBlindAt(int level) =>
      min(_scaled(smallBlind, level), bigBlindAt(level));
  int anteAt(int level) => ante == 0 ? 0 : _scaled(ante, level);

  static int _scaled(int base, int level) =>
      max(1, (base * _levels[level.clamp(0, _levels.length - 1)]).round());

  /// Problem with these settings in plain words, or null when playable.
  @override
  String? get problem {
    if (smallBlind < 1 || bigBlind < 1) return 'Blinds must be at least 1.';
    if (smallBlind > bigBlind) {
      return 'The small blind cannot be larger than the big blind.';
    }
    if (ante > bigBlind) return 'The ante cannot be larger than the big blind.';
    if (startingStack < bigBlind * 5) {
      return 'The starting stack must be at least 5 big blinds.';
    }
    return null;
  }

  GameConfig copyWith({
    GameFormat? format,
    BettingLimit? limit,
    GameSpeed? speed,
    int? startingStack,
    int? smallBlind,
    int? bigBlind,
    int? ante,
    int? handsPerLevel,
    int? turnSeconds,
    int? maxSeats,
    bool? allowRebuy,
  }) => GameConfig(
    format: format ?? this.format,
    limit: limit ?? this.limit,
    speed: speed ?? this.speed,
    startingStack: startingStack ?? this.startingStack,
    smallBlind: smallBlind ?? this.smallBlind,
    bigBlind: bigBlind ?? this.bigBlind,
    ante: ante ?? this.ante,
    handsPerLevel: handsPerLevel ?? this.handsPerLevel,
    turnSeconds: turnSeconds ?? this.turnSeconds,
    maxSeats: maxSeats ?? this.maxSeats,
    allowRebuy: allowRebuy ?? this.allowRebuy,
  );

  @override
  Map<String, Object?> toJson() => {
    'format': format.name,
    'limit': limit.name,
    'speed': speed.name,
    'stack': startingStack,
    'sb': smallBlind,
    'bb': bigBlind,
    'ante': ante,
    'levelHands': handsPerLevel,
    'turn': turnSeconds,
    'seats': maxSeats,
    'rebuy': allowRebuy,
  };

  /// Tolerant of missing or out-of-range values, since it reads network data.
  factory GameConfig.fromJson(Map<String, Object?> j) => GameConfig(
    format: _enum(GameFormat.values, j['format'], GameFormat.cash),
    limit: _enum(BettingLimit.values, j['limit'], BettingLimit.noLimit),
    speed: _enum(GameSpeed.values, j['speed'], GameSpeed.normal),
    startingStack: _int(j['stack'], 2000, 1, 1000000000),
    smallBlind: _int(j['sb'], 10, 1, 100000000),
    bigBlind: _int(j['bb'], 20, 1, 100000000),
    ante: _int(j['ante'], 0, 0, 100000000),
    handsPerLevel: _int(j['levelHands'], 0, 0, 1000),
    turnSeconds: _int(j['turn'], 30, 0, 600),
    maxSeats: _int(j['seats'], 6, minSeats, seatLimit),
    allowRebuy: j['rebuy'] is bool ? j['rebuy']! as bool : true,
  );

  @override
  bool operator ==(Object other) =>
      other is GameConfig && '${other.toJson()}' == '${toJson()}';

  @override
  int get hashCode => '${toJson()}'.hashCode;
}
