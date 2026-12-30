import '../room_rules.dart';
import 'blackjack.dart';

/// The rules of a blackjack duel. Immutable and serialisable.
class DuelConfig implements RoomRules {
  const DuelConfig({
    this.rounds = 10,
    this.startingChips = 1000,
    this.decks = 6,
    this.hitsSoft17 = false,
    this.turnSeconds = 20,
  });

  static const roundChoices = [5, 10, 15, 20, 30];
  static const chipChoices = [500, 1000, 2500, 5000, 10000];
  static const clockChoices = [0, 10, 15, 20, 30, 45, 60];

  /// The smallest bet. Whoever cannot pay it has lost.
  static const minBet = 25;

  final int rounds;
  final int startingChips;
  final int decks;
  final bool hitsSoft17;

  /// Seconds for a bet or a decision. Zero means no clock.
  final int turnSeconds;

  BlackjackRules get table =>
      BlackjackRules(decks: decks, hitsSoft17: hitsSoft17);

  @override
  GameKind get game => GameKind.blackjack;

  @override
  int get minPlayers => 2;

  @override
  int get maxSeats => 2;

  @override
  String? get problem => null;

  DuelConfig copyWith({
    int? rounds,
    int? startingChips,
    int? decks,
    bool? hitsSoft17,
    int? turnSeconds,
  }) => DuelConfig(
    rounds: rounds ?? this.rounds,
    startingChips: startingChips ?? this.startingChips,
    decks: decks ?? this.decks,
    hitsSoft17: hitsSoft17 ?? this.hitsSoft17,
    turnSeconds: turnSeconds ?? this.turnSeconds,
  );

  @override
  Map<String, Object?> toJson() => {
    'rounds': rounds,
    'chips': startingChips,
    'decks': decks,
    'soft17': hitsSoft17,
    'turn': turnSeconds,
  };

  /// Tolerant of missing or unknown values, since it reads network data.
  factory DuelConfig.fromJson(Map<String, Object?> j) {
    const usual = DuelConfig();
    int pick(String key, List<int> choices, int fallback) =>
        choices.contains(j[key]) ? j[key]! as int : fallback;
    return DuelConfig(
      rounds: pick('rounds', roundChoices, usual.rounds),
      startingChips: pick('chips', chipChoices, usual.startingChips),
      decks: pick('decks', BlackjackRules.deckChoices, usual.decks),
      hitsSoft17: j['soft17'] == true,
      turnSeconds: pick('turn', clockChoices, usual.turnSeconds),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DuelConfig && '${other.toJson()}' == '${toJson()}';

  @override
  int get hashCode => '${toJson()}'.hashCode;
}
