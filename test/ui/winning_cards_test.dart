import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/hand_evaluator.dart';
import 'package:war_house/core/poker_table.dart';
import 'package:war_house/ui/table/hole_cards.dart';
import 'package:war_house/ui/widgets/playing_card.dart';

import '../support/table_harness.dart';

/// Only the cards that give the winning hand its name may light up.
void main() {
  testWidgets('kickers are not highlighted at a showdown', (tester) async {
    final table = await TableHarness.open(tester, people: 2, seed: 5);
    final game = table.game;
    final seen = <HandCategory>{};
    game.host.start();
    for (var hand = 1; hand <= 25; hand++) {
      while (game.view.handNumber < hand) {
        await game.seconds(0.2);
      }
      while (game.view.phase != HandPhase.complete) {
        game.betting ? game.checkOrCall() : await game.seconds(0.2);
      }
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(milliseconds: 100));
      final result = table.session.view.results.first;
      if (result.winners.length > 1) continue;

      final lit = {
        for (final card in tester.widgetList<WinningCard>(
          find.byWidgetPredicate((w) => w is WinningCard && w.state == true),
        ))
          tester
              .widget<CardFace>(
                find.descendant(
                  of: find.byWidget(card),
                  matching: find.byType(CardFace),
                ),
              )
              .card,
      };
      final rank = HandEvaluator.evaluate(result.best);
      seen.add(rank.category);
      expect(lit, rank.made.toSet(), reason: rank.description);
      expect(lit, hasLength(rank.category.cards), reason: rank.description);
    }
    expect(seen, contains(HandCategory.pair));
    expect(seen, contains(HandCategory.twoPair));
    await table.close();
  });
}
