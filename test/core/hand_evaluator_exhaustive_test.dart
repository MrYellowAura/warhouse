import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/cards.dart';
import 'package:velvet_river/core/hand_evaluator.dart';

import '../support/reference_evaluator.dart';

/// Every possible five-card hand, against the published frequencies and the
/// reference evaluator.
void main() {
  /// How often each score occurs, and the reference value of its first hand.
  final countByScore = <int, int>{};
  final referenceByScore = <int, int>{};
  final conflicts = <String>[];

  setUpAll(() {
    final ids = List.filled(5, 0);
    for (var a = 0; a < 52; a++) {
      for (var b = a + 1; b < 52; b++) {
        for (var c = b + 1; c < 52; c++) {
          for (var d = c + 1; d < 52; d++) {
            for (var e = d + 1; e < 52; e++) {
              ids[0] = a;
              ids[1] = b;
              ids[2] = c;
              ids[3] = d;
              ids[4] = e;
              final score = HandEvaluator.scoreIds(ids);
              countByScore[score] = (countByScore[score] ?? 0) + 1;
              final cards = [for (final id in ids) PlayingCard.fromId(id)];
              final reference = ReferenceEvaluator.pack(
                ReferenceEvaluator.classify(cards),
              );
              final known = referenceByScore.putIfAbsent(
                score,
                () => reference,
              );
              if (known != reference && conflicts.length < 10) {
                conflicts.add('$cards scored $score');
              }
            }
          }
        }
      }
    }
  });

  test('categories occur exactly as often as combinatorics says', () {
    final counts = <HandCategory, int>{};
    countByScore.forEach((score, count) {
      final category = HandCategory.values[HandEvaluator.categoryOf(score)];
      counts[category] = (counts[category] ?? 0) + count;
    });
    expect(counts, {
      HandCategory.royalFlush: 4,
      HandCategory.straightFlush: 36,
      HandCategory.fourOfAKind: 624,
      HandCategory.fullHouse: 3744,
      HandCategory.flush: 5108,
      HandCategory.straight: 10200,
      HandCategory.threeOfAKind: 54912,
      HandCategory.twoPair: 123552,
      HandCategory.pair: 1098240,
      HandCategory.highCard: 1302540,
    });
    expect(counts.values.reduce((a, b) => a + b), 2598960);
  });

  test('there are exactly 7462 different hand strengths', () {
    final distinct = <HandCategory, int>{};
    for (final score in countByScore.keys) {
      final category = HandCategory.values[HandEvaluator.categoryOf(score)];
      distinct[category] = (distinct[category] ?? 0) + 1;
    }
    expect(distinct, {
      HandCategory.royalFlush: 1,
      HandCategory.straightFlush: 9,
      HandCategory.fourOfAKind: 156,
      HandCategory.fullHouse: 156,
      HandCategory.flush: 1277,
      HandCategory.straight: 10,
      HandCategory.threeOfAKind: 858,
      HandCategory.twoPair: 858,
      HandCategory.pair: 2860,
      HandCategory.highCard: 1277,
    });
    expect(countByScore, hasLength(7462));
  });

  test('scores rank all hands in the same order as the reference', () {
    expect(conflicts, isEmpty, reason: 'one score for unequal hands');
    final scores = referenceByScore.keys.toList()..sort();
    for (var i = 1; i < scores.length; i++) {
      expect(
        referenceByScore[scores[i]]!,
        greaterThan(referenceByScore[scores[i - 1]]!),
        reason: 'score ${scores[i]} is ordered wrongly',
      );
    }
  });
}
