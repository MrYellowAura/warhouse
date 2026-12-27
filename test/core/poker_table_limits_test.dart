import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/game_config.dart';

import '../support/table_fixture.dart';

void main() {
  group('pot limit', () {
    const potLimit = GameConfig(limit: BettingLimit.potLimit);

    test('the first raise is at most three and a half big blinds', () {
      final t = TableFixture([1000, 1000, 1000, 1000], config: potLimit)
        ..deal(button: 0);
      expect(t.legal.minRaiseTo, 40);
      expect(t.legal.maxRaiseTo, 70);
      expect(() => t.table.act(3, raiseTo(71)), throwsIllegalAction);
      t.play([(3, raiseTo(70))]);
      // Pot 100, call 70, so a raise by 170 on top of 70.
      expect(t.legal.maxRaiseTo, 240);
    });

    test('the small blind counts what it has already posted', () {
      final t = TableFixture([1000, 1000], config: potLimit)..deal(button: 0);
      // Pot 30, 10 to call: raise by 40 on top of 20.
      expect(t.legal.maxRaiseTo, 60);
    });

    test('a first bet is at most the pot', () {
      final t = TableFixture([1000, 1000, 1000], config: potLimit)
        ..deal(button: 0);
      t.play([(0, call), (1, call), (2, check)]);
      t.next();
      expect(t.legal.maxRaiseTo, 60);
      t.play([(1, raiseTo(60))]);
      // Pot 120, call 60: raise by 180 on top of 60.
      expect(t.legal.maxRaiseTo, 240);
    });

    test('antes are part of the pot', () {
      final t = TableFixture([
        1000,
        1000,
        1000,
      ], config: potLimit.copyWith(ante: 10))..deal(button: 0);
      // Pot 60, call 20: raise by 80 on top of 20.
      expect(t.legal.maxRaiseTo, 100);
    });

    test('a short stack is limited by its chips', () {
      final t = TableFixture([55, 1000, 1000], config: potLimit)
        ..deal(button: 0);
      expect(t.legal.maxRaiseTo, 55);
      expect(t.legal.minRaiseTo, 40);
    });
  });

  group('fixed limit', () {
    const fixed = GameConfig(limit: BettingLimit.fixedLimit);

    test('bets are one big blind early and two late', () {
      final t = TableFixture([5000, 5000, 5000], config: fixed)
        ..deal(button: 0);
      expect((t.legal.minRaiseTo, t.legal.maxRaiseTo), (40, 40));
      t.play([(0, raiseTo(40)), (1, call), (2, call)]);
      t.next();
      expect((t.legal.minRaiseTo, t.legal.maxRaiseTo), (20, 20));
      t.play([(1, raiseTo(20)), (2, call), (0, call)]);
      for (var street = 0; street < 2; street++) {
        t.next();
        expect((t.legal.minRaiseTo, t.legal.maxRaiseTo), (40, 40));
        t.play([(1, raiseTo(40)), (2, raiseTo(80)), (0, call), (1, call)]);
      }
    });

    test('one bet and three raises are the most with three players', () {
      final t = TableFixture([5000, 5000, 5000], config: fixed)
        ..deal(button: 0);
      // The big blind is the first bet.
      t.play([(0, raiseTo(40)), (1, raiseTo(60)), (2, raiseTo(80))]);
      expect(t.legal.canRaise, isFalse);
      t.play([(0, call), (1, call)]);
      t.next();
      t.play([
        (1, raiseTo(20)),
        (2, raiseTo(40)),
        (0, raiseTo(60)),
        (1, raiseTo(80)),
      ]);
      expect(t.legal.canRaise, isFalse);
      expect(() => t.table.act(2, raiseTo(100)), throwsIllegalAction);
    });

    test('there is no cap heads-up', () {
      final t = TableFixture([5000, 5000], config: fixed)..deal(button: 0);
      for (var bet = 2; bet <= 12; bet++) {
        expect(t.legal.canRaise, isTrue);
        t.play([(bet.isEven ? 0 : 1, raiseTo(bet * 20))]);
      }
    });

    // Robert's Rules of Poker, limit play: an all-in of less than half a bet
    // is only a call. The next player completes it to the full bet, players
    // who have acted cannot raise, and it does not count towards the cap. An
    // all-in of half a bet or more counts as a full bet.
    group('all-in for less than a full bet', () {
      /// After the flop seat 0 bets 20 and seat 1 is all-in for [to].
      TableFixture facing(int to) {
        final t = TableFixture([5000, to + 20, 5000, 5000], config: fixed)
          ..deal(button: 3);
        t.play([(2, call), (3, call), (0, call), (1, check)]);
        t.next();
        t.play([(0, raiseTo(20)), (1, raiseTo(to))]);
        return t;
      }

      test('under half a bet is completed, not raised', () {
        final t = facing(25);
        expect(t.legal.callAmount, 25);
        expect((t.legal.minRaiseTo, t.legal.maxRaiseTo), (40, 40));
      });

      test('under half a bet does not reopen the betting', () {
        final t = facing(25)..play([(2, call), (3, call)]);
        expect(t.table.toAct, 0);
        expect(t.legal.canRaise, isFalse);
      });

      test('half a bet or more is a full raise', () {
        final t = facing(35);
        expect((t.legal.minRaiseTo, t.legal.maxRaiseTo), (55, 55));
        t.play([(2, call), (3, call)]);
        expect(t.table.toAct, 0);
        expect(t.legal.canRaise, isTrue);
      });

      test('under half a bet does not use up one of the raises', () {
        final t = facing(25)..play([(2, raiseTo(40)), (3, raiseTo(60))]);
        expect(t.table.toAct, 0);
        expect(
          t.legal.canRaise,
          isTrue,
          reason: 'one bet and two raises so far, the third is allowed',
        );
      });
    });
  });
}
