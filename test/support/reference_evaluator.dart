import 'package:velvet_river/core/cards.dart';

/// A deliberately slow and simple hand evaluator, written from the rules of
/// poker without looking at the engine, to check the engine against.
///
/// A hand's value is `[category, tie-breakers...]`. Categories run from 0
/// (high card) to 9 (royal flush), in the usual order.
abstract final class ReferenceEvaluator {
  /// The best five-card value in [cards], trying every combination of five.
  static List<int> best(List<PlayingCard> cards) {
    List<int>? best;
    for (final five in combinationsOfFive(cards)) {
      final value = classify(five);
      if (best == null || compare(value, best) > 0) best = value;
    }
    return best!;
  }

  static Iterable<List<PlayingCard>> combinationsOfFive(
    List<PlayingCard> cards,
  ) sync* {
    final n = cards.length;
    for (var a = 0; a < n; a++) {
      for (var b = a + 1; b < n; b++) {
        for (var c = b + 1; c < n; c++) {
          for (var d = c + 1; d < n; d++) {
            for (var e = d + 1; e < n; e++) {
              yield [cards[a], cards[b], cards[c], cards[d], cards[e]];
            }
          }
        }
      }
    }
  }

  /// The value of exactly five cards.
  static List<int> classify(List<PlayingCard> five) {
    assert(five.length == 5);
    final copies = <int, int>{};
    for (final card in five) {
      copies[card.rank] = (copies[card.rank] ?? 0) + 1;
    }
    // Ranks held most often first, then by height: also the tie-break order.
    final ranks = copies.keys.toList()
      ..sort(
        (a, b) => copies[a] != copies[b] ? copies[b]! - copies[a]! : b - a,
      );
    final shape = [for (final rank in ranks) copies[rank]!].join();
    final flush = five.every((card) => card.suit == five.first.suit);

    switch (shape) {
      case '41':
        return [7, ...ranks];
      case '32':
        return [6, ...ranks];
      case '311':
        return [3, ...ranks];
      case '221':
        return [2, ...ranks];
      case '2111':
        return [1, ...ranks];
    }

    var straightHigh = 0;
    if (ranks.first - ranks.last == 4) straightHigh = ranks.first;
    if (ranks.join(',') == '14,5,4,3,2') straightHigh = 5;

    if (flush && straightHigh == 14) return [9];
    if (flush && straightHigh > 0) return [8, straightHigh];
    if (flush) return [5, ...ranks];
    if (straightHigh > 0) return [4, straightHigh];
    return [0, ...ranks];
  }

  static int compare(List<int> a, List<int> b) {
    for (var i = 0; i < a.length && i < b.length; i++) {
      if (a[i] != b[i]) return a[i] - b[i];
    }
    return a.length - b.length;
  }

  /// [value] as one integer with the same ordering, for use as a map key.
  static int pack(List<int> value) {
    var packed = value.first;
    for (var i = 1; i <= 5; i++) {
      packed = packed * 16 + (i < value.length ? value[i] : 0);
    }
    return packed;
  }
}
