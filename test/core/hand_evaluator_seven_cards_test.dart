import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/hand_evaluator.dart';

/// All 133,784,560 seven-card hands against the published frequencies.
void main() {
  test('seven-card categories occur exactly as often as published', () {
    final counts = List.filled(HandCategory.values.length, 0);
    final ids = List.filled(7, 0);

    void choose(int position, int from) {
      if (position == 7) {
        counts[HandEvaluator.categoryOf(HandEvaluator.scoreIds(ids))]++;
        return;
      }
      for (var id = from; id <= 45 + position; id++) {
        ids[position] = id;
        choose(position + 1, id + 1);
      }
    }

    choose(0, 0);

    expect(
      {for (final c in HandCategory.values) c: counts[c.index]},
      {
        HandCategory.royalFlush: 4324,
        HandCategory.straightFlush: 37260,
        HandCategory.fourOfAKind: 224848,
        HandCategory.fullHouse: 3473184,
        HandCategory.flush: 4047644,
        HandCategory.straight: 6180020,
        HandCategory.threeOfAKind: 6461620,
        HandCategory.twoPair: 31433400,
        HandCategory.pair: 58627800,
        HandCategory.highCard: 23294460,
      },
    );
  });
}
