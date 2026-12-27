import 'dart:convert';
import 'dart:math';

import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/bots/bot_brain.dart';
import 'package:velvet_river/core/bots/bot_profile.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/hand_evaluator.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';
import 'package:velvet_river/core/table_view.dart';
import 'package:velvet_river/game/table_host.dart';

/// What one bot did over many hands.
class BotRecord {
  BotRecord(this.id);

  final String id;
  int hands = 0;
  int net = 0;

  /// Hands it put chips into before the flop by choice.
  int entered = 0;

  /// Decisions after the flop when its own cards had made nothing, and how
  /// many of those were bets or raises.
  int nothing = 0;
  int bluffs = 0;

  final List<int> decisionMicros = [];

  double winRate(int bigBlind) => net / bigBlind / hands * 100;
  double get entryRate => entered / hands;
  double get bluffRate => nothing == 0 ? 0 : bluffs / nothing;

  @override
  String toString() =>
      '${id.padRight(9)} $hands hands, '
      '${winRate(20).toStringAsFixed(1).padLeft(7)} bb/100, '
      'plays ${(entryRate * 100).toStringAsFixed(1)}%, '
      'bluffs ${(bluffRate * 100).toStringAsFixed(1)}% of $nothing';
}

/// Plays bots against each other.
///
/// Each one sits at the table as an ordinary player and decides from its own
/// view after a trip through JSON, so it knows exactly what a guest on another
/// device would. A decision the table refuses throws.
class BotArena {
  BotArena(this.ids, {required int seed, this.config = defaultConfig})
    : _random = Random(seed),
      records = {for (final id in ids) id: BotRecord(id)};

  static const defaultConfig = GameConfig(turnSeconds: 0, maxSeats: 9);

  final List<String> ids;
  final GameConfig config;
  final Random _random;
  final Map<String, BotRecord> records;

  BotRecord operator [](String id) => records[id]!;

  /// Plays [sessions] tables of [hands] hands with [players] bots, drawn anew
  /// each time. Everybody starts each table with a fresh stack and a random
  /// seat, and buys in again when broke.
  Future<void> play({
    required int sessions,
    int hands = 40,
    int? players,
  }) async {
    for (var i = 0; i < sessions; i++) {
      final seated = List.of(ids)..shuffle(_random);
      await _session(seated.take(players ?? ids.length), hands);
    }
  }

  Future<void> _session(Iterable<String> seated, int hands) async {
    final host = TableHost(config, random: _random, pacing: Pacing.instant);
    final brains = <String, BotBrain>{};
    final stacks = <String, int>{};
    for (final id in seated) {
      host.addPlayer(PlayerInfo(id: id, name: id, avatar: id));
      brains[id] = BotBrain(BotProfile.byId(id)!, _random);
      stacks[id] = config.startingStack;
    }
    final entered = <String>{};
    host.changes.listen((events) {
      final seats = host.viewFor(null).seats;
      for (final brain in brains.values) {
        brain.observe(events, (seat) => seats[seat]?.player.id);
      }
      if (events.any((e) => e.type == TableEventType.handStarted)) {
        entered.clear();
      }
    });
    host.start();

    var settled = 0;
    while (settled < hands) {
      final table = host.viewFor(null);
      if (table.phase == HandPhase.betting) {
        final id = table.seats[table.toAct]!.player.id;
        final view = TableView.fromJson(
          jsonDecode(jsonEncode(host.viewFor(id).toJson()))
              as Map<String, Object?>,
        );
        final action = _decide(records[id]!, brains[id]!, view, entered);
        if (!host.act(id, action)) {
          throw StateError('$id: $action with ${view.legal!.toJson()}');
        }
      } else if (table.phase == HandPhase.complete &&
          table.handNumber > settled) {
        settled = table.handNumber;
        for (final seat in table.seats.nonNulls) {
          final id = seat.player.id;
          records[id]!
            ..hands += 1
            ..net += seat.stack - stacks[id]!;
          if (seat.stack == 0) host.rebuy(id);
          stacks[id] = host.viewFor(id).hero!.stack;
        }
      } else {
        await Future<void>.delayed(Duration.zero);
      }
    }
    host.dispose();
  }

  PlayerAction _decide(
    BotRecord record,
    BotBrain brain,
    TableView view,
    Set<String> entered,
  ) {
    final watch = Stopwatch()..start();
    final action = brain.decide(view);
    record.decisionMicros.add(watch.elapsedMicroseconds);

    final puttingIn =
        action.type == ActionType.call || action.type == ActionType.raise;
    if (view.street == Street.preflop) {
      if (puttingIn && entered.add(record.id)) record.entered++;
    } else {
      final board = HandEvaluator.evaluate(view.board).category;
      final own = HandEvaluator.evaluate([...view.hero!.cards!, ...view.board])
          .category;
      if (own == board) {
        record.nothing++;
        if (action.type == ActionType.raise) record.bluffs++;
      }
    }
    return action;
  }
}
