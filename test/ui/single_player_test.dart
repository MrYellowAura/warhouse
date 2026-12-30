import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/bots/bot_profile.dart';
import 'package:war_house/ui/screens/home_screen.dart';
import 'package:war_house/ui/screens/single_player_screen.dart';
import 'package:war_house/ui/table/table_screen.dart';

import '../support/app_harness.dart';
import '../support/table_harness.dart';

/// From the home screen to the table and back, played with taps alone.
void main() {
  Finder bot(String id) => control(RegExp('^${BotProfile.byId(id)!.name}'));

  Future<void> openSetup(WidgetTester tester) async {
    await pumpApp(tester);
    await tapOn(tester, control('Single player'));
    await tapOn(tester, control('Poker'));
    expect(find.byType(SinglePlayerScreen), findsOneWidget);
  }

  testWidgets('at least one opponent, and no more than eight', (tester) async {
    useShape(tester, const Size(390, 844));
    await openSetup(tester);
    await tapOn(tester, control(RegExp('^High stakes')));
    await tapOn(tester, bot('duchess'));
    expect(find.text('Pick at least one opponent.'), findsOneWidget);
    await tapOn(tester, control('Deal me in'));
    expect(find.byType(TableScreen), findsNothing);

    for (final bot in BotProfile.all) {
      await tapOn(tester, control(RegExp('^${bot.name}')));
    }
    expect(find.text('Opponents (8 of 8)'), findsOneWidget);
    // Somebody has to go before the ninth can come.
    await tapOn(tester, bot(BotProfile.all.first.id));
    expect(find.text('Opponents (7 of 8)'), findsOneWidget);
    await tapOn(tester, bot(BotProfile.all.last.id));
    expect(find.text('Opponents (8 of 8)'), findsOneWidget);
  });

  for (final preset in ['Casual', 'Sit & Go', 'High stakes', 'Full ring']) {
    testWidgets('$preset, three minutes of play', (tester) async {
      useShape(tester, const Size(390, 844));
      final services = await pumpApp(tester);
      await tapOn(tester, control('Single player'));
      await tapOn(tester, control('Poker'));
      await tapOn(tester, control(RegExp('^$preset')));
      await tapOn(tester, control('Deal me in'));
      expect(find.byType(TableScreen), findsOneWidget);

      var actions = 0;
      for (var second = 0; second < 180; second++) {
        for (final button in [
          find.byKey(const Key('rebuy')),
          TableHarness.call,
        ]) {
          if (button.evaluate().isNotEmpty) {
            await tester.tap(button);
            actions++;
          }
        }
        if (TableHarness.confirmAllIn.evaluate().isNotEmpty) {
          await tester.tap(TableHarness.confirmAllIn);
        }
        await tester.pump(const Duration(seconds: 1));
      }
      // Somebody who calls everything can be out of a tournament in one hand.
      expect(actions, isPositive);
      expect(services.stats.gamesPlayed, 1);
      expect(services.stats.handsPlayed, isPositive);
      await closeApp(tester);
    });
  }

  testWidgets('leaving asks first, and the back gesture asks too', (
    tester,
  ) async {
    useShape(tester, const Size(390, 844));
    await openSetup(tester);
    await tapOn(tester, control('Deal me in'));
    await tester.pump(const Duration(seconds: 3));

    await tester.binding.handlePopRoute();
    await settleFrames(tester);
    expect(find.text('Leave the table?'), findsOneWidget);
    await tapOn(tester, control('Stay'));
    expect(find.byType(TableScreen), findsOneWidget);

    await tapOn(tester, control('Menu'));
    await tapOn(tester, control('Leave the table'));
    await tapOn(tester, control('Leave'));
    expect(find.byType(TableScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('turning the phone in the middle of a hand', (tester) async {
    useShape(tester, const Size(390, 844));
    await openSetup(tester);
    await tapOn(tester, control(RegExp('^Full ring')));
    await tapOn(tester, control('Deal me in'));
    for (var i = 0; i < 12; i++) {
      tester.view.physicalSize = i.isEven
          ? const Size(844, 390)
          : const Size(390, 844);
      await tester.pump(const Duration(milliseconds: 700));
      if (TableHarness.call.evaluate().isNotEmpty) {
        await tester.tap(TableHarness.call);
      }
    }
    await closeApp(tester);
  });

  testWidgets('the app in the background and back', (tester) async {
    await openSetup(tester);
    await tapOn(tester, control('Deal me in'));
    await tester.pump(const Duration(seconds: 3));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(TableScreen), findsOneWidget);
    await closeApp(tester);
  });
}
