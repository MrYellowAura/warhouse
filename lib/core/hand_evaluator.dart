import 'cards.dart';

enum HandCategory {
  highCard('High card', 1),
  pair('Pair', 2),
  twoPair('Two pair', 4),
  threeOfAKind('Three of a kind', 3),
  straight('Straight', 5),
  flush('Flush', 5),
  fullHouse('Full house', 5),
  fourOfAKind('Four of a kind', 4),
  straightFlush('Straight flush', 5),
  royalFlush('Royal flush', 5);

  const HandCategory(this.label, this.cards);
  final String label;

  /// How many cards it takes. The rest of the five are kickers.
  final int cards;
}

/// The best five-card hand that can be made from a set of cards.
class HandRank implements Comparable<HandRank> {
  const HandRank._(this.score, this.best);

  /// Higher is better and equal scores split the pot.
  final int score;

  /// The five cards that make the hand, most significant first. Shorter when
  /// fewer than five cards were evaluated.
  final List<PlayingCard> best;

  /// Only the cards that give the hand its name: two for a pair, four for two
  /// pair, one for a high card. Kickers, which merely fill the hand up to five
  /// cards, are left out.
  List<PlayingCard> get made => best.take(category.cards).toList();

  HandCategory get category =>
      HandCategory.values[HandEvaluator.categoryOf(score)];

  /// Human-readable name such as `Full house, kings over fours`.
  String get description {
    int r(int i) => (score >> (16 - 4 * i)) & 0xF;
    return switch (category) {
      HandCategory.highCard => '${_cap(_one(r(0)))} high',
      HandCategory.pair => 'Pair of ${_many(r(0))}',
      HandCategory.twoPair => 'Two pair, ${_many(r(0))} and ${_many(r(1))}',
      HandCategory.threeOfAKind => 'Three ${_many(r(0))}',
      HandCategory.straight => 'Straight to the ${_one(r(0))}',
      HandCategory.flush => 'Flush, ${_one(r(0))} high',
      HandCategory.fullHouse =>
        'Full house, ${_many(r(0))} over ${_many(r(1))}',
      HandCategory.fourOfAKind => 'Four ${_many(r(0))}',
      HandCategory.straightFlush => 'Straight flush to the ${_one(r(0))}',
      HandCategory.royalFlush => 'Royal flush',
    };
  }

  static const _names = [
    'two', 'three', 'four', 'five', 'six', 'seven', 'eight', //
    'nine', 'ten', 'jack', 'queen', 'king', 'ace',
  ];
  static String _one(int rank) => _names[rank - 2];
  static String _many(int rank) => rank == 6 ? 'sixes' : '${_one(rank)}s';
  static String _cap(String s) => s[0].toUpperCase() + s.substring(1);

  @override
  int compareTo(HandRank other) => score.compareTo(other.score);

  @override
  String toString() => '$description $best';
}

/// Evaluates two to seven cards.
///
/// A score packs the category above five 4-bit ranks, so plain integer
/// comparison orders hands correctly.
abstract final class HandEvaluator {
  static int categoryOf(int score) => score >> 20;

  /// Fast path used by simulations: the score only, from card ids.
  static int scoreIds(List<int> ids) {
    // Count of each rank packed in nibbles would need 52 bits, which is unsafe
    // on the web, so ranks are tracked as 13-bit masks by multiplicity.
    var c0 = 0, c1 = 0, c2 = 0, c3 = 0;
    var n0 = 0, n1 = 0, n2 = 0, n3 = 0;
    var once = 0, twice = 0, thrice = 0, four = 0;
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      final bit = 1 << (id >> 2);
      switch (id & 3) {
        case 0:
          c0 |= bit;
          n0++;
        case 1:
          c1 |= bit;
          n1++;
        case 2:
          c2 |= bit;
          n2++;
        default:
          c3 |= bit;
          n3++;
      }
      four |= thrice & bit;
      thrice |= twice & bit;
      twice |= once & bit;
      once |= bit;
    }

    final flush = n0 >= 5
        ? c0
        : n1 >= 5
        ? c1
        : n2 >= 5
        ? c2
        : n3 >= 5
        ? c3
        : 0;
    if (flush != 0) {
      final high = _straightHigh(flush);
      if (high == 14) return (9 << 20) | (14 << 16);
      if (high > 0) return (8 << 20) | (high << 16);
    }
    if (four != 0) {
      final q = _top(four);
      return (7 << 20) | (q << 16) | (_kickers(once & ~_bit(q), 1) << 12);
    }
    if (thrice != 0) {
      final t = _top(thrice);
      final rest = twice & ~_bit(t);
      if (rest != 0) return (6 << 20) | (t << 16) | (_top(rest) << 12);
    }
    if (flush != 0) return (5 << 20) | _kickers(flush, 5);
    final straight = _straightHigh(once);
    if (straight > 0) return (4 << 20) | (straight << 16);
    if (thrice != 0) {
      final t = _top(thrice);
      return (3 << 20) | (t << 16) | (_kickers(once & ~_bit(t), 2) << 8);
    }
    if (twice != 0) {
      final p = _top(twice);
      final rest = twice & ~_bit(p);
      if (rest != 0) {
        final q = _top(rest);
        return (2 << 20) |
            (p << 16) |
            (q << 12) |
            (_kickers(once & ~_bit(p) & ~_bit(q), 1) << 8);
      }
      return (1 << 20) | (p << 16) | (_kickers(once & ~_bit(p), 3) << 4);
    }
    return _kickers(once, 5);
  }

  /// Full evaluation, including which five cards make the hand.
  static HandRank evaluate(Iterable<PlayingCard> cards) {
    final list = cards.toList();
    assert(list.length >= 2 && list.length <= 7);
    final score = scoreIds([for (final c in list) c.id]);
    return HandRank._(score, _bestFive(list, score));
  }

  static List<PlayingCard> _bestFive(List<PlayingCard> cards, int score) {
    final sorted = List.of(cards)..sort((a, b) => b.id.compareTo(a.id));
    final category = HandCategory.values[categoryOf(score)];
    final top = (score >> 16) & 0xF;
    final second = (score >> 12) & 0xF;

    List<PlayingCard> withLead(List<int> ranks, List<int> counts) {
      final out = <PlayingCard>[];
      for (var i = 0; i < ranks.length; i++) {
        out.addAll(sorted.where((c) => c.rank == ranks[i]).take(counts[i]));
      }
      out.addAll(sorted.where((c) => !out.contains(c)).take(5 - out.length));
      return out;
    }

    List<PlayingCard> run(Iterable<PlayingCard> from, int high) => [
      for (var i = 0; i < 5; i++)
        // The wheel (five high) uses the ace as a one.
        from.firstWhere((c) => c.rank == (high - i == 1 ? 14 : high - i)),
    ];

    Iterable<PlayingCard> flushCards() {
      final suit = Suit.values.firstWhere(
        (s) => sorted.where((c) => c.suit == s).length >= 5,
      );
      return sorted.where((c) => c.suit == suit);
    }

    return switch (category) {
      HandCategory.highCard => sorted.take(5).toList(),
      HandCategory.pair => withLead([top], [2]),
      HandCategory.twoPair => withLead([top, second], [2, 2]),
      HandCategory.threeOfAKind => withLead([top], [3]),
      HandCategory.straight => run(sorted, top),
      HandCategory.flush => flushCards().take(5).toList(),
      HandCategory.fullHouse => withLead([top, second], [3, 2]),
      HandCategory.fourOfAKind => withLead([top], [4]),
      HandCategory.straightFlush ||
      HandCategory.royalFlush => run(flushCards(), top),
    };
  }

  static int _bit(int rank) => 1 << (rank - 2);

  /// Highest rank present in a 13-bit [mask].
  static int _top(int mask) => mask.bitLength + 1;

  /// The [n] highest ranks of [mask] as nibbles, padded with zeros.
  static int _kickers(int mask, int n) {
    var out = 0;
    for (var i = 0; i < n; i++) {
      out <<= 4;
      if (mask != 0) {
        final r = _top(mask);
        out |= r;
        mask &= ~_bit(r);
      }
    }
    return out;
  }

  /// The top rank of the best straight in [mask], or 0.
  static int _straightHigh(int mask) {
    // Shift up by one so the ace can also sit below the two.
    final m = (mask << 1) | ((mask >> 12) & 1);
    final runs = m & (m >> 1) & (m >> 2) & (m >> 3) & (m >> 4);
    // Bit i of runs set means ranks (i+1)..(i+5).
    return runs == 0 ? 0 : runs.bitLength + 4;
  }
}
