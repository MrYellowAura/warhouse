import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:war_house/app/services.dart';
import 'package:war_house/services/store.dart';
import 'package:war_house/ui/screens/home_screen.dart';
import 'package:war_house/ui/table/finale.dart';
import 'package:war_house/ui/table/table_screen.dart';

import '../support/app_harness.dart';
import '../support/table_harness.dart';

/// Leaving a single player game, or losing it to the system, and going on.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Finder continueGame() => control(RegExp('^Continue '));

  /// The app as it starts on a device that has been used before.
  Future<AppServices> start(WidgetTester tester) async {
    useShape(tester, const Size(390, 844));
    SharedPreferences.resetStatic();
    return pumpApp(tester, store: await Store.open());
  }

  Future<void> newGame(WidgetTester tester, String preset) async {
    await tapOn(tester, control('Single player'));
    await tapOn(tester, control('Poker'));
    await tapOn(tester, control(RegExp('^$preset')));
    await tapOn(tester, control('Deal me in'));
  }

  /// Checks and calls until [done]. Stops at a decision of the player's.
  Future<void> playUntil(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 3000; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      final turn = TableHarness.call.evaluate().isNotEmpty;
      if (done() && turn) return settleFrames(tester);
      for (final button in [
        TableHarness.confirmAllIn,
        find.byKey(const Key('rebuy')),
        TableHarness.call,
      ]) {
        if (button.evaluate().isEmpty) continue;
        await tester.tap(button);
        break;
      }
    }
    fail('it never came to that');
  }

  /// The player's seat as a screen reader hears it: chips, cards and state.
  String seat(WidgetTester tester) =>
      tester.getSemantics(control(RegExp('^You, '))).label;

  Future<void> leave(WidgetTester tester) async {
    await tapOn(tester, control('Menu'));
    await tapOn(tester, control('Leave the table'));
    expect(find.textContaining('Your game is saved.'), findsOneWidget);
    await tapOn(tester, control('Leave'));
    expect(find.byType(HomeScreen), findsOneWidget);
  }

  testWidgets('leaving in the middle of a hand and going on', (tester) async {
    final services = await start(tester);
    expect(continueGame(), findsNothing);
    await newGame(tester, 'Casual');
    await playUntil(tester, () => services.savedGame.view!.handNumber >= 2);
    final before = seat(tester);
    final hand = services.savedGame.view!.handNumber;
    await leave(tester);

    expect(control('Continue cash game, hand $hand'), findsOneWidget);
    await tapOn(tester, continueGame());
    expect(find.byType(TableScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    expect(seat(tester), before, reason: 'it is still their turn');
    await playUntil(
      tester,
      () => services.savedGame.view!.handNumber >= hand + 2,
    );
    await closeApp(tester);
  });

  testWidgets('the system closes the app without a word', (tester) async {
    var services = await start(tester);
    await newGame(tester, 'Casual');
    await playUntil(tester, () => services.savedGame.view!.handNumber >= 3);
    final before = seat(tester);
    final hands = services.stats.handsPlayed;
    await closeApp(tester);

    services = await start(tester);
    await tapOn(tester, continueGame());
    expect(seat(tester), before);
    await playUntil(tester, () => services.stats.handsPlayed > hands);
    expect(services.stats.gamesPlayed, 1, reason: 'still the same game');
    await closeApp(tester);
  });

  testWidgets('a game left in its first hand counts once', (tester) async {
    var services = await start(tester);
    await newGame(tester, 'Casual');
    // Not until the player's turn: everybody could fold before that.
    while (services.savedGame.view == null) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(services.stats.gamesPlayed, 0);
    await closeApp(tester);

    services = await start(tester);
    await tapOn(tester, continueGame());
    await playUntil(tester, () => services.stats.handsPlayed >= 2);
    expect(services.stats.gamesPlayed, 1);
    await closeApp(tester);
  });

  testWidgets('a new game asks before it replaces the old one', (tester) async {
    final services = await start(tester);
    await newGame(tester, 'Casual');
    await playUntil(tester, () => true);
    await leave(tester);
    final left = services.savedGame.view;

    await newGame(tester, 'High stakes');
    expect(find.text('Start a new game?'), findsOneWidget);
    await tapOn(tester, control('Cancel'));
    expect(find.byType(TableScreen), findsNothing);
    expect(services.savedGame.view, left);

    await tapOn(tester, control('Deal me in'));
    await tapOn(tester, control('New game'));
    expect(find.byType(TableScreen), findsOneWidget);
    await playUntil(tester, () => true);
    expect(services.savedGame.view!.config.startingStack, 100000);
    await closeApp(tester);
  });

  testWidgets('a finished game is not offered again', (tester) async {
    final services = await start(tester);
    await newGame(tester, 'High stakes');
    // Everything on every hand ends a duel soon.
    for (var i = 0; i < 4000 && find.byType(Finale).evaluate().isEmpty; i++) {
      for (final button in [
        TableHarness.confirmAllIn,
        control(RegExp('^All-in')),
        TableHarness.confirmRaise,
        TableHarness.raise,
        TableHarness.call,
      ]) {
        if (button.evaluate().isEmpty) continue;
        await tester.tap(button.last, warnIfMissed: false);
        break;
      }
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(Finale), findsOneWidget);
    expect(services.savedGame.view, isNull);
    await closeApp(tester);

    await start(tester);
    expect(continueGame(), findsNothing);
  });

  testWidgets('the app in the background pauses the game', (tester) async {
    final services = await start(tester);
    // Thirty seconds to act, and a tournament does not wait.
    await newGame(tester, 'Sit & Go');
    await playUntil(tester, () => true);
    final before = seat(tester);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(minutes: 5));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settleFrames(tester);
    expect(find.text('Paused'), findsOneWidget);
    await tapOn(tester, control('Resume'));
    expect(seat(tester), before);
    expect(TableHarness.call, findsOneWidget);
    expect(services.savedGame.view!.hero!.sittingOut, isFalse);
    await closeApp(tester);
  });

  testWidgets('with friends at the table the game goes on', (tester) async {
    final table = await TableHarness.open(tester, isMultiplayer: true);
    await table.game.deal();
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(table.game.view.paused, isFalse);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(table.services.savedGame.view, isNull);
    await table.close();
  });

  testWidgets('a damaged game is dropped, whatever is missing', (tester) async {
    await start(tester);
    await newGame(tester, 'Casual');
    await playUntil(tester, () => true);
    await closeApp(tester);
    final prefs = await SharedPreferences.getInstance();
    final whole = jsonDecode(prefs.getString('game')!) as Map<String, Object?>;

    // Without the profile that played it, the game belongs to somebody else.
    final strangers = Store.memory()..write('game', whole).ignore();
    expect(AppServices(strangers).savedGame.view, isNull);

    final profile =
        jsonDecode(prefs.getString('profile')!) as Map<String, Object?>;
    AppServices mine(Map<String, Object?> json) {
      final store = Store.memory();
      store.write('profile', profile).ignore();
      store.write('game', json).ignore();
      return AppServices(store);
    }

    Map<String, Object?> copy() =>
        jsonDecode(jsonEncode(whole)) as Map<String, Object?>;
    expect(mine(copy()).savedGame.view, isNotNull);
    expect(mine(copy()..['version'] = 0).savedGame.view, isNull);
    final game = whole['game']! as Map<String, Object?>;
    final table = game['table']! as Map<String, Object?>;
    for (final key in game.keys) {
      final broken = copy();
      (broken['game']! as Map).remove(key);
      expect(mine(broken).savedGame.view, isNull, reason: 'without $key');
    }
    for (final key in table.keys) {
      final broken = copy();
      ((broken['game']! as Map)['table'] as Map).remove(key);
      expect(mine(broken).savedGame.view, isNull, reason: 'without $key');
    }
  });
}
