import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/bots/bot_profile.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';
import 'package:velvet_river/game/table_host.dart';

import '../support/privacy_monitor.dart';

/// Whole games between bots, without any waiting, watched for lost chips and
/// leaked cards.
void main() {
  TableHost botGame(GameConfig config, int bots, int seed) {
    final random = Random(seed);
    final host = TableHost(config, random: random, pacing: Pacing.instant);
    for (final bot in (List.of(BotProfile.all)..shuffle(random)).take(bots)) {
      expect(host.addBot(bot), greaterThanOrEqualTo(0));
    }
    return host;
  }

  int chipsOf(TableHost host) {
    final view = host.viewFor(null);
    final stacks = view.seats.nonNulls.fold(0, (sum, s) => sum + s.stack);
    return stacks + (view.phase == HandPhase.complete ? 0 : view.potTotal);
  }

  for (final limit in BettingLimit.values) {
    for (final (bots, ante) in [(2, 0), (6, 5), (9, 0)]) {
      test('${limit.name} tournament with $bots bots', () async {
        final config = GameConfig(
          format: GameFormat.tournament,
          limit: limit,
          startingStack: 1000,
          ante: ante,
          handsPerLevel: 4,
          maxSeats: 9,
        );
        final host = botGame(config, bots, 10 * limit.index + bots);
        final monitor = PrivacyMonitor(host);
        final finished = Completer<void>();
        final busted = <int>[];
        host.changes.listen((events) {
          expect(chipsOf(host), bots * 1000);
          for (final e in events) {
            if (e.type == TableEventType.playerBusted) busted.add(e.amount);
            if (e.type == TableEventType.gameOver) finished.complete();
          }
        });
        host.start();
        await finished.future;

        final view = host.viewFor(null);
        expect(
          [for (final s in view.standings) s.place],
          [for (var i = 1; i <= bots; i++) i],
        );
        expect({for (final s in view.standings) s.player.id}, hasLength(bots));
        expect(busted, unorderedEquals([for (var i = 2; i <= bots; i++) i]));
        final winner = view.standings.first.player.id;
        expect(host.viewFor(winner).hero!.stack, bots * 1000);
        expect(monitor.checked, greaterThan(100));
        host.dispose();
      }, timeout: const Timeout(Duration(minutes: 1)));
    }
  }

  test('a cash game of 150 hands, rebuys included', () async {
    final host = botGame(const GameConfig(startingStack: 400), 6, 5);
    final monitor = PrivacyMonitor(host);
    final finished = Completer<void>();
    var bought = 6 * 400;
    host.changes.listen((events) {
      for (final e in events) {
        if (e.type == TableEventType.playerRebought) bought += e.amount;
      }
      expect(chipsOf(host), bought);
      final view = host.viewFor(null);
      if (view.handNumber == 150 &&
          view.phase == HandPhase.complete &&
          !finished.isCompleted) {
        finished.complete();
      }
    });
    host.start();
    await finished.future;
    host.dispose();
    expect(bought, greaterThan(6 * 400), reason: 'somebody went broke');
    expect(monitor.checked, greaterThan(10000));
  });

  test('a cash game without rebuys ends with one player', () async {
    final host = botGame(
      const GameConfig(startingStack: 200, allowRebuy: false),
      4,
      8,
    );
    final finished = host.changes.firstWhere(
      (events) => events.any((e) => e.type == TableEventType.gameOver),
    );
    host.start();
    await finished;
    // The stream completes the future while it is still firing.
    await Future<void>.delayed(Duration.zero);
    final view = host.viewFor(null);
    expect(view.gameOver, isTrue);
    expect(view.seats.nonNulls.where((s) => s.stack > 0), hasLength(1));
    expect(view.standings.first.player.id, isNotEmpty);
    expect(view.standings, hasLength(4));
    host.dispose();
  });
}
