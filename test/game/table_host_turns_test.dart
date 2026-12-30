import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/actions.dart';
import 'package:war_house/core/bots/bot_profile.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/poker_table.dart';
import 'package:war_house/core/table_event.dart';
import 'package:war_house/game/table_host.dart';

import '../support/host_game.dart';

void main() {
  group('starting', () {
    hostTest('nothing is dealt before start', (create) async {
      final game = create();
      await game.seconds(60);
      expect(game.view.phase, HandPhase.idle);
      expect(game.host.started, isFalse);
      await game.deal();
      expect(game.host.started, isTrue);
      expect(game.betting, isTrue);
    });

    hostTest('starting twice deals once', (create) async {
      final game = create();
      game.host
        ..start()
        ..start();
      await game.seconds(1);
      expect(game.count(TableEventType.handStarted), 1);
    });

    hostTest('one player waits for a second', (create) async {
      final game = create(people: 1);
      game.host.start();
      await game.seconds(30);
      expect(game.view.phase, HandPhase.idle);
      game.host.addPlayer(person('b'));
      await game.seconds(1);
      expect(game.betting, isTrue);
    });

    hostTest('hands follow each other', (create) async {
      final game = create();
      await game.deal();
      for (var hand = 2; hand <= 5; hand++) {
        game.foldOut();
        await game.seconds(2.9);
        expect(game.view.handNumber, hand - 1);
        await game.seconds(0.2);
        expect(game.view.handNumber, hand);
      }
      expect(game.chips, 6000);
    });
  });

  group('acting', () {
    hostTest('input out of turn is ignored', (create) async {
      final game = create();
      await game.deal();
      final seq = game.view.seq;
      final others = ['a', 'b', 'c']..remove(game.turn);
      for (final id in [...others, 'nobody', '']) {
        expect(game.host.act(id, PlayerAction.fold), isFalse, reason: id);
      }
      expect(game.view.seq, seq);
    });

    hostTest('an illegal action changes nothing but sends a new view', (
      create,
    ) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      final seq = game.view.seq;
      expect(game.host.act(id, PlayerAction.check), isFalse);
      expect(game.host.act(id, const PlayerAction.raise(1)), isFalse);
      expect(game.turn, id);
      expect(game.stack(id), id == game.smallBlind ? 1990 : 2000);
      expect(game.view.seq, seq + 2);
    });

    hostTest('input based on an earlier turn is stale', (create) async {
      final game = create(people: 2);
      await game.deal();
      final id = game.turn!;
      final old = game.view.seq;
      expect(game.host.act(id, PlayerAction.call, seq: old), isTrue);
      game.checkOrCall();
      await game.seconds(1);
      game.checkOrCall();
      expect(game.turn, id);
      expect(game.host.act(id, PlayerAction.fold, seq: old), isFalse);
      // Chatter during the turn does not make its views stale.
      final current = game.view.seq;
      game.host.emote(game.bigBlind, 'wave');
      expect(game.host.act(id, PlayerAction.check, seq: current), isTrue);
    });

    hostTest('a second tap does nothing', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      final seq = game.view.seq;
      expect(game.host.act(id, PlayerAction.call, seq: seq), isTrue);
      expect(game.host.act(id, PlayerAction.call, seq: seq), isFalse);
      expect(game.view.potTotal, 50);
    });

    hostTest('nobody can act between streets', (create) async {
      final game = create(people: 2);
      await game.deal();
      game
        ..checkOrCall()
        ..checkOrCall();
      expect(game.view.phase, HandPhase.awaitingAdvance);
      expect(game.host.act('a', PlayerAction.check), isFalse);
      expect(game.host.act('b', PlayerAction.fold), isFalse);
      await game.seconds(1);
      expect(game.view.street, Street.flop);
    });
  });

  group('the turn clock', () {
    hostTest('folds a player who faces a bet', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      expect(game.view.turnMillisTotal, 30000);
      expect(game.view.turnMillisLeft, 30000);
      await game.seconds(12);
      expect(game.view.turnMillisLeft, 18000);
      await game.seconds(17.9);
      expect(game.turn, id);
      await game.seconds(0.2);
      expect(game.turn, isNot(id));
      expect(game.seat(id)!.folded, isTrue);
    });

    hostTest('checks for a player who can', (create) async {
      final game = create(people: 2);
      await game.deal();
      game.checkOrCall();
      final id = game.turn!;
      await game.seconds(30);
      expect(game.seat(id)!.folded, isFalse);
      expect(game.events.last.type, TableEventType.check);
    });

    hostTest('zero seconds means no clock', (create) async {
      final game = create(config: const GameConfig(turnSeconds: 0));
      await game.deal();
      final id = game.turn;
      expect(game.view.turnMillisTotal, 0);
      await game.wait(const Duration(days: 1));
      expect(game.turn, id);
    });

    hostTest('two missed turns in a row sit a cash player out', (create) async {
      final game = create(people: 2);
      await game.deal();
      // Only this player sleeps; the other keeps acting.
      final sleeper = game.turn!;
      final other = sleeper == 'a' ? 'b' : 'a';
      await game.seconds(30);
      expect(game.seat(sleeper)!.sittingOut, isFalse);
      await game.nextHand();
      if (game.turn == other) game.act(PlayerAction.call);
      await game.seconds(30);
      while (game.view.phase != HandPhase.complete) {
        game.turn == other ? game.checkOrCall() : await game.seconds(30);
      }
      expect(game.seat(sleeper)!.sittingOut, isTrue);
      final hand = game.view.handNumber;
      await game.seconds(120);
      expect(game.view.handNumber, hand, reason: 'nobody left to play against');

      game.host.setSittingOut(sleeper, false);
      await game.seconds(5);
      expect(game.view.handNumber, hand + 1);
    });

    hostTest('acting in between resets the count', (create) async {
      final game = create(people: 2);
      await game.deal();
      for (var i = 0; i < 6; i++) {
        // Every other turn of everybody runs out.
        final id = game.turn!;
        await game.seconds(30);
        expect(game.seat(id)!.sittingOut, isFalse);
        if (game.view.phase == HandPhase.complete) await game.nextHand();
        while (game.turn == null) {
          await game.seconds(1);
        }
        game.checkOrCall();
        while (game.view.phase != HandPhase.complete) {
          game.turn == null ? await game.seconds(1) : game.checkOrCall();
        }
        await game.nextHand();
      }
    });
  });

  group('bots', () {
    hostTest('take their time while their clock runs', (create) async {
      final game = create(people: 1);
      game.host.addBot(BotProfile.byId('olive')!);
      await game.deal();
      // Think times, in tenths of a second.
      final turns = <int>[];
      var ticks = 0;
      for (var i = 0; i < 5000 && turns.length < 20; i++) {
        if (game.turn == 'olive') {
          final total = game.host.config.turnSeconds * 1000;
          expect(game.view.turnMillisTotal, total);
          expect(game.view.turnMillisLeft, closeTo(total - ticks * 100, 200));
          ticks++;
        } else {
          if (ticks > 0) turns.add(ticks);
          ticks = 0;
          if (game.turn == 'a') game.checkOrCall();
          if (game.stack('a') == 0) game.host.rebuy('a');
        }
        await game.seconds(0.1);
      }
      expect(turns, hasLength(20));
      expect(turns, everyElement(inInclusiveRange(9, 11)));
    });

    hostTest('cannot be played by anybody else', (create) async {
      final game = create(people: 1);
      game.host.addBot(BotProfile.byId('olive')!);
      await game.deal();
      while (game.turn != 'olive') {
        game.checkOrCall();
      }
      expect(game.host.act('a', PlayerAction.fold), isFalse);
      expect(game.turn, 'olive');
    });
  });

  group('pausing', () {
    hostTest('stops the clock and resumes where it was', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      await game.seconds(10);
      game.host.setPaused(true);
      expect(game.view.paused, isTrue);
      await game.seconds(600);
      expect(game.turn, id);
      expect(game.view.turnMillisLeft, 20000);
      expect(game.host.act(id, PlayerAction.fold), isFalse);
      game.host.setPaused(false);
      await game.seconds(19.9);
      expect(game.turn, id);
      await game.seconds(0.2);
      expect(game.turn, isNot(id));
    });

    hostTest('stops bots, streets and the next deal', (create) async {
      final game = create(people: 2);
      await game.deal();
      game
        ..checkOrCall()
        ..checkOrCall();
      game.host.setPaused(true);
      await game.seconds(60);
      expect(game.view.street, Street.preflop);
      game.host.setPaused(false);
      await game.seconds(1);
      expect(game.view.street, Street.flop);

      game.foldOut();
      game.host.setPaused(true);
      await game.seconds(60);
      expect(game.view.handNumber, 1);
      game.host.setPaused(false);
      await game.nextHand();
    });

    hostTest('players may come and go while paused', (create) async {
      final game = create();
      await game.deal();
      game.host.setPaused(true);
      final id = game.turn!;
      game.host
        ..setConnected(id, false)
        ..removePlayer(id)
        ..addPlayer(person('z'));
      await game.seconds(60);
      expect(game.turn, id, reason: 'still paused');
      game.host.setPaused(false);
      await game.seconds(0.1);
      expect(game.turn, isNot(id));
      expect(game.host.players.map((p) => p.id), isNot(contains(id)));
    });
  });

  hostTest('dispose stops everything and later calls are harmless', (
    create,
  ) async {
    final game = create();
    await game.deal();
    final id = game.turn!;
    game.events.clear();
    game.host.dispose();
    expect(game.host.act(id, PlayerAction.fold), isFalse);
    expect(game.host.addPlayer(person('z')), -1);
    game.host
      ..setPaused(true)
      ..setPaused(false)
      ..setConnected(id, false)
      ..setConnected(id, true)
      ..setSittingOut(id, true)
      ..rebuy(id)
      ..emote(id, 'wave')
      ..removePlayer(id)
      ..start()
      ..dispose();
    await game.seconds(600);
    expect(game.events, isEmpty);
  });

  group('bots', () {
    testWidgets('wait for their cards, once per hand', (tester) async {
      const second = Duration(seconds: 1);
      final host =
          TableHost(
              const GameConfig(),
              random: Random(1),
              clock: () => tester.binding.clock.now().millisecondsSinceEpoch,
              pacing: const Pacing(
                beforeFirstHand: second,
                deal: Duration(seconds: 3),
                thinkMin: second,
                thinkMax: second,
                nextStreet: second,
                runoutStreet: second,
                afterFold: second,
                afterShowdown: second,
              ),
            )
            ..addPlayer(person('a'))
            ..addBot(BotProfile.all[0])
            ..addBot(BotProfile.all[1])
            ..addBot(BotProfile.all[2]);
      final acted = <Duration>[];
      final start = tester.binding.clock.now();
      host.changes.listen((events) {
        const actions = {
          TableEventType.fold,
          TableEventType.check,
          TableEventType.call,
          TableEventType.bet,
          TableEventType.raise,
        };
        if (events.any((e) => actions.contains(e.type))) {
          acted.add(tester.binding.clock.now().difference(start));
        }
      });
      host.start();
      await tester.pump(second);
      expect(host.viewFor(null).handNumber, 1);
      expect(host.viewFor('a').isHeroTurn, isFalse, reason: 'a bot is first');

      for (var i = 0; i < 40 && acted.length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(second);
      // Dealt at 1 s, three seconds of dealing, one of thinking.
      expect(acted.first, const Duration(seconds: 5));
      if (acted.length > 1) {
        expect(acted[1], const Duration(seconds: 6), reason: 'only once');
      }
      host.dispose();
    });
  });
}
