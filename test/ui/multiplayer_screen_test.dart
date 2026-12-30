import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/room_rules.dart';
import 'package:war_house/ui/screens/home_screen.dart';
import 'package:war_house/ui/screens/host_screen.dart';
import 'package:war_house/ui/screens/multiplayer_screen.dart';
import 'package:war_house/ui/screens/settings_screen.dart';

import '../support/app_harness.dart';

void main() {
  final code = find.byKey(const Key('room-code'));

  String typed(WidgetTester tester) => tester
      .widget<EditableText>(
        find.descendant(of: code, matching: find.byType(EditableText)),
      )
      .controller
      .text;

  testEveryShape('multiplayer', (tester) async {
    await pumpApp(
      tester,
      screen: const MultiplayerScreen(game: GameKind.blackjack),
    );
    await scrollThrough(tester);
    await closeApp(tester);
  });

  testWidgets('screen readers name every field', (tester) async {
    final semantics = tester.ensureSemantics();
    String nameOf(Finder field) => tester.getSemantics(field).label;

    await pumpApp(tester, screen: const MultiplayerScreen());
    expect(nameOf(code), contains('Room code'));
    expect(
      nameOf(find.byKey(const Key('lan-address'))),
      contains('Address of the game'),
    );
    await closeApp(tester);

    await pumpApp(tester, screen: const SettingsScreen());
    expect(nameOf(find.byType(TextField)), contains('Matchmaking server'));
    await closeApp(tester);
    semantics.dispose();
  });

  testWidgets('a room code is written in capitals, without odd characters', (
    tester,
  ) async {
    await pumpApp(tester, screen: const MultiplayerScreen());
    await tester.enterText(code, 'k7q-px2!?');
    await settleFrames(tester);
    expect(typed(tester), 'K7Q-PX2');
    await closeApp(tester);
  });

  testWidgets('a code of the wrong length is explained', (tester) async {
    await pumpApp(tester, screen: const MultiplayerScreen());
    await tester.enterText(code, 'K7Q');
    await settleFrames(tester);
    await tapOn(tester, find.byKey(const Key('join-code')));
    expect(find.text('Could not join'), findsOneWidget);
    expect(find.textContaining('Room codes have 6'), findsOneWidget);
    await tapOn(tester, control('OK'));
    expect(typed(tester), 'K7Q', reason: 'nothing has to be typed again');
    await closeApp(tester);
  });

  testWidgets('an invitation link opens with the code filled in', (
    tester,
  ) async {
    await pumpApp(tester, joinCode: 'K7QPX2');
    expect(find.byType(MultiplayerScreen), findsOneWidget);
    expect(typed(tester), 'K7QPX2');
    await tapOn(tester, control('Back'));
    expect(find.byType(HomeScreen), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('hosting starts with sensible values', (tester) async {
    await pumpApp(
      tester,
      prepare: (services) => services.profile.rename('Zoë'),
    );
    await tapOn(tester, control('Multiplayer'));
    await tapOn(tester, control('Poker'));
    await tapOn(tester, find.byKey(const Key('host-game')));
    expect(find.byType(HostScreen), findsOneWidget);
    expect(find.text("Zoë's table"), findsOneWidget);

    for (final way in ['Same Wi-Fi', 'Internet']) {
      await tapOn(tester, control(RegExp('^$way')));
    }
    expect(find.text('Choose Wi-Fi, internet or both.'), findsOneWidget);
    await closeApp(tester);
  });
}
