import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/cards.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';

/// A table that was written down and read back has to go on exactly like the
/// one that never stopped, from every point of every hand.
void main() {
  PokerTable copyOf(PokerTable table) => PokerTable.fromJson(
    table.config,
    jsonDecode(jsonEncode(table.toJson())) as Map<String, Object?>,
  );

  PlayerAction pick(LegalActions legal, Random random) {
    final roll = random.nextInt(12);
    if (roll < 3 && legal.canRaise) {
      final span = legal.maxRaiseTo - legal.minRaiseTo;
      return PlayerAction.raise(
        roll == 0
            ? legal.maxRaiseTo
            : legal.minRaiseTo + random.nextInt(min(span, 60) + 1),
      );
    }
    if (roll == 3) return PlayerAction.fold;
    return legal.canCheck ? PlayerAction.check : PlayerAction.call;
  }

  for (final limit in BettingLimit.values) {
    test('${limit.name}, saved and restored at every step', () {
      final random = Random(77 + limit.index);
      var steps = 0;
      var showdowns = 0;
      for (var game = 0; game < 60; game++) {
        final players = 2 + random.nextInt(8);
        final table = PokerTable(
          GameConfig(
            limit: limit,
            ante: random.nextInt(3),
            handsPerLevel: 2,
            maxSeats: GameConfig.seatLimit,
          ),
        );
        final seats = [for (var i = 0; i < GameConfig.seatLimit; i++) i]
          ..shuffle(random);
        for (final seat in seats.take(players)) {
          table.sit(seat, 'p$seat', 15 + random.nextInt(900));
        }
        // The first button is drawn by lot.
        table.button = seats.first;

        /// Does the same to [table] and to a restored copy of it.
        void both(List<TableEvent> Function(PokerTable) step) {
          final copy = copyOf(table);
          expect(copy.toJson(), table.toJson());
          expect(copy.legalActions?.toJson(), table.legalActions?.toJson());
          final events = [for (final e in step(table)) e.toJson()];
          expect([for (final e in step(copy)) e.toJson()], events);
          expect(copy.toJson(), table.toJson());
          steps++;
        }

        for (var hand = 0; hand < 6 && table.canStartHand; hand++) {
          final shuffle = random.nextInt(1 << 31);
          both((t) => t.startHand(deck: Deck.shuffled(Random(shuffle))));
          while (table.phase != HandPhase.complete) {
            if (table.phase == HandPhase.betting) {
              final action = pick(table.legalActions!, random);
              both((t) => t.act(t.toAct, action));
            } else {
              both((t) => t.advance());
            }
          }
          if (table.results.first.description.isNotEmpty) showdowns++;
        }
      }
      expect(steps, greaterThan(2000));
      expect(showdowns, greaterThan(50));
    });
  }

  test('a table nobody has played at yet', () {
    final table = PokerTable(const GameConfig())..sit(3, 'a', 500);
    final copy = copyOf(table);
    expect(copy.toJson(), table.toJson());
    expect(copy.seats[3]!.stack, 500);
    expect(copy.canStartHand, isFalse);
  });
}
