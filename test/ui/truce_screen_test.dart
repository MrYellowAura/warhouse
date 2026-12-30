import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/core/truce/enemies.dart';
import 'package:war_house/core/truce/truce.dart';
import 'package:war_house/core/truce/truce_config.dart';
import 'package:war_house/game/truce_host.dart';
import 'package:war_house/game/truce_session.dart';
import 'package:war_house/ui/screens/home_screen.dart';
import 'package:war_house/ui/screens/truce_setup_screen.dart';
import 'package:war_house/ui/truce/truce_screen.dart';

import '../support/app_harness.dart';

void main() {
  final share = find.byKey(const Key('truce-share'));
  final betray = find.byKey(const Key('truce-betray'));

  Future<void> wait(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testEveryShape('setting up', (tester) async {
    await pumpApp(tester, screen: const TruceSetupScreen());
    await tapOn(tester, control('Random'));
    await scrollThrough(tester);
    await tapOn(tester, find.byKey(const Key('truce-start')));
    expect(control('Round 1'), findsOneWidget);
    await closeApp(tester);
  });

  testEveryShape('alone against the Widow', (tester) async {
    final services = await pumpApp(
      tester,
      screen: const TruceScreen.alone(
        TruceConfig(rounds: 5, turnSeconds: 0),
        enemy: Enemy.widow,
      ),
    );
    for (var round = 1; round <= 5; round++) {
      expect(control('Round $round of 5'), findsOneWidget);
      expect(find.textContaining('Widow'), findsNothing);
      if (round == 2) {
        await tester.enterText(
          find.byType(TextField),
          'I will share ${'W' * 90}',
        );
        await tester.pump();
        await tapOn(tester, control('Send'));
        expect(find.byType(TextField), findsNothing);
      }
      await tapOn(tester, round == 2 ? betray : share);
      expect(control('Their card is locked, face down'), findsOneWidget);
      await wait(tester, 4200);
      expect(
        control(
          round == 1
              ? 'The truce holds. +3 each'
              : round == 2
              ? RegExp('You betrayed The stranger')
              : RegExp('The stranger betrayed you'),
        ),
        findsOneWidget,
      );
      await tapOn(tester, find.byKey(const Key('truce-go-on')));
    }
    expect(find.text('You faced The Widow'), findsOneWidget);
    expect(find.textContaining('before betraying'), findsOneWidget);
    expect(find.textContaining('Match code'), findsOneWidget);
    expect(services.stats.trucesPlayed, 1);
    expect(services.stats.cardsShared, 4);
    expect(services.truceMemory.reads.toJson(), isNotEmpty);
    await scrollThrough(tester);
    await tapOn(tester, control('Play again'));
    expect(control('Round 1 of 5'), findsOneWidget);
    await closeApp(tester);
  });

  testEveryShape('a War Council', (tester) async {
    final host = TruceHost(const TruceConfig(council: true, rounds: 5));
    for (var i = 0; i < 7; i++) {
      host.addPlayer(
        PlayerInfo(id: 'p$i', name: 'WWWWWWWWWWWW$i', avatar: 'tiger'),
      );
    }
    final others = [for (var i = 1; i < 7; i++) LocalTruceSession(host, 'p$i')];
    final me = LocalTruceSession(host, 'p0');
    host.start();
    await pumpApp(tester, screen: TruceScreen.guest(me));
    for (var round = 0; round < 5; round++) {
      for (final (i, o) in others.indexed) {
        o
          ..say('W' * 80)
          ..choose(TruceChoice.values[i % 2]);
      }
      await tester.pump(const Duration(milliseconds: 100));
      if (me.view.isResting) {
        await settleFrames(tester);
      } else {
        await tapOn(tester, betray);
      }
      if (round == 1 && control('War Council').evaluate().isNotEmpty) {
        await tapOn(tester, control('War Council'));
        await scrollThrough(tester);
        await tapOn(tester, control('Close').last);
      }
      await wait(tester, 8000);
    }
    expect(find.text('Every choice'), findsOneWidget);
    await scrollThrough(tester);
    await tapOn(tester, control('Back to menu'));
    expect(find.byType(HomeScreen), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('clock, pause and leaving', (tester) async {
    useShape(tester, const Size(390, 844));
    var now = 0;
    final host =
        TruceHost(
            const TruceConfig(random: true, turnSeconds: 30),
            clock: () => now,
          )
          ..addPlayer(const PlayerInfo(id: 'a', name: 'Ann', avatar: 'frog'))
          ..addPlayer(const PlayerInfo(id: 'b', name: 'Bob', avatar: 'lion'));
    final bob = LocalTruceSession(host, 'b');
    host.start();
    await pumpApp(
      tester,
      screen: TruceScreen.guest(LocalTruceSession(host, 'a')),
    );
    host.setConnected('b', false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Waiting for Bob'), findsOneWidget);
    expect(find.textContaining('60 seconds'), findsOneWidget);
    host.setConnected('b', true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Waiting for Bob'), findsNothing);
    // Nobody touches the phone: that is a Share.
    await wait(tester, 31000);
    expect(host.viewFor('a').me!.isLocked, isTrue);
    now += 31000;
    bob.choose(TruceChoice.betray);
    await wait(tester, 4200);
    expect(control(RegExp('Bob betrayed you')), findsOneWidget);
    expect(host.viewFor('a').history.single.choices[0], TruceChoice.share);
    await tapOn(tester, control('Menu'));
    await tapOn(tester, control('Leave the table'));
    expect(find.text('Leave the table?'), findsOneWidget);
    await tapOn(tester, control('Stay'));
    await closeApp(tester);
  });

  testWidgets('the end of a random match is never announced', (tester) async {
    useShape(tester, const Size(1440, 900));
    await pumpApp(
      tester,
      screen: const TruceScreen.alone(
        TruceConfig(random: true, turnSeconds: 0),
        enemy: Enemy.gambler,
      ),
    );
    const rule = 'After round 3, each round has a 20% chance to be the last';
    var rounds = 0;
    while (find.text('Every choice').evaluate().isEmpty) {
      rounds++;
      expect(find.text(rule), findsOneWidget);
      expect(find.text('Round $rounds'), findsOneWidget);
      await tapOn(tester, share);
      await wait(tester, 4200);
      // Also with the last cards open.
      expect(find.text(rule), findsOneWidget);
      expect(find.byKey(const Key('truce-go-on')), findsOneWidget);
      await tapOn(tester, find.byKey(const Key('truce-go-on')));
    }
    expect(rounds, greaterThanOrEqualTo(3));
    await closeApp(tester);
  });
}
