import 'dart:math';

/// Card suits, in the order used by [PlayingCard.id].
enum Suit {
  clubs('c'),
  diamonds('d'),
  hearts('h'),
  spades('s');

  const Suit(this.letter);
  final String letter;

  bool get isRed => this == diamonds || this == hearts;
}

const String _rankChars = '23456789tjqka';

/// An immutable playing card. [rank] runs from 2 to 14, where 14 is the ace.
class PlayingCard implements Comparable<PlayingCard> {
  const PlayingCard._(this.id);

  /// Shared instance for [id], which is `(rank - 2) * 4 + suit.index`.
  factory PlayingCard.fromId(int id) => all[id];

  factory PlayingCard.of(int rank, Suit suit) =>
      all[(rank - 2) * 4 + suit.index];

  /// Parses codes such as `As`, `td` or `10h`.
  factory PlayingCard.parse(String code) {
    final c = code.trim().toLowerCase().replaceFirst('10', 't');
    if (c.length == 2) {
      final r = _rankChars.indexOf(c[0]);
      final s = 'cdhs'.indexOf(c[1]);
      if (r >= 0 && s >= 0) return all[r * 4 + s];
    }
    throw FormatException('Not a playing card', code);
  }

  /// Parses a space-separated list such as `As Kd 7h`.
  static List<PlayingCard> parseAll(String codes) => [
    for (final c in codes.split(RegExp(r'\s+')))
      if (c.isNotEmpty) PlayingCard.parse(c),
  ];

  static final List<PlayingCard> all = List.unmodifiable([
    for (var i = 0; i < 52; i++) PlayingCard._(i),
  ]);

  final int id;

  int get rank => (id >> 2) + 2;
  Suit get suit => Suit.values[id & 3];

  /// Two-character lower-case code, also the asset file name: `as`, `td`.
  String get code => '${_rankChars[rank - 2]}${suit.letter}';

  String get rankLabel => switch (rank) {
    14 => 'A',
    13 => 'K',
    12 => 'Q',
    11 => 'J',
    _ => '$rank',
  };

  /// Spoken form for screen readers: `ace of spades`.
  String get spokenName {
    final r = switch (rank) {
      14 => 'ace',
      13 => 'king',
      12 => 'queen',
      11 => 'jack',
      _ => '$rank',
    };
    return '$r of ${suit.name}';
  }

  @override
  int compareTo(PlayingCard other) => id.compareTo(other.id);

  @override
  bool operator ==(Object other) => other is PlayingCard && other.id == id;

  @override
  int get hashCode => id;

  @override
  String toString() => code;
}

/// A 52-card deck. Uses a cryptographically secure shuffle unless a [Random]
/// is supplied, which tests do to get repeatable hands.
class Deck {
  Deck.shuffled([Random? random]) : _cards = List.of(PlayingCard.all) {
    _cards.shuffle(random ?? Random.secure());
  }

  /// A deck that deals exactly [cards], first element first.
  Deck.stacked(List<PlayingCard> cards)
    : _cards = List.of(cards.reversed),
      assert(cards.toSet().length == cards.length, 'duplicate cards');

  final List<PlayingCard> _cards;

  int get remaining => _cards.length;

  /// The cards still to come, next one first.
  List<PlayingCard> get cards => _cards.reversed.toList();

  PlayingCard deal() => _cards.removeLast();
}
