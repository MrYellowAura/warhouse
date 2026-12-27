import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';

import '../support/table_fixture.dart';

void main() {
  (int, int, int) positions(TableFixture t) =>
      (t.table.button, t.table.smallBlindSeat, t.table.bigBlindSeat);

  /// Ends the hand by folding to the last player.
  void foldOut(TableFixture t) {
    while (t.table.phase == HandPhase.betting) {
      t.table.act(t.table.toAct, fold);
    }
    expect(t.table.phase, HandPhase.complete);
  }

  group('heads-up', () {
    test('the button posts the small blind and acts first before the flop', () {
      final t = TableFixture([1000, 1000])..deal(button: 0);
      expect(positions(t), (0, 0, 1));
      expect((t.stack(0), t.stack(1)), (990, 980));
      expect(t.table.toAct, 0);
      expect(t.legal.callAmount, 10);
    });

    test('the big blind acts first on every later street', () {
      final t = TableFixture([1000, 1000])..deal(button: 0);
      t.play([(0, call), (1, check)]);
      for (final street in [Street.flop, Street.turn, Street.river]) {
        t.next();
        expect(t.table.street, street);
        t.play([(1, check), (0, check)]);
      }
      t.next();
      expect(t.table.phase, HandPhase.complete);
    });

    test('the button alternates', () {
      final t = TableFixture([1000, 1000])..deal(button: 0);
      for (final button in [1, 0, 1, 0]) {
        foldOut(t);
        t.table.startHand();
        expect(positions(t), (button, button, 1 - button));
      }
    });
  });

  group('three or more players', () {
    test('blinds sit left of the button and the next player opens', () {
      final t = TableFixture([1000, 1000, 1000, 1000])..deal(button: 1);
      expect(positions(t), (1, 2, 3));
      expect(t.table.toAct, 0);
      expect(t.table.potTotal, 30);
    });

    test('three-handed, the button opens before the flop', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      expect(positions(t), (0, 1, 2));
      expect(t.table.toAct, 0);
      t.play([(0, call), (1, call), (2, check)]);
      t.next();
      expect(t.table.toAct, 1, reason: 'small blind first after the flop');
    });

    test('later streets start left of the button, past folded players', () {
      final t = TableFixture([1000, 1000, 1000, 1000])..deal(button: 0);
      t.play([(3, call), (0, call), (1, fold), (2, check)]);
      t.next();
      t.play([(2, check), (3, check), (0, check)]);
      expect(t.table.phase, HandPhase.awaitingAdvance);
    });

    test('empty and broke seats are skipped by button and blinds', () {
      final t = TableFixture([1000, null, 0, 1000, null, 1000]);
      t.deal(button: 0);
      expect(positions(t), (0, 3, 5));
      expect(t.seat(2).inHand, isFalse);
      expect(t.seat(2).hole, isEmpty);
      foldOut(t);
      t.table.startHand();
      expect(positions(t), (3, 5, 0));
      foldOut(t);
      t.table.startHand();
      expect(positions(t), (5, 0, 3));
    });

    test('a player sitting out gets no cards and pays no blinds', () {
      final t = TableFixture([1000, 1000, 1000, 1000]);
      t.seat(1).sittingOut = true;
      t.deal(button: 0);
      expect(positions(t), (0, 2, 3));
      expect(t.stack(1), 1000);
      foldOut(t);
      expect(t.stack(1), 1000);
    });

    test('the button survives its seat becoming empty', () {
      final t = TableFixture([1000, 1000, 1000, 1000])..deal(button: 1);
      foldOut(t);
      t.table.stand(1);
      t.table.startHand();
      expect(positions(t), (2, 3, 0));
    });
  });

  group('from three players to two', () {
    // TDA rule "Button in Heads-up": when heads-up play starts, the button is
    // adjusted if needed so that nobody has the big blind twice in a row.
    for (var out = 0; out < 3; out++) {
      final role = ['button', 'small blind', 'big blind'][out];
      test('nobody pays the big blind twice when the $role goes', () {
        final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
        final paidLast = t.table.bigBlindSeat;
        foldOut(t);
        t.table.stand(out);
        t.table.startHand();
        expect(t.table.smallBlindSeat, t.table.button);
        expect(t.table.bigBlindSeat, isNot(paidLast));
      });
    }
  });

  group('dealing', () {
    test('everyone gets two cards, the button last', () {
      final t = TableFixture([1000, 1000, 1000]);
      final events = t.deal(button: 1);
      expect(
        [
          for (final e in events)
            if (e.type == TableEventType.holeDealt) e.seat,
        ],
        [2, 0, 1, 2, 0, 1],
      );
      expect(
        events
            .where((e) => e.type == TableEventType.holeDealt)
            .every((e) => e.cards.isEmpty),
        isTrue,
        reason: 'events go to every player, so they must not carry hole cards',
      );
      final dealt = [for (final s in t.table.occupied) ...s.hole];
      expect(dealt.toSet(), hasLength(6));
    });

    test('three, one and one board cards', () {
      final t = TableFixture([1000, 1000])
        ..deal(button: 0, board: 'as kd 7h 2c 9s');
      t.play([(0, call), (1, check)]);
      final counts = <int>[];
      while (t.table.phase != HandPhase.complete) {
        for (final e in t.table.advance()) {
          if (e.type == TableEventType.streetDealt) counts.add(e.cards.length);
        }
        while (t.table.phase == HandPhase.betting) {
          t.table.act(t.table.toAct, check);
        }
      }
      expect(counts, [3, 1, 1]);
      expect('${t.table.board}', '[as, kd, 7h, 2c, 9s]');
    });
  });

  group('short blinds and antes', () {
    test('a short big blind still makes the others call the full blind', () {
      final t = TableFixture([1000, 1000, 5, 1000])..deal(button: 0);
      expect(t.seat(2).allIn, isTrue);
      expect(t.table.toAct, 3);
      expect(t.legal.callAmount, 20);
      expect(t.legal.minRaiseTo, 40);
    });

    test('a short small blind does not change the call either', () {
      final t = TableFixture([1000, 3, 1000, 1000])..deal(button: 0);
      expect(t.table.toAct, 3);
      expect(t.legal.callAmount, 20);
      t.play([(3, call), (0, call), (2, check)]);
      expect(t.table.phase, HandPhase.awaitingAdvance);
    });

    test('heads-up, a big blind for less closes the betting at once', () {
      final t = TableFixture([1000, 5])
        ..deal(
          button: 0,
          hole: {0: 'as ad', 1: '7c 2d'},
          board: 'ks qh 9d 4c 3s',
        );
      expect(t.table.phase, HandPhase.awaitingAdvance);
      final events = t.finish();
      expect(amountsOf(events, TableEventType.uncalledReturned), [(0, 5)]);
      expect((t.stack(0), t.stack(1)), (1005, 0));
    });

    test('heads-up, a small blind for less closes the betting at once', () {
      final t = TableFixture([4, 1000])
        ..deal(
          button: 0,
          hole: {0: 'as ad', 1: '7c 2d'},
          board: 'ks qh 9d 4c 3s',
        );
      expect(t.table.phase, HandPhase.awaitingAdvance);
      t.finish();
      expect((t.stack(0), t.stack(1)), (8, 996));
    });

    test('heads-up, a small blind worth the whole stack closes it too', () {
      final t = TableFixture([10, 1000])..deal(button: 0);
      expect(t.table.phase, HandPhase.awaitingAdvance);
      expect(t.table.isRunout, isTrue);
    });

    test('everyone all-in from the blinds runs the board out', () {
      final t = TableFixture([20, 20])..deal(button: 0);
      // The button still has 10 to call with.
      t.play([(0, call)]);
      final events = t.finish();
      expect(t.table.board, hasLength(5));
      expect(
        events.where((e) => e.type == TableEventType.cardsRevealed).length,
        2,
      );
      expect(t.stack(0) + t.stack(1), 40);
    });

    test('antes are paid first and do not count towards the call', () {
      final t = TableFixture([
        1000,
        1000,
        1000,
      ], config: const GameConfig(ante: 5));
      final events = t.deal(button: 0);
      expect(amountsOf(events, TableEventType.antePosted), [
        (1, 5),
        (2, 5),
        (0, 5),
      ]);
      expect(amountsOf(events, TableEventType.blindPosted), [(1, 10), (2, 20)]);
      expect(t.table.potTotal, 45);
      expect(t.legal.callAmount, 20);
      expect(t.legal.minRaiseTo, 40);
    });

    test('a player with only an ante can win only the antes', () {
      final t =
          TableFixture([3, 1000, 1000, 1000], config: const GameConfig(ante: 5))
            ..deal(
              button: 0,
              hole: {0: 'as ad', 1: '7c 2d', 2: 'ks kd', 3: 'qs qd'},
              board: '3c 4h 8s 9d jc',
            );
      expect(t.seat(0).allIn, isTrue);
      t.play([(3, call), (1, call), (2, check)]);
      t.finish();
      expect(t.stack(0), 12, reason: 'three from each of four players');
      // Kings win the rest: 2 x 3 of ante and 20 x 3 of blinds.
      expect(t.stack(2), 1000 - 25 + 66);
    });

    test('a player broke after the ante posts no blind but stays in', () {
      final t = TableFixture([
        1000,
        1000,
        5,
      ], config: const GameConfig(ante: 5));
      final events = t.deal(button: 0);
      expect(amountsOf(events, TableEventType.blindPosted), [(1, 10)]);
      expect(t.seat(2).allIn, isTrue);
      expect(t.table.toAct, 0);
      expect(t.legal.callAmount, 20);
    });
  });

  group('blind levels', () {
    test('rise after the given number of hands and are announced', () {
      final t = TableFixture([
        100000,
        100000,
      ], config: const GameConfig(handsPerLevel: 2, ante: 2));
      final bigBlinds = <int>[];
      final announced = <int, int>{};
      for (var hand = 1; hand <= 8; hand++) {
        for (final e in t.table.startHand()) {
          if (e.type == TableEventType.blindsUp) announced[hand] = e.amount;
        }
        bigBlinds.add(t.table.bigBlind);
        expect(t.table.currentBet, t.table.bigBlind);
        foldOut(t);
      }
      expect(bigBlinds, [20, 20, 30, 30, 40, 40, 60, 60]);
      expect(announced, {3: 30, 5: 40, 7: 60});
    });
  });

  group('starting a hand', () {
    test('needs two players with chips', () {
      final t = TableFixture([1000, 0, null]);
      expect(t.table.canStartHand, isFalse);
      expect(t.table.startHand, throwsStateError);
      t.table.sit(2, 'late', 500);
      expect(t.table.canStartHand, isTrue);
    });

    test('is not possible during a hand', () {
      final t = TableFixture([1000, 1000])..deal(button: 0);
      expect(t.table.startHand, throwsStateError);
    });

    test('a player who sits down mid-hand waits for the next one', () {
      final t = TableFixture([1000, 1000, null])..deal(button: 0);
      t.table.sit(2, 'late', 500);
      expect(t.seat(2).inHand, isFalse);
      t.play([(0, call), (1, check)]);
      t.finish();
      expect(t.stack(2), 500);
      t.table.startHand();
      expect(t.seat(2).inHand, isTrue);
    });

    test('players in a hand cannot stand up, others can', () {
      final t = TableFixture([1000, 1000, 0])..deal(button: 0);
      expect(() => t.table.stand(0), throwsStateError);
      t.table.stand(2);
      expect(t.table.seats[2], isNull);
    });

    test('a seat holds one player and a player one seat', () {
      final t = TableFixture([1000, 1000, null]);
      expect(() => t.table.sit(0, 'x', 100), throwsArgumentError);
      expect(() => t.table.sit(2, 'p0', 100), throwsArgumentError);
      expect(() => t.table.sit(3, 'x', 100), throwsArgumentError);
      expect(() => t.table.sit(-1, 'x', 100), throwsArgumentError);
    });
  });
}
