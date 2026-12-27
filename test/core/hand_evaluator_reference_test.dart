import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/cards.dart';
import 'package:velvet_river/core/hand_evaluator.dart';

import '../support/reference_evaluator.dart';

void main() {
  test(
    '120,000 random pairs of seven-card hands compare like the reference',
    () {
      final random = Random(20260101);
      final deck = List.of(PlayingCard.all);
      for (var i = 0; i < 120000; i++) {
        // Shuffle only the nine cards needed: a board and two pocket hands.
        for (var j = 0; j < 9; j++) {
          final k = j + random.nextInt(52 - j);
          final swap = deck[j];
          deck[j] = deck[k];
          deck[k] = swap;
        }
        final board = deck.sublist(0, 5);
        final first = [deck[5], deck[6], ...board]..shuffle(random);
        final second = [...board, deck[7], deck[8]]..shuffle(random);

        final a = HandEvaluator.evaluate(first);
        final b = HandEvaluator.evaluate(second);
        final referenceA = ReferenceEvaluator.best(first);
        final referenceB = ReferenceEvaluator.best(second);

        expect(
          a.compareTo(b).sign,
          ReferenceEvaluator.compare(referenceA, referenceB).sign,
          reason: '$first against $second',
        );
        expect(a.category.index, referenceA.first, reason: '$first');
        _expectBestFive(a, first, referenceA);
        _expectBestFive(b, second, referenceB);
      }
    },
  );

  test('five- and six-card hands agree with the reference', () {
    final random = Random(77);
    for (var i = 0; i < 40000; i++) {
      final cards = (List.of(
        PlayingCard.all,
      )..shuffle(random)).sublist(0, 5 + i % 2);
      final rank = HandEvaluator.evaluate(cards);
      _expectBestFive(rank, cards, ReferenceEvaluator.best(cards));
    }
  });
}

/// The cards shown as the winning hand have to be five different cards out of
/// [cards] that are worth exactly the reference value.
void _expectBestFive(
  HandRank rank,
  List<PlayingCard> cards,
  List<int> reference,
) {
  final best = rank.best;
  if (best.length != 5 ||
      best.toSet().length != 5 ||
      !cards.toSet().containsAll(best) ||
      ReferenceEvaluator.compare(
            ReferenceEvaluator.classify(best),
            reference,
          ) !=
          0) {
    fail('Best five of $cards given as $best, expected value $reference');
  }
}
