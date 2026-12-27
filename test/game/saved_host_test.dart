import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/bots/bot_profile.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_view.dart';
import 'package:velvet_river/game/table_host.dart';

import '../support/host_game.dart';

/// A single player game that stops and goes on later.
void main() {
  final me = person('me');
  const tournament = GameConfig(
    format: GameFormat.tournament,
    startingStack: 600,
    handsPerLevel: 3,
    turnSeconds: 0,
    maxSeats: 4,
  );

  Map<String, Object?> saved(TableHost host) =>
      jsonDecode(jsonEncode(host.toJson('me'))) as Map<String, Object?>;

  int now(WidgetTester tester) =>
      tester.binding.clock.now().millisecondsSinceEpoch;

  TableHost fresh(WidgetTester tester, GameConfig config, int seed) {
    final host = TableHost(
      config,
      random: Random(seed),
      pacing: testPacing,
      clock: () => now(tester),
    )..addPlayer(me);
    for (final id in ['finn', 'olive', 'duchess']) {
      host.addBot(BotProfile.byId(id)!);
    }
    return host;
  }

  TableHost restored(
    WidgetTester tester,
    Map<String, Object?> json, {
    PlayerInfo? as,
  }) => TableHost.fromJson(
    json,
    me: as ?? me,
    random: Random(5),
    pacing: testPacing,
    clock: () => now(tester),
  );

  /// What has to be the same afterwards: everything except the counter that
  /// tells stale input apart, and the clock, which starts again.
  Map<String, Object?> picture(TableHost host) => host.viewFor('me').toJson()
    ..remove('q')
    ..remove('tl')
    ..remove('tt');

  void play(TableHost host) {
    final legal = host.viewFor('me').legal;
    if (legal == null) return;
    host.act('me', legal.canCheck ? PlayerAction.check : PlayerAction.call);
  }

  for (final seed in [1, 2, 3]) {
    testWidgets('a tournament stopped every few seconds, seed $seed', (
      tester,
    ) async {
      var host = fresh(tester, tournament, seed)..start();
      final phases = <HandPhase>{};
      for (var i = 0; i < 4000 && !host.gameOver; i++) {
        await tester.pump(const Duration(seconds: 1));
        play(host);
        // Longer apart than any wait of the host's, which starts again too.
        if (i % 7 > 0 || host.gameOver) continue;
        final before = picture(host);
        phases.add(host.viewFor(null).phase);
        final json = saved(host);
        host.dispose();
        host = restored(tester, json);
        expect(picture(host), before);
        host.start();
        expect(picture(host), before);
      }
      expect(host.gameOver, isTrue);
      expect(phases, containsAll([HandPhase.betting, HandPhase.complete]));
      final view = host.viewFor('me');
      expect([for (final s in view.standings) s.place], [1, 2, 3, 4]);
      expect(view.standings.map((s) => s.player.id).toSet(), hasLength(4));
      expect(view.seats.nonNulls.fold(0, (sum, s) => sum + s.stack), 2400);
      host.dispose();
    });
  }

  testWidgets('a player who was away still is', (tester) async {
    final host = fresh(tester, const GameConfig(maxSeats: 4), 1)..start();
    await tester.pump(const Duration(seconds: 1));
    host.setSittingOut('me', true);
    final again = restored(tester, saved(host));
    expect(again.viewFor('me').hero!.sittingOut, isTrue);
    host.dispose();
    again.dispose();
  });

  testWidgets('the turn starts with a full clock', (tester) async {
    final host = fresh(tester, const GameConfig(maxSeats: 4), 1)..start();
    while (!host.viewFor('me').isHeroTurn) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(seconds: 20));
    final json = saved(host);
    host.dispose();
    final again = restored(tester, json)..start();
    expect(again.viewFor('me').turnMillisLeft, 30000);
    await tester.pump(const Duration(seconds: 29));
    expect(again.viewFor('me').isHeroTurn, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(again.viewFor('me').isHeroTurn, isFalse);
    again.dispose();
  });

  testWidgets('a new name and face, but nobody else\'s seat', (tester) async {
    final host = fresh(tester, tournament, 1)..start();
    await tester.pump(const Duration(seconds: 1));
    final json = saved(host);
    host.dispose();
    const renamed = PlayerInfo(id: 'me', name: 'Zoë', avatar: 'frog');
    final again = restored(tester, json, as: renamed);
    expect(again.viewFor('me').hero!.player.name, 'Zoë');
    expect(again.viewFor('me').hero!.player.avatar, 'frog');
    again.dispose();
    expect(
      () => restored(tester, json, as: person('you')),
      throwsFormatException,
    );
  });
}
