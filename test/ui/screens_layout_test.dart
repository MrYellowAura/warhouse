import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/app/services.dart';
import 'package:war_house/core/bots/bot_profile.dart';
import 'package:war_house/core/cards.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/room_rules.dart';
import 'package:war_house/game/table_host.dart';
import 'package:war_house/ui/screens/about_screen.dart';
import 'package:war_house/ui/screens/games_screen.dart';
import 'package:war_house/ui/screens/host_screen.dart';
import 'package:war_house/ui/screens/how_to_play_screen.dart';
import 'package:war_house/ui/screens/profile_screen.dart';
import 'package:war_house/ui/screens/settings_screen.dart';
import 'package:war_house/ui/screens/single_player_screen.dart';
import 'package:war_house/ui/screens/stats_screen.dart';

import '../support/app_harness.dart';
import '../support/host_game.dart';

/// Every screen in every shape. An overflow or any other exception fails the
/// test by itself.
void main() {
  /// Results of somebody who has played for years, to fill every number out.
  void veteran(AppServices services) {
    services.profile.rename('Wolfgang Amade');
    for (var i = 0; i < 40; i++) {
      services.stats.recordGame(tournament: true);
      services.stats.recordTournamentWin();
      services.stats.recordHand(
        won: 987654321,
        cards: PlayingCard.parseAll('ks kh kd kc qs'),
      );
    }
  }

  final screens = <String, Widget>{
    'single player': const SinglePlayerScreen(),
    'games alone': const GamesScreen.single(),
    'games together': const GamesScreen.multiplayer(),
    'host poker': const HostScreen(game: GameKind.poker),
    'host blackjack': const HostScreen(game: GameKind.blackjack),
    'host the truce': const HostScreen(game: GameKind.truce),
    'profile': const ProfileScreen(),
    'settings': const SettingsScreen(),
    'statistics': const StatsScreen(),
    'how to play': const HowToPlayScreen(),
    'how to play the truce': const HowToPlayScreen(game: GameKind.truce),
    'about': const AboutScreen(),
  };

  testEveryShape('home', (tester) => pumpApp(tester, prepare: veteran));

  testEveryShape('home with a game to go on with', (tester) async {
    const config = GameConfig(format: GameFormat.tournament);
    late TableHost host;
    await pumpApp(
      tester,
      prepare: (services) {
        veteran(services);
        host = TableHost(config, pacing: testPacing)
          ..addPlayer(services.profile.info)
          ..addBot(BotProfile.byId('finn')!)
          ..changes.listen((_) => services.savedGame.keep(host))
          ..start();
      },
    );
    await tester.pump(testPacing.beforeFirstHand);
    host.dispose();
    await settleFrames(tester);
    final button = find.text('Continue tournament, hand 1');
    expect(button, findsOneWidget);
    expect(tester.getSize(button).height, greaterThan(14));
  });

  for (final MapEntry(key: name, value: screen) in screens.entries) {
    testEveryShape(name, (tester) async {
      await pumpApp(tester, screen: screen, prepare: veteran);
      await scrollThrough(tester);
    });
  }

  testEveryShape('statistics before the first hand', (tester) async {
    await pumpApp(tester, screen: const StatsScreen());
    await scrollThrough(tester);
  });
}
