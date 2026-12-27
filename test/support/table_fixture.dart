import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/cards.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';

const fold = PlayerAction.fold;
const check = PlayerAction.check;
const call = PlayerAction.call;
PlayerAction raiseTo(int amount) => PlayerAction.raise(amount);

/// A [PokerTable] with chosen stacks, button and cards, for scripted hands.
/// Blinds are 10 and 20 unless a [config] says otherwise.
class TableFixture {
  /// Seats one player per entry of [stacks]; null leaves the seat empty.
  TableFixture(List<int?> stacks, {GameConfig config = const GameConfig()})
    : table = PokerTable(config.copyWith(maxSeats: stacks.length)) {
    for (final (index, stack) in stacks.indexed) {
      if (stack != null) table.sit(index, 'p$index', stack);
    }
  }

  final PokerTable table;

  TableSeat seat(int index) => table.seats[index]!;
  int stack(int index) => seat(index).stack;
  LegalActions get legal => table.legalActions!;

  /// Starts a hand with the button on [button], which must be dealt in.
  ///
  /// [hole] and [board] fix some or all of the cards, as in `{0: 'as ad'}` and
  /// `'kc 7d 2h 9s 3c'`. Unnamed cards come from the rest of the deck in a
  /// fixed order.
  List<TableEvent> deal({
    required int button,
    Map<int, String> hole = const {},
    String board = '',
  }) {
    final size = table.seats.length;
    // The button moves to the next player when a hand starts.
    table.button = (button - 1 + size) % size;
    final events = table.startHand(
      deck: _stackedDeck(button, hole: hole, board: board),
    );
    expect(table.button, button, reason: 'the button should be on $button');
    return events;
  }

  Deck _stackedDeck(
    int button, {
    required Map<int, String> hole,
    required String board,
  }) {
    final fixedHole = {
      for (final entry in hole.entries)
        entry.key: PlayingCard.parseAll(entry.value),
    };
    final fixedBoard = PlayingCard.parseAll(board);
    final used = {
      ...fixedBoard,
      for (final cards in fixedHole.values) ...cards,
    };
    final rest = PlayingCard.all.where((c) => !used.contains(c)).toList();

    final size = table.seats.length;
    final order = [for (var i = 1; i <= size; i++) (button + i) % size]
        .where((i) => table.eligible.any((s) => s.index == i));
    return Deck.stacked([
      for (var round = 0; round < 2; round++)
        for (final index in order)
          fixedHole[index]?[round] ?? rest.removeLast(),
      ...fixedBoard,
      ...rest.reversed,
    ]);
  }

  /// Plays [actions] in order, each checked to be the turn of its seat.
  List<TableEvent> play(List<(int, PlayerAction)> actions) {
    final events = <TableEvent>[];
    for (final (seat, action) in actions) {
      expect(table.toAct, seat, reason: 'turn before $action by seat $seat');
      events.addAll(table.act(seat, action));
    }
    return events;
  }

  /// Closes the street. Betting has to be over.
  List<TableEvent> next() {
    expect(table.phase, HandPhase.awaitingAdvance);
    return table.advance();
  }

  /// Checks down and runs out the board until the hand is over.
  List<TableEvent> finish() {
    final events = <TableEvent>[];
    while (table.phase != HandPhase.complete) {
      events.addAll(
        table.phase == HandPhase.betting
            ? table.act(table.toAct, check)
            : table.advance(),
      );
    }
    return events;
  }

  /// Everything about the table that an illegal action must leave alone.
  String snapshot() => [
    table.phase,
    table.street,
    table.board,
    table.toAct,
    table.currentBet,
    table.button,
    for (final s in table.occupied)
      [
        s.index,
        s.stack,
        s.hole,
        s.inHand,
        s.folded,
        s.revealed,
        s.streetBet,
        s.handBet,
        s.lastAction,
        s.lastActionAmount,
      ],
    table.legalActions?.toJson(),
  ].toString();
}

/// Matches an [IllegalActionException].
final throwsIllegalAction = throwsA(isA<IllegalActionException>());

/// The events of [type] as `(seat, amount)` pairs.
List<(int, int)> amountsOf(List<TableEvent> events, TableEventType type) => [
  for (final e in events)
    if (e.type == type) (e.seat, e.amount),
];
