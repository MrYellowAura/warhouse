import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/table_view.dart';
import 'package:velvet_river/ui/table/emotes.dart';
import 'package:velvet_river/ui/table/finale.dart';

import '../support/app_harness.dart';
import '../support/table_harness.dart';

/// The table in every shape, with 2, 6 and 9 players, through every phase of a
/// game. An overflow or any other exception fails the test by itself.
void main() {
  /// The widest names and the longest numbers the app allows.
  PlayerInfo wide(String id) =>
      PlayerInfo(id: id, name: 'WWWWWWWWWWWWWW', avatar: 'unknown');

  const expensive = GameConfig(
    startingStack: 987654,
    smallBlind: 12500,
    bigBlind: 25000,
    ante: 2500,
    maxSeats: 9,
  );

  for (final people in [2, 6, 9]) {
    testEveryShape('$people players, a whole game', (tester) async {
      final table = await TableHarness.open(
        tester,
        people: people,
        config: expensive,
        describe: wide,
      );
      final game = table.game;
      expect(find.text('Shuffling up'), findsOneWidget);

      await game.deal();
      // The cards are still flying, and somebody else may be thinking.
      await settleFrames(tester);
      await table.toHero();

      // The size controls, up to the question about going all-in, and back.
      if (TableHarness.confirmRaise.evaluate().isEmpty &&
          find.bySemanticsLabel('Bigger bet').evaluate().isEmpty) {
        await tester.tap(TableHarness.raise);
        await settleFrames(tester);
      }
      await tester.tap(find.bySemanticsLabel('Bigger bet'));
      await settleFrames(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^All-in, ')));
      await settleFrames(tester);
      final sized = TableHarness.confirmRaise.evaluate().isNotEmpty;
      await tester.tap(sized ? TableHarness.confirmRaise : TableHarness.raise);
      await settleFrames(tester);
      expect(find.textContaining('chips in?'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back').last);
      await settleFrames(tester);
      expect(table.heroTurn, isTrue, reason: 'nothing was sent');

      // Every street to the showdown, and the pot going to the winner.
      await game.checkDown();
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      // A hand that ends with a fold.
      await game.seconds(3);
      expect(game.view.handNumber, 2);
      await settleFrames(tester);
      game.foldOut();
      await settleFrames(tester);
      expect(find.textContaining('win'), findsWidgets);
      await game.seconds(3);

      // Everybody all-in, with side pots, and then broke.
      await game.shoveDown();
      await settleFrames(tester);
      await game.seconds(4);

      game.host.setPaused(true);
      await settleFrames(tester);
      expect(find.text('Paused'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Resume'));
      await settleFrames(tester);
      expect(find.text('Paused'), findsNothing);

      await table.close();
    });

    testEveryShape('$people players, panels and the final standings', (
      tester,
    ) async {
      final table = await TableHarness.open(
        tester,
        people: people,
        config: expensive.copyWith(
          format: GameFormat.tournament,
          handsPerLevel: 4,
        ),
        describe: wide,
        isMultiplayer: true,
      );
      final game = table.game;
      await game.deal();
      for (final id in 'abcdefghi'.split('').take(people)) {
        game.host.emote(id, Emote.values.last.name);
      }
      await settleFrames(tester);

      for (final panel in ['Menu', 'Hand history', 'Reactions']) {
        await tester.tap(find.bySemanticsLabel(panel));
        await settleFrames(tester);
        expect(find.bySemanticsLabel('Close'), findsWidgets, reason: panel);
        await tester.tap(find.bySemanticsLabel('Close').last);
        await settleFrames(tester);
      }
      await tester.tap(find.bySemanticsLabel('Menu'));
      await settleFrames(tester);
      await tapOn(tester, find.bySemanticsLabel(RegExp('^Players')));
      expect(find.textContaining('(you)'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close').last);
      await settleFrames(tester);

      while (!game.view.gameOver) {
        game.betting ? game.allIn() : await game.seconds(1);
      }
      await game.seconds(4);
      await settleFrames(tester);
      expect(find.byType(Finale), findsOneWidget);
      expect(game.view.standings, hasLength(people));
      await scrollThrough(tester);

      await table.close();
    });
  }

  testEveryShape('sitting out and being broke', (tester) async {
    final table = await TableHarness.open(
      tester,
      people: 2,
      config: expensive,
      describe: wide,
    );
    final game = table.game;
    await game.deal();
    game.act(PlayerAction.fold);
    table.session.setSittingOut(true);
    await settleFrames(tester);
    expect(find.text("I'm back"), findsOneWidget);
    await table.close();
  });

  testWidgets('the hand is named once the cards are face up', (tester) async {
    final table = await TableHarness.open(tester, people: 6);
    final hand = find.byKey(const Key('hero-hand'));
    await table.game.deal();
    // Long enough for the first card, too short for the second.
    await tester.pump(const Duration(milliseconds: 600));
    expect(table.session.view.heroHand, isNotEmpty);
    expect(hand, findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await settleFrames(tester);
    expect(hand, findsOneWidget);
    await table.close();
  });
}
