import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';

import 'reference_evaluator.dart';

/// What a run of [playRandomHands] came across, to prove that it was not a run
/// of boring hands.
class HandStatistics {
  int hands = 0;
  int actions = 0;
  int showdowns = 0;
  int sidePots = 0;
  int splitPots = 0;
  int runouts = 0;

  @override
  String toString() =>
      '$hands hands, $actions actions, $showdowns showdowns, '
      '$sidePots with side pots, $splitPots with split pots, $runouts run-outs';
}

/// Plays [tables] random tables of [handsPerTable] hands each and checks every
/// rule that has to hold whatever the players do.
HandStatistics playRandomHands({
  required int seed,
  required BettingLimit limit,
  required bool antes,
  int tables = 250,
  int handsPerTable = 8,
}) {
  final random = Random(seed);
  final statistics = HandStatistics();
  for (var i = 0; i < tables; i++) {
    final players = 2 + random.nextInt(8);
    final bigBlind = 2 + random.nextInt(40);
    final config = GameConfig(
      limit: limit,
      smallBlind: 1 + random.nextInt(bigBlind),
      bigBlind: bigBlind,
      ante: antes ? 1 + random.nextInt(bigBlind) : 0,
      handsPerLevel: random.nextInt(4),
      maxSeats: players + random.nextInt(GameConfig.seatLimit - players + 1),
    );
    final table = PokerTable(config, random: random);
    final seats = [for (var s = 0; s < config.maxSeats; s++) s]
      ..shuffle(random);
    for (final seat in seats.take(players)) {
      table.sit(seat, 'p$seat', _randomStack(random, bigBlind));
    }
    for (var h = 0; h < handsPerTable && table.canStartHand; h++) {
      _RandomHand(table, random, statistics).play();
      for (final seat in table.occupied) {
        if (seat.stack == 0) seat.stack = _randomStack(random, bigBlind);
        seat.sittingOut = random.nextInt(12) == 0;
      }
    }
  }
  return statistics;
}

/// Mostly short and uneven, sometimes less than a blind or very deep.
int _randomStack(Random random, int bigBlind) => switch (random.nextInt(6)) {
  0 => 1 + random.nextInt(bigBlind * 2),
  1 => bigBlind * (100 + random.nextInt(200)),
  _ => bigBlind + random.nextInt(bigBlind * 30),
};

class _RandomHand {
  _RandomHand(this.table, this.random, this.statistics);

  final PokerTable table;
  final Random random;
  final HandStatistics statistics;

  /// Chips at the table, which no hand may change.
  late int _chips;
  final Map<int, int> _stacksBefore = {};

  /// Chips each seat has put in, worked out from the events alone.
  final Map<int, int> _contributed = {};

  /// The part of [_contributed] on the current street.
  final Map<int, int> _street = {};

  void play() {
    _chips = table.occupied.fold(0, (sum, s) => sum + s.stack);
    for (final s in table.occupied) {
      _stacksBefore[s.index] = s.stack;
    }
    final dealtIn = {for (final s in table.eligible) s.index};

    _track(table.startHand());
    expect({
      for (final s in table.occupied)
        if (s.inHand) s.index,
    }, dealtIn);
    _checkCards();
    _checkState();

    // Nobody can raise more often than they have chips, so this is generous.
    var steps = 0;
    var ranOut = false;
    while (table.phase != HandPhase.complete) {
      expect(++steps, lessThan(2000), reason: 'the hand never ends');
      if (table.phase == HandPhase.betting) {
        _checkTurn();
        _act();
      } else {
        ranOut = ranOut || (table.isRunout && table.board.length < 5);
        _track(table.advance());
      }
      _checkState();
    }

    statistics.hands++;
    if (ranOut) statistics.runouts++;
    _checkPayout();
  }

  void _act() {
    final legal = table.legalActions!;
    final seat = table.toAct;
    final offered = [
      PlayerAction.fold,
      if (legal.canCheck) PlayerAction.check,
      if (legal.canCall) PlayerAction.call,
      if (legal.canRaise) ...[
        PlayerAction.raise(legal.minRaiseTo),
        PlayerAction.raise(legal.maxRaiseTo),
        PlayerAction.raise(
          legal.minRaiseTo +
              random.nextInt(legal.maxRaiseTo - legal.minRaiseTo + 1),
        ),
      ],
    ];
    _checkIllegalActions(legal, seat);
    // Fewer folds and all-ins than chance, so that hands go somewhere.
    var action = offered[random.nextInt(offered.length)];
    if (action.type == ActionType.fold && random.nextInt(3) > 0) {
      action = legal.canCheck ? PlayerAction.check : PlayerAction.call;
    }
    final allIn = action.raiseTo == legal.allInTo;
    if (action.type == ActionType.raise && allIn && random.nextInt(3) > 0) {
      action = PlayerAction.raise(legal.minRaiseTo);
    }
    statistics.actions++;
    _track(table.act(seat, action));
  }

  void _checkIllegalActions(LegalActions legal, int seat) {
    final illegal = [
      legal.canCheck ? PlayerAction.call : PlayerAction.check,
      if (legal.canRaise) ...[
        PlayerAction.raise(legal.minRaiseTo - 1),
        PlayerAction.raise(legal.maxRaiseTo + 1),
      ] else
        PlayerAction.raise(legal.allInTo),
    ];
    for (final action in illegal) {
      expect(
        () => table.act(seat, action),
        throwsA(isA<IllegalActionException>()),
        reason: '$action with ${legal.toJson()}',
      );
    }
    final other = (seat + 1) % table.seats.length;
    expect(
      () => table.act(other, PlayerAction.fold),
      throwsA(isA<IllegalActionException>()),
    );
  }

  /// Follows the chips through the events, independently of the table's books.
  void _track(List<TableEvent> events) {
    for (final e in events) {
      switch (e.type) {
        case TableEventType.antePosted:
          _put(e.seat, e.amount, street: false);
        case TableEventType.blindPosted || TableEventType.call:
          _put(e.seat, e.amount);
        case TableEventType.bet || TableEventType.raise:
          _put(e.seat, e.amount - (_street[e.seat] ?? 0));
        case TableEventType.uncalledReturned:
          _put(e.seat, -e.amount);
        case TableEventType.streetDealt:
          _street.clear();
        default:
      }
    }
  }

  void _put(int seat, int amount, {bool street = true}) {
    _contributed[seat] = (_contributed[seat] ?? 0) + amount;
    if (street) _street[seat] = (_street[seat] ?? 0) + amount;
  }

  void _checkCards() {
    final cards = [for (final s in table.occupied) ...s.hole, ...table.board];
    expect(cards.toSet(), hasLength(cards.length), reason: 'duplicate card');
    for (final s in table.occupied) {
      expect(s.hole, hasLength(s.inHand ? 2 : 0));
    }
  }

  void _checkState() {
    final complete = table.phase == HandPhase.complete;
    final stacks = table.occupied.fold(0, (sum, s) => sum + s.stack);
    expect(stacks + (complete ? 0 : table.potTotal), _chips);
    for (final s in table.occupied) {
      expect(s.stack, greaterThanOrEqualTo(0));
      expect(s.handBet, _contributed[s.index] ?? 0, reason: 'seat ${s.index}');
      if (!complete) {
        expect(s.stack + s.handBet, _stacksBefore[s.index]);
      }
    }
    expect(
      table.pots.fold(0, (sum, p) => sum + p.amount),
      table.potTotal,
      reason: 'the pots hold every chip bet',
    );
    for (final pot in table.pots) {
      expect(pot.eligible, isNotEmpty);
      expect(pot.eligible.every((i) => table.seats[i]!.live), isTrue);
    }
    if (!complete) _checkCards();
  }

  void _checkTurn() {
    final seat = table.seats[table.toAct]!;
    final legal = table.legalActions!;
    expect(seat.canAct, isTrue);
    expect(legal.canCheck, !legal.canCall);
    expect(legal.callAmount, inInclusiveRange(0, seat.stack));
    expect(legal.allInTo, seat.streetBet + seat.stack);
    if (legal.canRaise) {
      expect(legal.minRaiseTo, greaterThan(legal.currentBet));
      expect(
        legal.maxRaiseTo,
        inInclusiveRange(legal.minRaiseTo, legal.allInTo),
      );
    } else {
      expect((legal.minRaiseTo, legal.maxRaiseTo), (0, 0));
    }
    if (table.config.limit == BettingLimit.noLimit && legal.canRaise) {
      expect(legal.maxRaiseTo, legal.allInTo);
    }
  }

  void _checkPayout() {
    final live = [
      for (final s in table.occupied)
        if (s.live) s.index,
    ];
    final won = <int, int>{};
    for (final pot in table.results) {
      expect(pot.winners, isNotEmpty);
      expect(pot.winners.fold(0, (sum, w) => sum + w.amount), pot.amount);
      for (final w in pot.winners) {
        expect(live, contains(w.seat), reason: 'only live players win');
        won[w.seat] = (won[w.seat] ?? 0) + w.amount;
      }
    }
    if (table.results.length > 1) statistics.sidePots++;
    if (table.results.any((p) => p.winners.length > 1)) statistics.splitPots++;
    if (live.length > 1) {
      statistics.showdowns++;
      expect(table.board, hasLength(5));
    }

    for (final s in table.occupied) {
      final winnings = won[s.index] ?? 0;
      final own = _contributed[s.index] ?? 0;
      expect(s.stack, _stacksBefore[s.index]! - own + winnings);
      // From each opponent at most what this player put in too.
      final most = _contributed.values.fold(0, (sum, c) => sum + min(c, own));
      expect(winnings, lessThanOrEqualTo(most), reason: 'seat ${s.index}');
    }
    expect(won, _referencePayout(live));
  }

  /// Who should win what, worked out chip layer by chip layer.
  Map<int, int> _referencePayout(List<int> live) {
    final values = {
      if (live.length > 1)
        for (final i in live)
          i: ReferenceEvaluator.best([...table.seats[i]!.hole, ...table.board]),
    };
    // Layers of one chip from everybody who has that many in, joined into pots
    // while the same players can win them.
    final pots = <({List<int> eligible, int amount})>[];
    for (var chip = 1; ; chip++) {
      final paying = _contributed.values.where((c) => c >= chip).length;
      if (paying == 0) break;
      final eligible = [
        for (final i in live)
          if (_contributed[i]! >= chip) i,
      ];
      final last = pots.lastOrNull;
      if (last != null && last.eligible.length == eligible.length) {
        pots.last = (eligible: eligible, amount: last.amount + paying);
      } else {
        pots.add((eligible: eligible, amount: paying));
      }
    }

    final won = <int, int>{};
    for (final pot in pots) {
      var winners = pot.eligible;
      if (live.length > 1) {
        final best = winners
            .map((i) => values[i]!)
            .reduce((a, b) => ReferenceEvaluator.compare(a, b) >= 0 ? a : b);
        winners = [
          for (final i in winners)
            if (ReferenceEvaluator.compare(values[i]!, best) == 0) i,
        ];
      }
      final size = table.seats.length;
      int fromButton(int seat) => (seat - table.button - 1 + size) % size;
      winners = List.of(winners)
        ..sort((a, b) => fromButton(a).compareTo(fromButton(b)));
      for (final (order, i) in winners.indexed) {
        final odd = order < pot.amount % winners.length ? 1 : 0;
        won[i] = (won[i] ?? 0) + pot.amount ~/ winners.length + odd;
      }
    }
    return won;
  }
}

/// Registers the random hands tests for one betting limit.
void testRandomHands(BettingLimit limit) {
  for (final antes in [false, true]) {
    test('${limit.name} ${antes ? 'with' : 'without'} antes', () {
      final statistics = playRandomHands(
        seed: 1000 + limit.index * 10 + (antes ? 1 : 0),
        limit: limit,
        antes: antes,
      );
      printOnFailure('$statistics');
      expect(statistics.hands, greaterThan(1500));
      expect(statistics.showdowns, greaterThan(300));
      expect(statistics.sidePots, greaterThan(100));
      expect(statistics.splitPots, greaterThan(20));
      expect(statistics.runouts, greaterThan(100));
    });
  }
}
