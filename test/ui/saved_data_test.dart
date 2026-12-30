import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:war_house/app/palette.dart';
import 'package:war_house/app/services.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/room_rules.dart';
import 'package:war_house/services/game_setup.dart';
import 'package:war_house/services/profile.dart';
import 'package:war_house/services/settings.dart';
import 'package:war_house/services/store.dart';
import 'package:war_house/ui/screens/profile_screen.dart';
import 'package:war_house/ui/screens/settings_screen.dart';
import 'package:war_house/ui/screens/single_player_screen.dart';

import '../support/app_harness.dart';

/// What the player chooses is still there after the app was closed.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// The services of an app that has just been started on this device.
  Future<AppServices> restart() async {
    SharedPreferences.resetStatic();
    return AppServices(await Store.open());
  }

  testWidgets('every setting', (tester) async {
    await pumpApp(
      tester,
      store: await Store.open(),
      screen: const SettingsScreen(),
    );
    for (final label in [
      'Sound effects',
      RegExp('^Music'),
      RegExp('^Vibration'),
      '${ThemeColour.green.label} theme',
      ThemeShade.light.label,
      '${CardBack.brass.label} card back',
      '${TableTheme.garnet.label} table',
      RegExp('^Four-colour deck'),
      AnimationPace.quick.label,
      RegExp('^Light graphics'),
      RegExp('^Confirm all-in'),
    ]) {
      await tapOn(tester, control(label));
    }
    final address = find.byType(EditableText);
    await tester.ensureVisible(address);
    await tester.enterText(address, ' wss://cards.example.org/peerjs ');
    await settleFrames(tester);

    final after = (await restart()).settings;
    expect(after.sound, isFalse);
    expect(after.music, isTrue);
    expect(after.haptics, isFalse);
    expect(after.colour, ThemeColour.green);
    expect(after.shade, ThemeShade.light);
    expect(after.lite, isTrue);
    expect(after.cardBack, CardBack.brass);
    expect(after.tableTheme, TableTheme.garnet);
    expect(after.fourColour, isTrue);
    expect(after.pace, AnimationPace.quick);
    expect(after.confirmAllIn, isFalse);
    expect(after.signalingUrl, 'wss://cards.example.org/peerjs');
  });

  testWidgets('a server address that cannot work is not kept', (tester) async {
    await pumpApp(
      tester,
      store: await Store.open(),
      screen: const SettingsScreen(),
    );
    final address = find.byType(EditableText);
    await tester.ensureVisible(address);
    await tester.enterText(address, 'https://cards.example.org');
    await settleFrames(tester);
    expect(find.textContaining('wss://'), findsWidgets);
    expect((await restart()).settings.customSignalingUrl, isEmpty);
  });

  testWidgets('name, avatar and the id behind them', (tester) async {
    final before = await pumpApp(
      tester,
      store: await Store.open(),
      screen: const ProfileScreen(),
    );
    await tester.enterText(find.byType(EditableText), '  Zoë   the 🦊 ');
    await settleFrames(tester);
    final other = Profile.avatars.firstWhere((a) => a != before.profile.avatar);
    await tapOn(tester, control(other));

    final after = (await restart()).profile;
    expect(after.name, 'Zoë the 🦊');
    expect(after.avatar, other);
    expect(after.id, before.profile.id);
  });

  testWidgets('an empty name is refused and the old one stays', (tester) async {
    final services = await pumpApp(
      tester,
      store: await Store.open(),
      screen: const ProfileScreen(),
    );
    services.profile.rename('Zoë');
    await tester.enterText(find.byType(EditableText), '   ');
    await settleFrames(tester);
    expect(find.text('Enter at least one character.'), findsOneWidget);
    expect((await restart()).profile.name, 'Zoë');
  });

  testWidgets('the last single player game', (tester) async {
    await pumpApp(
      tester,
      store: await Store.open(),
      screen: const SinglePlayerScreen(),
    );
    await tapOn(tester, control(RegExp('^High stakes')));
    await tapOn(tester, control('Deal me in'));
    await closeApp(tester);

    final setup = (await restart()).setups.single;
    expect(setup.bots, ['duchess']);
    expect(setup.config.startingStack, 100000);
    expect(setup.config.allowRebuy, isFalse);
  });

  test('results', () async {
    final before = AppServices(await Store.open());
    before.stats
      ..recordGame(tournament: true)
      ..recordTournamentWin()
      ..recordHand(won: 450)
      ..recordHand(won: 0);
    final after = (await restart()).stats;
    expect(after.gamesPlayed, 1);
    expect(after.tournamentsWon, 1);
    expect(after.handsPlayed, 2);
    expect(after.handsWon, 1);
    expect(after.biggestPot, 450);
  });

  group('damaged data never stops the app', () {
    const keys = [
      'settings',
      'profile',
      'stats',
      'setup.single',
      'setup.host',
      'game',
      'blackjack', //
    ];
    const damage = {
      'not JSON': '{"sound":',
      'a list': '[1,2,3]',
      'null': 'null',
      'the wrong types':
          '{"sound":7,"pace":[],"name":{},"id":"x","avatar":"../../x",'
          '"hands":-5,"won":"a","best":[1,1,99,"b",null],"config":[],'
          '"bots":["nobody",3],"roomName":12,"lan":"yes",'
          '"version":1,"game":{"config":{},"table":{"hand":"x"}}}',
      'impossible rules':
          '{"bots":["finn"],"config":{"startingStack":-1,"smallBlind":0,'
          '"bigBlind":1e300,"maxSeats":99,"turnSeconds":-4,"limit":"none"}}',
    };
    for (final MapEntry(key: kind, value: text) in damage.entries) {
      testWidgets(kind, (tester) async {
        SharedPreferences.setMockInitialValues({
          for (final key in keys) key: text,
        });
        final services = await pumpApp(
          tester,
          store: await Store.open(),
          screen: const SinglePlayerScreen(),
        );
        expect(services.profile.name, isNotEmpty);
        expect(Profile.avatars, contains(services.profile.avatar));
        expect(services.stats.handsPlayed, 0);
        expect(services.stats.bestHand, isNull);
        expect(services.setups.single.bots, isNotEmpty);
        expect(services.setups.single.config.problem, isNull);
        for (final game in GameKind.values) {
          expect(services.setups.hosting(game).rules.problem, isNull);
        }
        expect(services.savedGame.view, isNull);
      });
    }
  });

  test('a single player game never has more bots than chairs', () {
    expect(GameSetup.maxBots, GameConfig.seatLimit - 1);
  });
}
