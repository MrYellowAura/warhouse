import '../cards.dart';

/// Ranks starting hands by how well they play before the flop.
abstract final class PreflopStrength {
  static final List<double> _percentiles = _build();

  /// Share of all starting hands that are weaker than this one, from 0 to 1.
  /// Aces score close to 1, seven-deuce offsuit close to 0.
  static double percentile(PlayingCard a, PlayingCard b) =>
      _percentiles[_key(a, b)];

  static int _key(PlayingCard a, PlayingCard b) {
    final high = a.rank >= b.rank ? a.rank : b.rank;
    final low = a.rank >= b.rank ? b.rank : a.rank;
    return ((high - 2) * 13 + (low - 2)) * 2 + (a.suit == b.suit ? 1 : 0);
  }

  static List<double> _build() {
    // Points for each kind of hand, and how many card combinations it has.
    final kinds = <(int key, double points, int combos)>[];
    for (var high = 2; high <= 14; high++) {
      for (var low = 2; low <= high; low++) {
        for (final suited in [false, true]) {
          if (high == low && suited) continue;
          final key = ((high - 2) * 13 + (low - 2)) * 2 + (suited ? 1 : 0);
          final combos = high == low ? 6 : (suited ? 4 : 12);
          kinds.add((key, _points(high, low, suited), combos));
        }
      }
    }
    kinds.sort((a, b) => a.$2.compareTo(b.$2));
    final out = List<double>.filled(13 * 13 * 2, 0);
    var weaker = 0;
    for (final (key, _, combos) in kinds) {
      out[key] = (weaker + combos / 2) / 1326;
      weaker += combos;
    }
    return out;
  }

  /// A smoothed variant of the Chen formula: high card value, plus bonuses for
  /// pairs, suitedness and connectedness.
  static double _points(int high, int low, bool suited) {
    double value(int rank) => switch (rank) {
      14 => 10,
      13 => 8,
      12 => 7,
      11 => 6,
      _ => rank / 2,
    };
    if (high == low) {
      final points = value(high) * 2;
      return points < 5 ? 5 + high * 0.1 : points;
    }
    var points = value(high) + low * 0.14;
    if (suited) points += 2;
    final gap = high - low - 1;
    points -= switch (gap) {
      0 => 0,
      1 => 1,
      2 => 2,
      3 => 4,
      _ => 5,
    };
    if (gap <= 1 && high < 12) points += 1;
    return points;
  }
}
