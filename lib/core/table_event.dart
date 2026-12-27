import 'cards.dart';

/// Something that just happened at the table. The UI uses these for sound,
/// animation and the hand log. State always comes from the `TableView`.
enum TableEventType {
  handStarted, // amount = hand number
  blindsUp, // amount = new big blind
  antePosted, // seat, amount
  blindPosted, // seat, amount
  holeDealt, // seat; cards are never included
  fold, // seat
  check, // seat
  call, // seat, amount = chips added, allIn
  bet, // seat, amount = street total, allIn
  raise, // seat, amount = street total, allIn
  uncalledReturned, // seat, amount
  streetDealt, // cards = the new board cards
  cardsRevealed, // seat, cards
  potAwarded, // seat, amount, text = winning hand or empty
  handEnded,
  playerJoined, // seat, text = name
  playerLeft, // seat, text = name
  playerBusted, // seat, amount = finishing place, 0 in cash games
  playerRebought, // seat, amount
  emote, // seat, text = emote id
  gameOver, // seat = winner
}

class TableEvent {
  const TableEvent(
    this.type, {
    this.seat = -1,
    this.amount = 0,
    this.cards = const [],
    this.text = '',
    this.allIn = false,
  });

  final TableEventType type;

  /// Seat concerned, or -1.
  final int seat;
  final int amount;
  final List<PlayingCard> cards;
  final String text;
  final bool allIn;

  Map<String, Object?> toJson() => {
    'e': type.name,
    if (seat >= 0) 's': seat,
    if (amount != 0) 'a': amount,
    if (cards.isNotEmpty) 'c': [for (final c in cards) c.id],
    if (text.isNotEmpty) 't': text,
    if (allIn) 'ai': true,
  };

  /// Returns null for event types this version does not know.
  static TableEvent? tryParse(Object? json) {
    if (json is! Map) return null;
    final type = TableEventType.values.asNameMap()[json['e']];
    if (type == null) return null;
    return TableEvent(
      type,
      seat: json['s'] as int? ?? -1,
      amount: json['a'] as int? ?? 0,
      cards: [
        for (final id in json['c'] as List? ?? const [])
          PlayingCard.fromId(id as int),
      ],
      text: json['t'] as String? ?? '',
      allIn: json['ai'] == true,
    );
  }

  @override
  String toString() =>
      '${type.name}(${[if (seat >= 0) 'seat $seat', if (amount != 0) '$amount', if (cards.isNotEmpty) '$cards', if (text.isNotEmpty) text, if (allIn) 'all-in'].join(', ')})';
}
