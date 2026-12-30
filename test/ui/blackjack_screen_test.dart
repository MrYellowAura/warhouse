import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/app/services.dart';
import 'package:war_house/core/blackjack/blackjack.dart';
import 'package:war_house/core/cards.dart';
import 'package:war_house/services/store.dart';
import 'package:war_house/ui/blackjack/blackjack_screen.dart';
import 'package:war_house/ui/screens/home_screen.dart';

import '../support/app_harness.dart';

/// Opens a table whose next cards are [shoe]: player, dealer, player, dealer
/// (face down), and then as they are drawn.
Future<AppServices> open(
  WidgetTester tester,
  String shoe, {
  Store? store,
  int chips = Blackjack.buyIn,
}) => pumpApp(
  tester,
  store: store,
  screen: const BlackjackScreen(),
  prepare: (services) {
    final table = Blackjack(chips: chips)
      ..stackShoe(PlayingCard.parseAll(shoe));
    services.blackjack.save(table);
  },
);

Future<void> wait(WidgetTester tester, [int tenths = 30]) async {
  for (var i = 0; i < tenths; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> press(WidgetTester tester, String button) async {
  await tapOn(tester, control(RegExp('^$button')));
  await wait(tester);
}

void main() {
  testEveryShape('blackjack, a round with four hands', (tester) async {
    await open(
      tester,
      // Three splits, and long hands to fill the table.
      '8s 6d 8h Th 8d 8c 2c 3c 2d 3d 4c 4d 5c 5d 2h 3h 2s 3s 4h 4s 5h 5s Tc Td',
    );
    expect(control(RegExp('^Deal for 25')), findsOneWidget);
    await press(tester, 'Deal for');
    await press(tester, 'Split');
    await press(tester, 'Split');
    await press(tester, 'Stand');
    await press(tester, 'Stand');
    await press(tester, 'Split');
    expect(control(RegExp('^Your hand 4')), findsOneWidget);
    for (var i = 0; i < 24; i++) {
      if (control('Stand').evaluate().isEmpty) break;
      await press(tester, i.isEven ? 'Hit' : 'Stand');
    }
    await wait(tester, 60);
    expect(control(RegExp('^Deal for')), findsOneWidget);
    await tapOn(tester, control('Menu'));
    await scrollThrough(tester);
    await closeApp(tester);
  });

  testEveryShape('blackjack, broke', (tester) async {
    await open(tester, 'Ts 9d 8s Tc', chips: 25);
    await press(tester, 'Deal for');
    await press(tester, 'Stand');
    expect(find.textContaining('out of chips'), findsOneWidget);
    await press(tester, 'New stake');
    expect(control('1,000 chips'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a blackjack pays 3 to 2 and counts in the stats', (
    tester,
  ) async {
    useShape(tester, const Size(390, 844));
    final services = await open(tester, 'As 9d Ks Tc');
    await tapOn(tester, control('Clear'));
    await tapOn(tester, control('Bet 100 more'));
    await press(tester, 'Deal for 100');
    expect(control(RegExp('Blackjack! You win 150')), findsOneWidget);
    expect(control('1,150 chips'), findsOneWidget);
    expect(services.stats.blackjackRounds, 1);
    expect(services.stats.blackjacks, 1);
    expect(services.stats.biggestBlackjackWin, 150);
    await closeApp(tester);
  });

  testWidgets('the hidden card stays hidden until the player is done', (
    tester,
  ) async {
    useShape(tester, const Size(390, 844));
    await open(tester, 'Ts 9d 9s Tc');
    await press(tester, 'Deal for');
    expect(control(RegExp('10 of clubs')), findsNothing);
    await press(tester, 'Stand');
    expect(control(RegExp('10 of clubs')), findsOneWidget);
    expect(control(RegExp('Nobody wins')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('insurance is offered against an ace', (tester) async {
    useShape(tester, const Size(390, 844));
    await open(tester, 'Ts Ad 9s Kc');
    await tapOn(tester, control('Clear'));
    await tapOn(tester, control('Bet 100 more'));
    await press(tester, 'Deal for');
    expect(control('Hit'), findsNothing);
    await press(tester, 'Insure');
    // The bet is lost and the insurance pays the same.
    expect(control(RegExp('Nobody wins')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a round goes on after the app was closed', (tester) async {
    useShape(tester, const Size(390, 844));
    final store = Store.memory();
    await open(tester, 'Ts 9d 5s Tc 6h', store: store);
    await press(tester, 'Deal for');
    await closeApp(tester);

    await pumpApp(tester, store: store, screen: const BlackjackScreen());
    expect(control('975 chips'), findsOneWidget);
    await press(tester, 'Hit');
    expect(control(RegExp('You win 25')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('leaving in the middle of the deal stops every timer', (
    tester,
  ) async {
    useShape(tester, const Size(390, 844));
    await open(tester, 'Ts 9d 5s Tc 6h');
    await tester.tap(control(RegExp('^Deal for')));
    await tester.pump(const Duration(milliseconds: 300));
    await closeApp(tester);
  });

  testWidgets('keyboard', (tester) async {
    useShape(tester, const Size(1440, 900));
    await open(tester, '8s 6d 8h Th 3d 2c Tc 5s 9h');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await wait(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await wait(tester);
    expect(control(RegExp('^Your hand 2')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await wait(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await wait(tester, 60);
    expect(control(RegExp('^Deal for 25')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('starts from the home screen', (tester) async {
    useShape(tester, const Size(390, 844));
    await pumpApp(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    await tapOn(tester, control('Single player'));
    await tapOn(tester, control('Blackjack'));
    expect(find.byType(BlackjackScreen), findsOneWidget);
    await closeApp(tester);
  });
}
