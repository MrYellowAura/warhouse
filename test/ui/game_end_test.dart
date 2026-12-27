import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/services/game_setup.dart';
import 'package:velvet_river/ui/table/finale.dart';
import 'package:velvet_river/ui/table/table_screen.dart';

import '../support/app_harness.dart';
import '../support/host_game.dart';
import '../support/table_harness.dart';

/// Going broke, winning, and what comes after.
void main() {
  /// The hero loses everything to `b`: all-in every hand until it happens.
  Future<void> goBroke(TableHarness table) async {
    final game = table.game;
    while (!game.seat('a')!.busted && !game.view.gameOver) {
      while (game.betting) {
        game.turn == 'c' ? game.act(PlayerAction.fold) : game.allIn();
      }
      await game.seconds(1);
      if (game.seat('b')!.busted && game.view.config.rebuysEnabled) {
        game.host.rebuy('b');
      }
    }
  }

  testWidgets('buying in again', (tester) async {
    final table = await TableHarness.open(tester);
    await table.game.deal();
    await goBroke(table);
    await table.game.seconds(6);
    await settleFrames(tester);
    expect(find.text('You are out of chips.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rebuy')));
    await settleFrames(tester);
    expect(find.text('You are out of chips.'), findsNothing);
    expect(table.game.seat('a')!.busted, isFalse);
    await table.close();
  });

  for (final seed in [1, 2, 3, 4]) {
    testWidgets('out of a tournament or the winner of it, seed $seed', (
      tester,
    ) async {
      final table = await TableHarness.open(
        tester,
        seed: seed,
        config: const GameConfig(
          format: GameFormat.tournament,
          turnSeconds: 0,
          handsPerLevel: 8,
        ),
      );
      final game = table.game;
      await game.deal();
      await goBroke(table);
      await game.seconds(5);
      await settleFrames(tester);
      expect(find.byType(Finale), findsOneWidget);

      if (game.view.gameOver) {
        expect(find.text('You won the tournament'), findsOneWidget);
        expect(table.services.stats.tournamentsWon, 1);
      } else {
        expect(find.text('You finished 3rd'), findsOneWidget);
        expect(table.services.stats.tournamentsWon, 0);
        await tapOn(tester, control('Keep watching'));
        expect(find.byType(Finale), findsNothing);
        final hand = game.view.handNumber;
        await game.seconds(5);
        expect(game.view.handNumber, greaterThanOrEqualTo(hand));
        await tapOn(tester, control('Standings'));
        expect(find.byType(Finale), findsOneWidget);
      }
      expect(table.services.stats.tournamentsPlayed, 1);
      await table.close();
    });
  }

  testWidgets('play again starts a new game', (tester) async {
    await pumpApp(
      tester,
      screen: TableScreen.singlePlayer(
        setup: const GameSetup(
          config: GameConfig(
            format: GameFormat.tournament,
            startingStack: 200,
            bigBlind: 100,
            smallBlind: 50,
            turnSeconds: 0,
            handsPerLevel: 4,
          ),
          bots: ['finn'],
        ),
        me: person('a'),
      ),
    );
    final again = find.byKey(const Key('play-again'));
    for (var game = 0; game < 3; game++) {
      for (var i = 0; i < 600 && again.evaluate().isEmpty; i++) {
        for (final button in [TableHarness.confirmAllIn, TableHarness.call]) {
          if (button.evaluate().isNotEmpty) {
            await tester.tap(button);
            break;
          }
        }
        await tester.pump(const Duration(milliseconds: 500));
      }
      await tapOn(tester, again);
      expect(find.byType(Finale), findsNothing);
      expect(find.byType(TableScreen), findsOneWidget);
    }
    await closeApp(tester);
  });
}
