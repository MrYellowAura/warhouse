import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';

import '../support/table_fixture.dart';

void main() {
  group('the big blind option', () {
    test('the big blind may raise a limped pot', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      t.play([(0, call), (1, call)]);
      expect(t.table.toAct, 2);
      expect(t.legal.canCheck, isTrue);
      expect(t.legal.minRaiseTo, 40);
      t.play([(2, raiseTo(60))]);
      expect(t.table.toAct, 0, reason: 'the raise reopens the betting');
      expect(t.legal.canRaise, isTrue);
    });

    test('checking the option ends the round', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      t.play([(0, call), (1, call), (2, check)]);
      expect(t.table.phase, HandPhase.awaitingAdvance);
      expect(t.table.toAct, -1);
    });

    test('there is no option after a raise is called', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      t.play([(0, raiseTo(40)), (1, fold), (2, call)]);
      expect(t.table.phase, HandPhase.awaitingAdvance);
    });

    test('everybody folding to the big blind wins it the small blind', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      final events = t.play([(0, fold), (1, fold)]);
      expect(t.table.phase, HandPhase.complete);
      expect((t.stack(0), t.stack(1), t.stack(2)), (1000, 990, 1010));
      expect(amountsOf(events, TableEventType.uncalledReturned), [(2, 10)]);
      expect(t.table.results.single.amount, 20);
      expect(
        events.where((e) => e.type == TableEventType.cardsRevealed),
        isEmpty,
        reason: 'a hand won without a showdown is not shown',
      );
      expect(t.seat(2).revealed, isFalse);
    });
  });

  group('minimum raises', () {
    test('a raise has to be at least as large as the last one', () {
      final t = TableFixture([5000, 5000, 5000])..deal(button: 0);
      expect(t.legal.minRaiseTo, 40);
      t.play([(0, raiseTo(70))]); // Raises by 50.
      expect(t.legal.minRaiseTo, 120);
      t.play([(1, raiseTo(300))]); // Raises by 230.
      expect(t.legal.minRaiseTo, 530);
      t.play([(2, raiseTo(530))]);
      expect(t.legal.minRaiseTo, 760);
    });

    test('the minimum starts again at the big blind on each street', () {
      final t = TableFixture([5000, 5000, 5000])..deal(button: 0);
      t.play([(0, raiseTo(400)), (1, call), (2, call)]);
      t.next();
      expect(t.legal.isBet, isTrue);
      expect(t.legal.minRaiseTo, 20);
      t.play([(1, raiseTo(20))]);
      expect(t.legal.minRaiseTo, 40);
      expect(t.legal.isBet, isFalse);
    });

    test('a short all-in raises the price but not the minimum raise', () {
      final t = TableFixture([5000, 5000, 5000, 150])..deal(button: 2);
      // Seat 1 opens to 100 (a raise of 80), seat 2 folds, seat 3 has 150.
      t.play([(1, raiseTo(100)), (2, fold), (3, raiseTo(150))]);
      expect(t.table.toAct, 0);
      expect(t.legal.currentBet, 150);
      expect(t.legal.minRaiseTo, 230, reason: '150 plus the raise of 80');
    });

    test('a stack below the minimum raise can still go all-in', () {
      final t = TableFixture([30, 1000, 1000])..deal(button: 0);
      expect(t.legal.canRaise, isTrue);
      expect(t.legal.minRaiseTo, 30);
      expect(t.legal.maxRaiseTo, 30);
    });

    test('an all-in bet below the big blind keeps the raise size', () {
      final t = TableFixture([1000, 25, 1000])..deal(button: 0);
      t.play([(0, call), (1, call), (2, check)]);
      t.next();
      t.play([(1, raiseTo(5))]);
      expect(t.legal.callAmount, 5);
      expect(t.legal.minRaiseTo, 25);
    });
  });

  group('reopening the betting', () {
    test('one short all-in does not let earlier players raise again', () {
      final t = TableFixture([2000, 2000, 2000, 150])..deal(button: 0);
      t.play([(3, call), (0, raiseTo(120)), (1, call), (2, call)]);
      // Seat 3 has 150 in all: 30 more is less than the raise of 100.
      t.play([(3, raiseTo(150))]);
      for (final seat in [0, 1, 2]) {
        expect(t.table.toAct, seat);
        expect(t.legal.callAmount, 30);
        expect(t.legal.canRaise, isFalse);
        final before = t.snapshot();
        expect(() => t.table.act(seat, raiseTo(500)), throwsIllegalAction);
        expect(t.snapshot(), before);
        t.play([(seat, call)]);
      }
      expect(t.table.phase, HandPhase.awaitingAdvance);
    });

    test('a player who has not acted yet may raise over a short all-in', () {
      final t = TableFixture([2000, 130, 2000, 2000])..deal(button: 3);
      t.play([(2, raiseTo(100)), (3, call), (0, call), (1, raiseTo(130))]);
      expect(t.table.toAct, 2);
      expect(t.legal.canRaise, isFalse, reason: 'seat 2 made the last raise');

      final u = TableFixture([2000, 2000, 130, 2000])..deal(button: 3);
      u.play([(2, raiseTo(130)), (3, call)]);
      expect(u.table.toAct, 0);
      expect(u.legal.canRaise, isTrue);

      // Seat 1 is the big blind: a short all-in does not take its option away.
      final v = TableFixture([2000, 2000, 2000, 25])..deal(button: 3);
      v.play([(2, call), (3, raiseTo(25)), (0, call)]);
      expect(v.table.toAct, 1);
      expect(v.legal.canRaise, isTrue);
      v.play([(1, call)]);
      expect(v.table.toAct, 2);
      expect(v.legal.canRaise, isFalse);
    });

    test('several short all-ins that add up to a full raise reopen it', () {
      // A opens to 100 after the flop, then all-ins to 140 and 200: together
      // they raise A by 100, a full raise.
      final t = TableFixture([2020, 160, 220, 2020])..deal(button: 3);
      t.play([(2, call), (3, call), (0, call), (1, check)]);
      t.next();
      t.play([
        (0, raiseTo(100)),
        (1, raiseTo(140)),
        (2, raiseTo(200)),
        (3, call),
      ]);
      expect(t.table.toAct, 0);
      expect(t.legal.callAmount, 100);
      expect(t.legal.canRaise, isTrue);
      expect(t.legal.minRaiseTo, 300);
    });

    test('several short all-ins below a full raise do not', () {
      final t = TableFixture([2020, 160, 219, 2020])..deal(button: 3);
      t.play([(2, call), (3, call), (0, call), (1, check)]);
      t.next();
      t.play([
        (0, raiseTo(100)),
        (1, raiseTo(140)),
        (2, raiseTo(199)),
        (3, call),
      ]);
      expect(t.table.toAct, 0);
      expect(t.legal.callAmount, 99);
      expect(t.legal.canRaise, isFalse);
    });

    test('the same all-ins reopen it for one player and not another', () {
      // Seat 1 called 100, seat 2 called 140. The last all-in to 210 is 110
      // more for seat 1 (reopened) and 70 more for seat 2 (not reopened).
      final t = TableFixture([2020, 2020, 160, 2020, 230, 2020])
        ..deal(button: 5);
      t.play([
        (2, call),
        (3, call),
        (4, call),
        (5, fold),
        (0, call),
        (1, check),
      ]);
      t.next();
      t.play([
        (0, raiseTo(100)),
        (1, call),
        (2, raiseTo(140)),
        (3, call),
        (4, raiseTo(210)),
      ]);
      expect(t.table.toAct, 0);
      expect(t.legal.canRaise, isTrue);
      t.play([(0, call)]);
      expect(t.table.toAct, 1);
      expect(t.legal.canRaise, isTrue);
      t.play([(1, call)]);
      expect(t.table.toAct, 3);
      expect(t.legal.callAmount, 70);
      expect(t.legal.canRaise, isFalse);
    });

    test('a full raise after a short all-in reopens it for everyone', () {
      final t = TableFixture([2020, 160, 2020, 2020])..deal(button: 3);
      t.play([(2, call), (3, call), (0, call), (1, check)]);
      t.next();
      t.play([(0, raiseTo(100)), (1, raiseTo(140)), (2, raiseTo(240))]);
      t.play([(3, call)]);
      expect(t.table.toAct, 0);
      expect(t.legal.canRaise, isTrue);
      expect(t.legal.minRaiseTo, 340);
    });

    test('a checker cannot raise an all-in bet below the big blind', () {
      final t = TableFixture([1000, 1000, 25])..deal(button: 2);
      t.play([(2, call), (0, call), (1, check)]);
      t.next();
      t.play([(0, check), (1, check), (2, raiseTo(5))]);
      expect(t.table.toAct, 0);
      expect(t.legal.callAmount, 5);
      expect(t.legal.canRaise, isFalse);
    });

    test('a checker may raise a full bet', () {
      final t = TableFixture([1000, 1000])..deal(button: 0);
      t.play([(0, call), (1, check)]);
      t.next();
      t.play([(1, check), (0, raiseTo(20))]);
      expect(t.legal.canRaise, isTrue);
      expect(t.legal.minRaiseTo, 40);
    });
  });

  group('all-in', () {
    test('nobody may raise when everyone else is all-in', () {
      final t = TableFixture([1000, 300])..deal(button: 1);
      t.play([(1, raiseTo(300))]);
      expect(t.table.toAct, 0);
      expect(t.legal.canRaise, isFalse);
      expect(t.legal.callAmount, 280);
    });

    test('betting stops once one player with chips has called', () {
      final t = TableFixture([1000, 300])..deal(button: 1);
      t.play([(1, raiseTo(300)), (0, call)]);
      expect(t.table.isRunout, isTrue);
      final events = t.next();
      expect(
        [
          for (final e in events)
            if (e.type == TableEventType.cardsRevealed) e.seat,
        ],
        unorderedEquals([0, 1]),
        reason: 'all-in hands are turned face up before the board runs out',
      );
      expect(t.table.phase, HandPhase.awaitingAdvance);
      t.finish();
      expect(t.table.board, hasLength(5));
    });

    test('two players with chips go on betting beside an all-in player', () {
      final t = TableFixture([1000, 1000, 100])..deal(button: 0);
      t.play([(0, call), (1, call), (2, raiseTo(100)), (0, call), (1, call)]);
      expect(t.table.isRunout, isFalse);
      t.next();
      expect(t.table.toAct, 1);
      expect(t.seat(2).revealed, isFalse);
      t.play([(1, raiseTo(50)), (0, call)]);
      expect(t.table.phase, HandPhase.awaitingAdvance);
    });

    test('a call for less is all-in and the rest comes back', () {
      final t = TableFixture([1000, 300])
        ..deal(
          button: 0,
          hole: {0: 'as ad', 1: '7c 2d'},
          board: 'ks qh 9d 4c 3s',
        );
      final events = t.play([(0, raiseTo(1000)), (1, call)]);
      final called = events.singleWhere((e) => e.type == TableEventType.call);
      expect((called.amount, called.allIn), (280, true));
      expect(amountsOf(t.next(), TableEventType.uncalledReturned), [(0, 700)]);
      t.finish();
      expect((t.stack(0), t.stack(1)), (1300, 0));
      expect(t.table.results.single.amount, 600);
    });
  });

  group('uncalled bets', () {
    test('a bet everybody folds to comes back and is not won', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      t.play([(0, call), (1, call), (2, check)]);
      t.next();
      final events = t.play([(1, raiseTo(500)), (2, fold), (0, fold)]);
      expect(amountsOf(events, TableEventType.uncalledReturned), [(1, 500)]);
      expect(t.table.results.single.amount, 60);
      expect(t.stack(1), 1040);
    });

    test('only the part above the largest call comes back', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      final events = t.play([
        (0, raiseTo(100)),
        (1, raiseTo(400)),
        (2, fold),
        (0, fold),
      ]);
      expect(amountsOf(events, TableEventType.uncalledReturned), [(1, 300)]);
      expect(t.table.results.single.amount, 220);
      expect(t.stack(1), 1120);
    });
  });

  group('showdown order', () {
    List<int> shown(List<TableEvent> events) => [
      for (final e in events)
        if (e.type == TableEventType.cardsRevealed) e.seat,
    ];

    test('the last player to bet on the river shows first', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      t.play([(0, call), (1, call), (2, check)]);
      for (var i = 0; i < 2; i++) {
        t.next();
        t.play([(1, check), (2, check), (0, check)]);
      }
      t.next();
      t.play([(1, check), (2, raiseTo(40)), (0, call), (1, call)]);
      expect(shown(t.next()), [2, 0, 1]);
    });

    test('without a river bet it starts left of the button', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      t.play([(0, raiseTo(60)), (1, call), (2, call)]);
      final events = t.finish();
      expect(shown(events), [1, 2, 0]);
    });
  });

  group('illegal actions change nothing', () {
    void rejects(TableFixture t, int seat, PlayerAction action) {
      final before = t.snapshot();
      expect(() => t.table.act(seat, action), throwsIllegalAction);
      expect(t.snapshot(), before, reason: '$action by seat $seat');
    }

    test('acting out of turn, or for an empty seat', () {
      final t = TableFixture([1000, 1000, 1000, null])..deal(button: 0);
      for (final seat in [1, 2, 3, -1, 99]) {
        rejects(t, seat, fold);
        rejects(t, seat, call);
      }
    });

    test('checking a bet and calling nothing', () {
      final t = TableFixture([1000, 1000])..deal(button: 0);
      rejects(t, 0, check);
      t.play([(0, call)]);
      rejects(t, 1, call);
    });

    test('raises below the minimum, above the stack, or backwards', () {
      final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
      for (final to in [-50, 0, 1, 19, 20, 21, 39, 1001, 1 << 40]) {
        rejects(t, 0, raiseTo(to));
      }
      t.play([(0, raiseTo(40))]);
      rejects(t, 1, raiseTo(59));
      t.play([(1, raiseTo(60))]);
    });

    test('acting before, between and after hands', () {
      final t = TableFixture([1000, 1000]);
      rejects(t, 0, fold);
      t.deal(button: 0);
      t.play([(0, call), (1, check)]);
      rejects(t, 1, check);
      rejects(t, -1, check);
      t.finish();
      rejects(t, 1, fold);
    });
  });

  test('bet-size shortcuts stay legal and follow the pot', () {
    final t = TableFixture([1000, 1000, 1000])..deal(button: 0);
    // Pot after calling 20: 50. A pot-size raise is to 20 + 50.
    expect(t.legal.raiseToForPot(1), 70);
    expect(t.legal.raiseToForPot(0.5), 45);
    expect(t.legal.raiseToForPot(0), t.legal.minRaiseTo);
    expect(t.legal.raiseToForPot(100), 1000);
  });
}
