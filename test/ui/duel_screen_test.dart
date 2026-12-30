import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/blackjack/duel.dart';
import 'package:war_house/core/blackjack/duel_config.dart';
import 'package:war_house/core/cards.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/game/duel_host.dart';
import 'package:war_house/game/duel_session.dart';
import 'package:war_house/ui/blackjack/duel_screen.dart';
import 'package:war_house/ui/screens/home_screen.dart';

import '../support/app_harness.dart';

/// A duel with the second player moved by hand.
void main() {
  late DuelHost host;

  Future<void> open(
    WidgetTester tester, {
    DuelConfig config = const DuelConfig(rounds: 5, turnSeconds: 0),
  }) async {
    host = DuelHost(config)
      ..addPlayer(const PlayerInfo(id: 'me', name: 'Me', avatar: 'panda'))
      ..addPlayer(
        const PlayerInfo(id: 'you', name: 'WWWWWWWWWWWWWW', avatar: 'tiger'),
      )
      ..start();
    await pumpApp(
      tester,
      screen: DuelScreen.guest(
        LocalDuelSession(host, 'me', roomCode: 'ABCDEF'),
      ),
    );
  }

  Future<void> wait(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  int turn(String id) => host.viewFor(id).me!.turn;

  testEveryShape('duel', (tester) async {
    await open(tester);
    expect(control('Round 1 of 5'), findsOneWidget);
    // Everything on the first bet, and pairs to be split as often as possible.
    host.duel.stackShoe(
      PlayingCard.parseAll('8d 8c Th 8h 8s 7h 8d 8c 8h 8s 8d 8c 8h 8s'),
    );
    host.bet('you', 100, turn: turn('you'));
    await settleFrames(tester);
    expect(control(RegExp('^WWW.*ready')), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('duel-bet')));
    await wait(tester, 1800);
    for (var i = 0; i < 3; i++) {
      await tapOn(tester, find.byKey(const Key('duel-split')));
      host.act('you', DuelMove.split, turn: turn('you'));
      await wait(tester, 300);
    }
    expect(host.duel.boxes[0].hands, hasLength(4));
    expect(host.duel.boxes[1].hands, hasLength(4));
    for (var i = 0; i < 4; i++) {
      host.act('you', DuelMove.stand, turn: turn('you'));
      await tapOn(tester, find.byKey(const Key('duel-stand')));
    }
    await wait(tester, 5000);
    expect(host.duel.phase, anyOf(DuelPhase.settled, DuelPhase.betting));
    host.removePlayer('you');
    await settleFrames(tester);
    expect(find.text('You win'), findsOneWidget);
    await tapOn(tester, control('Back to menu'));
    expect(find.byType(HomeScreen), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('keyboard, and waiting for the other', (tester) async {
    useShape(tester, const Size(1440, 900));
    await open(tester);
    host.duel.stackShoe(PlayingCard.parseAll('5d Tc Th 4h 9s 7h 2c 3c'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.textContaining('Waiting for WWW'), findsOneWidget);
    host.bet('you', 25, turn: turn('you'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    expect(
      host.duel.boxes[0].hands.single.cards,
      hasLength(2),
      reason: 'nobody plays cards that are still being dealt',
    );
    await wait(tester, 1800);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.pump();
    expect(host.duel.boxes[0].hands.single.cards, hasLength(3));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(find.textContaining('Waiting for WWW'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('leaving a running duel is asked about', (tester) async {
    useShape(tester, const Size(390, 844));
    await open(tester);
    await tapOn(tester, control('Menu'));
    await tapOn(tester, control('Leave the table'));
    expect(find.text('Give up?'), findsOneWidget);
    await tapOn(tester, control('Stay'));
    expect(find.byType(DuelScreen), findsOneWidget);
    await closeApp(tester);
  });
}
