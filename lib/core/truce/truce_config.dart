import '../room_rules.dart';

/// The rules of a match of The Truce. Immutable and serialisable.
class TruceConfig implements RoomRules {
  const TruceConfig({
    this.council = false,
    this.random = false,
    this.rounds = 10,
    this.turnSeconds = 60,
  });

  static const roundChoices = [5, 10, 15];
  static const clockChoices = [0, 30, 45, 60, 90];

  /// Players in a War Council.
  static const councilMin = 4;
  static const councilMax = 8;

  /// Rounds that a match of random length always has.
  static const minRandomRounds = 3;

  /// A War Council with several pairs instead of a duel.
  final bool council;

  /// Ends by chance instead of after [rounds].
  final bool random;
  final int rounds;

  /// Seconds for a choice. Zero means no clock.
  final int turnSeconds;

  String get lengthLabel => random ? 'Random' : '$rounds rounds';

  @override
  GameKind get game => GameKind.truce;

  @override
  int get minPlayers => council ? councilMin : 2;

  @override
  int get maxSeats => council ? councilMax : 2;

  @override
  String? get problem => null;

  TruceConfig copyWith({
    bool? council,
    bool? random,
    int? rounds,
    int? turnSeconds,
  }) => TruceConfig(
    council: council ?? this.council,
    random: random ?? this.random,
    rounds: rounds ?? this.rounds,
    turnSeconds: turnSeconds ?? this.turnSeconds,
  );

  @override
  Map<String, Object?> toJson() => {
    'council': council,
    'random': random,
    'rounds': rounds,
    'turn': turnSeconds,
  };

  /// Tolerant of missing or unknown values, since it reads network data.
  factory TruceConfig.fromJson(Map<String, Object?> j) {
    const usual = TruceConfig();
    int pick(String key, List<int> choices, int fallback) =>
        choices.contains(j[key]) ? j[key]! as int : fallback;
    return TruceConfig(
      council: j['council'] == true,
      random: j['random'] == true,
      rounds: pick('rounds', roundChoices, usual.rounds),
      turnSeconds: pick('turn', clockChoices, usual.turnSeconds),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TruceConfig && '${other.toJson()}' == '${toJson()}';

  @override
  int get hashCode => '${toJson()}'.hashCode;
}
