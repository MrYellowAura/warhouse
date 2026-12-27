import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/bots/bot_profile.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';

import '../support/host_game.dart';

void main() {
  const tournament = GameConfig(format: GameFormat.tournament);

  group('taking a seat', () {
    hostTest('seats fill up and then there is no room', (create) async {
      final game = create(config: const GameConfig(maxSeats: 3), people: 2);
      expect(game.host.hasRoom, isTrue);
      expect(game.host.addBot(BotProfile.byId('vera')!), 2);
      expect(game.host.hasRoom, isFalse);
      expect(game.host.addPlayer(person('z')), -1);
      expect(game.host.players, hasLength(3));
    });

    hostTest('a wanted seat is given if it is free', (create) async {
      final game = create(people: 1);
      expect(game.host.addPlayer(person('x'), seat: 4), 4);
      expect(game.host.addPlayer(person('y'), seat: 4), 1);
      expect(game.host.addPlayer(person('z'), seat: 99), 2);
      expect(game.host.addPlayer(person('w'), seat: -3), 3);
    });

    hostTest('nobody sits twice, nor does a bot', (create) async {
      final game = create(people: 1);
      expect(game.host.addPlayer(person('a')), -1);
      expect(game.host.addBot(BotProfile.byId('vera')!), 1);
      expect(game.host.addBot(BotProfile.byId('vera')!), -1);
    });

    hostTest('joining a cash game mid-hand means playing the next one', (
      create,
    ) async {
      final game = create();
      await game.deal();
      expect(game.host.addPlayer(person('d')), 3);
      expect(game.seat('d')!.inHand, isFalse);
      expect(game.seat('d')!.cards, isNull);
      game.foldOut();
      await game.nextHand();
      expect(game.seat('d')!.inHand, isTrue);
      expect(game.chips, 8000);
    });

    hostTest('a running tournament takes nobody new', (create) async {
      final game = create(config: tournament);
      expect(game.host.hasRoom, isTrue);
      await game.deal();
      expect(game.host.hasRoom, isFalse);
      expect(game.host.addPlayer(person('d')), -1);
    });
  });

  group('leaving', () {
    hostTest('between hands frees the seat at once', (create) async {
      final game = create();
      await game.deal();
      game.foldOut();
      game.host.removePlayer('b');
      expect(game.view.seats[1], isNull);
      await game.nextHand();
      expect(game.view.seats.nonNulls.where((s) => s.inHand), hasLength(2));
    });

    hostTest('on their turn folds at once', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      game.host.removePlayer(id);
      await game.seconds(0);
      expect(game.turn, isNot(id));
      game.foldOut();
      expect(game.count(TableEventType.playerLeft), 1);
      expect(game.view.seats.nonNulls, hasLength(2));
    });

    hostTest('gives up the hand even when they could check', (create) async {
      final game = create();
      await game.deal();
      game
        ..checkOrCall()
        ..checkOrCall();
      final id = game.turn!;
      expect(id, game.bigBlind);
      game.host.removePlayer(id);
      await game.seconds(0);
      expect(
        game.events.map((e) => e.type),
        contains(TableEventType.fold),
        reason: 'someone who has left the table cannot win the pot',
      );
    });

    hostTest('before their turn folds when it comes', (create) async {
      final game = create();
      await game.deal();
      final id = game.bigBlind;
      game.host.removePlayer(id);
      expect(game.host.players.map((p) => p.id), isNot(contains(id)));
      game.act(const PlayerAction.raise(100));
      game.act(PlayerAction.call);
      await game.seconds(0);
      expect(game.events.map((e) => e.type), contains(TableEventType.fold));
      await game.checkDown();
      expect(game.view.seats.nonNulls, hasLength(2));
      expect(game.chips, 6000 - 1980);
    });

    hostTest('when folded frees the seat only after the hand', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      game.act(PlayerAction.fold);
      game.host.removePlayer(id);
      expect(game.view.seats.nonNulls, hasLength(3));
      game.foldOut();
      expect(game.view.seats.nonNulls, hasLength(2));
    });

    hostTest('all-in stays in the hand and the board runs out', (create) async {
      final game = create(people: 2);
      await game.deal();
      final id = game.turn!;
      game
        ..allIn()
        ..checkOrCall();
      game.host.removePlayer(id);
      await game.seconds(20);
      expect(game.view.board, hasLength(5));
      expect(game.view.seats.nonNulls, hasLength(1));
    });

    hostTest('leaves the last player waiting for company', (create) async {
      final game = create(people: 2);
      await game.deal();
      game.host.removePlayer(game.turn!);
      await game.seconds(60);
      expect(game.view.phase, HandPhase.complete);
      expect(game.view.gameOver, isFalse);
      expect(game.view.handNumber, 1);
      game.host.addPlayer(person('z'));
      await game.seconds(5);
      expect(game.view.handNumber, 2);
    });

    hostTest('twice, or as a stranger, does nothing', (create) async {
      final game = create();
      await game.deal();
      game.host
        ..removePlayer('a')
        ..removePlayer('a')
        ..removePlayer('nobody');
      await game.seconds(1);
      while (game.betting) {
        game.act(PlayerAction.fold);
        await game.seconds(0);
      }
      expect(game.count(TableEventType.playerLeft), 1);
    });
  });

  group('connections', () {
    hostTest('the turn of a lost player is held, then folded', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      game.host.setConnected(id, false);
      expect(game.seat(id)!.connected, isFalse);
      await game.seconds(11.9);
      expect(game.turn, id);
      await game.seconds(0.2);
      expect(game.turn, isNot(id));
      expect(game.seat(id)!.folded, isTrue);
    });

    hostTest('losing the connection never adds time', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      await game.seconds(25);
      game.host.setConnected(id, false);
      await game.seconds(5.1);
      expect(game.turn, isNot(id));
    });

    hostTest('coming back in time keeps the hand', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      game.host.setConnected(id, false);
      await game.seconds(8);
      game.host.setConnected(id, true);
      await game.seconds(8);
      expect(game.turn, id);
      expect(game.host.act(id, PlayerAction.call), isTrue);
    });

    hostTest('dropping in and out cannot hold up the table forever', (
      create,
    ) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      for (var i = 0; i < 12 && game.turn == id; i++) {
        await game.seconds(10);
        game.host
          ..setConnected(id, false)
          ..setConnected(id, true);
      }
      expect(game.turn, isNot(id), reason: 'two minutes for a 30 second turn');
    });

    hostTest('without a turn clock a lost player is still not waited for', (
      create,
    ) async {
      final game = create(config: const GameConfig(turnSeconds: 0));
      await game.deal();
      final id = game.turn!;
      game.host.setConnected(id, false);
      await game.seconds(12.1);
      expect(game.turn, isNot(id));
    });

    hostTest('a lost cash player is not dealt in until back', (create) async {
      final game = create();
      await game.deal();
      game.host.setConnected('a', false);
      while (game.betting) {
        game.turn == 'a' ? await game.seconds(12) : game.act(PlayerAction.fold);
      }
      await game.nextHand();
      expect(game.seat('a')!.inHand, isFalse);
      final stack = game.stack('a');
      game.foldOut();
      game.host.setConnected('a', true);
      await game.nextHand();
      expect(game.seat('a')!.inHand, isTrue);
      expect(stack, greaterThan(0));
    });

    hostTest('a lost tournament player keeps paying blinds', (create) async {
      final game = create(config: tournament);
      await game.deal();
      game.host.setConnected('a', false);
      for (var hand = 0; hand < 6; hand++) {
        while (game.betting) {
          game.turn == 'a'
              ? await game.seconds(12)
              : game.act(PlayerAction.fold);
        }
        await game.nextHand();
        expect(game.seat('a')!.inHand, isTrue);
      }
      expect(game.stack('a'), lessThan(2000));
    });
  });

  group('sitting out', () {
    hostTest('starts with the next hand and costs nothing', (create) async {
      final game = create();
      await game.deal();
      final id = game.turn!;
      game.host.setSittingOut(id, true);
      expect(game.turn, id, reason: 'this hand is still played');
      game.foldOut();
      final stack = game.stack(id);
      for (var hand = 0; hand < 4; hand++) {
        await game.nextHand();
        expect(game.seat(id)!.inHand, isFalse);
        expect(game.seat(id)!.sittingOut, isTrue);
        game.foldOut();
      }
      expect(game.stack(id), stack);
      game.host.setSittingOut(id, false);
      await game.nextHand();
      expect(game.seat(id)!.inHand, isTrue);
    });

    hostTest('in a tournament cards are folded at once', (create) async {
      final game = create(config: tournament);
      await game.deal();
      final id = game.turn!;
      game.host.setSittingOut(id, true);
      await game.seconds(0);
      expect(game.turn, isNot(id));
      expect(game.seat(id)!.folded, isTrue);
      game.foldOut();
      await game.nextHand();
      expect(game.seat(id)!.inHand, isTrue);
    });

    hostTest('bots wait for the only person', (create) async {
      final game = create(people: 1);
      game.host
        ..addBot(BotProfile.byId('olive')!)
        ..addBot(BotProfile.byId('vera')!);
      await game.deal();
      game.host.setSittingOut('a', true);
      await game.seconds(300);
      final hand = game.view.handNumber;
      await game.seconds(300);
      expect(game.view.handNumber, hand);
      game.host.setSittingOut('a', false);
      await game.seconds(5);
      expect(game.view.handNumber, hand + 1);
    });
  });

  group('rebuying', () {
    /// Two players all-in until one is broke. Returns their id.
    Future<String> bust(HostGame game) async {
      await game.deal();
      for (;;) {
        await game.shoveDown();
        for (final id in ['a', 'b']) {
          if (game.stack(id) == 0) return id;
        }
        await game.nextHand();
      }
    }

    hostTest('gives a broke player a new stack and deals on', (create) async {
      final game = create(people: 2);
      final id = await bust(game);
      expect(game.count(TableEventType.playerBusted), 1);
      final hand = game.view.handNumber;
      await game.seconds(60);
      expect(game.view.handNumber, hand, reason: 'waits for the decision');
      expect(game.view.gameOver, isFalse);
      game.host.rebuy(id);
      expect(game.stack(id), 2000);
      game.host.rebuy(id);
      expect(game.stack(id), 2000);
      await game.seconds(5);
      expect(game.view.handNumber, hand + 1);
      expect(game.chips, 6000);
    });

    hostTest('the only person is told that they are broke', (create) async {
      // The bots wait for them, so the finished hand stays on the table. If the
      // view did not say so, there would be no way to go on.
      final game = create(people: 1);
      game.host.addBot(BotProfile.byId('finn')!);
      await game.deal();
      while (game.stack('a') > 0 || game.view.phase != HandPhase.complete) {
        game.turn == 'a' ? game.allIn() : await game.seconds(1);
      }
      final hand = game.view.handNumber;
      await game.seconds(60);
      expect(game.view.handNumber, hand);
      expect(game.seat('a')!.busted, isTrue);
      game.host.rebuy('a');
      await game.seconds(5);
      expect(game.view.handNumber, hand + 1);
    });

    hostTest('is refused with chips left, mid-hand or all-in', (create) async {
      final game = create(people: 2);
      await game.deal();
      game.host.rebuy('a');
      final id = game.turn!;
      game.allIn();
      expect(game.stack(id), 0);
      game.host.rebuy(id);
      expect(game.stack(id), 0);
      expect(game.chips, 4000);
      expect(game.count(TableEventType.playerRebought), 0);
    });

    hostTest('is not possible when switched off: the game ends', (
      create,
    ) async {
      final game = create(
        people: 2,
        config: const GameConfig(allowRebuy: false),
      );
      final id = await bust(game);
      expect(game.view.gameOver, isTrue);
      game.host.rebuy(id);
      expect(game.stack(id), 0);
      expect(
        [for (final s in game.view.standings) (s.place, s.player.id)],
        [(1, id == 'a' ? 'b' : 'a'), (2, id)],
      );
      expect(game.count(TableEventType.gameOver), 1);
      await game.seconds(600);
      expect(game.view.phase, HandPhase.complete);
    });
  });

  group('tournaments', () {
    hostTest('end with one winner and a full list of places', (create) async {
      final game = create(config: tournament, people: 5);
      await game.deal();
      while (!game.view.gameOver) {
        await game.shoveDown();
        if (!game.view.gameOver) await game.nextHand();
      }
      final standings = game.view.standings;
      expect([for (final s in standings) s.place], [1, 2, 3, 4, 5]);
      expect({for (final s in standings) s.player.id}, hasLength(5));
      expect(game.stack(standings.first.player.id), 10000);
      expect(game.count(TableEventType.gameOver), 1);
      expect(
        game.events.lastWhere((e) => e.type == TableEventType.gameOver).seat,
        game.seat(standings.first.player.id)!.index,
      );
      await game.seconds(600);
      expect(game.view.gameOver, isTrue);
    });

    hostTest('out in the same hand: the bigger stack places higher', (
      create,
    ) async {
      var seen = 0;
      for (var seed = 0; seed < 60 && seen < 5; seed++) {
        final game = create(config: tournament, seed: seed);
        await game.deal();
        // The first hand makes the stacks unequal, then it is all-in or bust.
        game
          ..act(const PlayerAction.raise(400))
          ..act(PlayerAction.call)
          ..act(PlayerAction.fold);
        await game.seconds(1);
        game.foldOut();

        while (!game.view.gameOver) {
          await game.nextHand();
          final stacks = {
            for (final s in game.view.seats.nonNulls)
              s.player.id: s.stack + s.bet,
          };
          final alreadyOut = game.view.standings.length;
          await game.shoveDown();
          if (game.view.standings.length - alreadyOut < 3) continue;

          final [winner, second, third] = game.view.standings;
          expect([winner.place, second.place, third.place], [1, 2, 3]);
          expect(game.stack(winner.player.id), 6000);
          final better = stacks[second.player.id]!;
          final worse = stacks[third.player.id]!;
          expect(better, greaterThanOrEqualTo(worse));
          if (better > worse) seen++;
        }
      }
      expect(seen, 5, reason: 'the situation has to come up');
    });

    hostTest('leaving takes the next place from the bottom', (create) async {
      final game = create(config: tournament);
      await game.deal();
      final first = game.turn!;
      game.host.removePlayer(first);
      await game.seconds(0);
      game.foldOut();
      expect(
        [for (final s in game.view.standings) (s.place, s.player.id)],
        [(3, first)],
      );
      expect(game.view.gameOver, isFalse);
      await game.nextHand();
      final second = game.turn!;
      game.host.removePlayer(second);
      await game.seconds(0);
      expect(game.view.gameOver, isTrue);
      expect([for (final s in game.view.standings) s.place], [1, 2, 3]);
      expect(game.view.standings[1].player.id, second);
    });
  });

  hostTest('emotes reach the table, but not from strangers', (create) async {
    final game = create();
    game.events.clear();
    game.host
      ..emote('b', 'clap')
      ..emote('nobody', 'clap');
    expect(game.events.single.type, TableEventType.emote);
    expect((game.events.single.seat, game.events.single.text), (1, 'clap'));
  });
}
