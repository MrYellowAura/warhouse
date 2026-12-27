import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';

import '../support/table_fixture.dart';

void main() {
  /// The results as `[pot size, {seat: chips won}]`. Lists rather than records,
  /// which matchers do not compare deeply.
  List<List<Object>> paid(TableFixture t) => [
    for (final pot in t.table.results)
      [
        pot.amount,
        {for (final w in pot.winners) w.seat: w.amount},
      ],
  ];

  List<int> stacks(TableFixture t) => [
    for (final s in t.table.occupied) s.stack,
  ];

  group('side pots', () {
    // Four all-ins of 100, 300, 600 and 1000. The last 400 are uncalled.
    TableFixture fourWay(Map<int, String> hole) {
      final t = TableFixture([1000, 100, 300, 600])
        ..deal(button: 0, hole: hole, board: '2c 7d 9h jc 3s');
      t.play([(3, raiseTo(600)), (0, raiseTo(1000)), (1, call), (2, call)]);
      return t;
    }

    test('the shortest stack with the best hand wins only the main pot', () {
      final t = fourWay({1: 'as ad', 2: 'ks kd', 3: 'qs qd', 0: 'ts td'})
        ..finish();
      expect(paid(t), [
        [
          400,
          {1: 400},
        ],
        [
          600,
          {2: 600},
        ],
        [
          600,
          {3: 600},
        ],
      ]);
      expect(stacks(t), [400, 400, 600, 600]);
    });

    test('the biggest stack with the best hand wins everything', () {
      final t = fourWay({0: 'as ad', 1: 'ks kd', 2: 'qs qd', 3: 'ts td'})
        ..finish();
      expect(paid(t), [
        [
          400,
          {0: 400},
        ],
        [
          600,
          {0: 600},
        ],
        [
          600,
          {0: 600},
        ],
      ]);
      expect(stacks(t), [2000, 0, 0, 0]);
    });

    test('a middle stack beats the shorter and loses to nobody above', () {
      final t = fourWay({2: 'as ad', 0: 'ks kd', 3: 'qs qd', 1: 'ts td'})
        ..finish();
      expect(paid(t), [
        [
          400,
          {2: 400},
        ],
        [
          600,
          {2: 600},
        ],
        [
          600,
          {0: 600},
        ],
      ]);
      expect(stacks(t), [1000, 0, 1000, 0]);
    });

    test('pots are split separately', () {
      // Seats 1 and 2 tie for the main pot, seat 2 takes the first side pot.
      final t = fourWay({1: 'as kd', 2: 'ad kc', 3: 'qs td', 0: '8s 6d'})
        ..finish();
      expect(paid(t), [
        [
          400,
          {1: 200, 2: 200},
        ],
        [
          600,
          {2: 600},
        ],
        [
          600,
          {3: 600},
        ],
      ]);
    });

    test('equal all-ins share one pot', () {
      final t = TableFixture([500, 500, 500])..deal(button: 0);
      t.play([(0, raiseTo(500)), (1, call), (2, call)]);
      expect(t.table.pots, hasLength(1));
      expect(t.table.pots.single.amount, 1500);
      expect(t.table.pots.single.eligible, [0, 1, 2]);
    });

    test('nine all-ins at nine levels', () {
      final t = TableFixture([for (var i = 1; i <= 9; i++) i * 100]);
      t.deal(
        button: 8,
        // The shorter the stack, the better the hand.
        hole: {
          0: 'as ad',
          1: 'ks kd',
          2: 'qs qd',
          3: 'js jd',
          4: 'ts td',
          5: '9s 9d',
          6: '8s 8d',
          7: '7s 7d',
          8: '6s 6d',
        },
        board: '2c 2d 3h 3c 4s',
      );
      while (t.table.phase == HandPhase.betting) {
        final legal = t.legal;
        t.table.act(
          t.table.toAct,
          legal.canRaise ? raiseTo(legal.maxRaiseTo) : call,
        );
      }
      t.finish();
      // Pot n takes 100 from each of the players with at least n hundred.
      expect(stacks(t), [900, 800, 700, 600, 500, 400, 300, 200, 100]);
    });
  });

  group('folded chips', () {
    test('stay in the pots they were bet into', () {
      final t = TableFixture([1000, 100, 1000, 1000])
        ..deal(
          button: 0,
          hole: {1: 'as ad', 2: 'ks kd', 3: 'qs qd', 0: 'ts td'},
          board: '2c 7d 9h jc 3s',
        );
      // Everyone puts in 100, then seats 2, 3 and 0 bet 200 more on the flop
      // and seat 3 gives up on the turn.
      t.play([(3, raiseTo(100)), (0, call), (1, call), (2, call)]);
      t.next();
      t.play([(2, raiseTo(200)), (3, call), (0, call)]);
      t.next();
      t.play([(2, raiseTo(100)), (3, fold), (0, call)]);
      expect(
        [
          for (final p in t.table.pots) [p.amount, p.eligible],
        ],
        [
          [
            400,
            [0, 1, 2],
          ],
          [
            800,
            [0, 2],
          ],
        ],
      );
      t.finish();
      expect(stacks(t), [600, 400, 1400, 700]);
    });

    test('from a player who bet more than a short stack make a side pot', () {
      // Seat 0 is all-in for 8. The small blind folds 10, two of which the
      // all-in player cannot win.
      final t = TableFixture([8, 1000, 1000])
        ..deal(
          button: 0,
          hole: {0: 'as ad', 1: 'ks kd', 2: '7c 2d'},
          board: '3c 4h 8s 9d jc',
        );
      t.play([(0, call), (1, fold)]);
      t.finish();
      expect(stacks(t), [24, 990, 994]);
    });
  });

  group('split pots', () {
    test('when the board plays everyone still in shares', () {
      final t = TableFixture([1000, 1000, 1000])
        ..deal(
          button: 0,
          hole: {0: '2c 3d', 1: '2d 3h', 2: '2h 3c'},
          board: 'as ks qs js ts',
        );
      t.play([(0, call), (1, call), (2, check)]);
      t.finish();
      expect(paid(t), [
        [
          60,
          {0: 20, 1: 20, 2: 20},
        ],
      ]);
      expect(t.table.results.single.description, 'Royal flush');
    });

    test('one odd chip goes to the first winner left of the button', () {
      // Seat 1 folds a small blind of 1, so the pot of 5 cannot be halved.
      const config = GameConfig(smallBlind: 1, bigBlind: 2);
      for (final (button, sb, winnerOfOddChip, other) in [
        (0, 1, 2, 0),
        (1, 2, 0, 1),
        (2, 0, 1, 2),
      ]) {
        final t = TableFixture([100, 100, 100], config: config)
          ..deal(
            button: button,
            hole: {sb: '7c 2d', winnerOfOddChip: 'as kd', other: 'ad ks'},
            board: 'qc jh 3s 4d 8c',
          );
        t.play([(button, call), (sb, fold), (winnerOfOddChip, check)]);
        t.finish();
        expect(paid(t), [
          [
            5,
            {winnerOfOddChip: 3, other: 2},
          ],
        ]);
      }
    });

    test('odd chips go one each, starting left of the button', () {
      // Three players tie. The small blind folds, so the pot is four times
      // three plus the small blind.
      for (final (smallBlind, pot, shares) in [
        (1, 13, {3: 5, 4: 4, 0: 4}),
        (2, 14, {3: 5, 4: 5, 0: 4}),
        (3, 15, {3: 5, 4: 5, 0: 5}),
      ]) {
        final t =
            TableFixture([
              for (var i = 0; i < 5; i++) 100,
            ], config: GameConfig(smallBlind: smallBlind, bigBlind: 3))..deal(
              button: 0,
              hole: {
                0: 'as kd',
                1: '7c 2d',
                2: '7d 2c',
                3: 'ad ks',
                4: 'ac kh',
              },
              board: 'qc jh 3s 4d 8c',
            );
        t.play([(3, call), (4, call), (0, call), (1, fold), (2, check)]);
        t.finish();
        expect(paid(t), [
          [pot, shares],
        ]);
      }
    });

    test('a kicker decides unless the board has a better one', () {
      TableFixture play(String board) {
        final t = TableFixture([100, 100])
          ..deal(button: 0, hole: {0: 'as 9d', 1: 'ad 8c'}, board: board);
        t.play([(0, call), (1, check)]);
        return t..finish();
      }

      expect(paid(play('ac 7h 5s 3d 2c')), [
        [
          40,
          {0: 40},
        ],
      ]);
      expect(paid(play('ac kh qs jd 2c')), [
        [
          40,
          {1: 20, 0: 20},
        ],
      ]);
    });
  });

  test('the winning hand is described and shown', () {
    final t = TableFixture(
      [1000, 1000],
    )..deal(button: 0, hole: {0: 'ks kd', 1: '7c 2d'}, board: 'kh 4s 4d 9c jh');
    t.play([(0, call), (1, check)]);
    t.finish();
    final result = t.table.results.single;
    expect(result.description, 'Full house, kings over fours');
    expect('${result.best}', '[ks, kh, kd, 4s, 4d]');
  });
}
