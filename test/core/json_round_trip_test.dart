import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/cards.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';
import 'package:velvet_river/core/table_view.dart';

/// [json] after a trip over the network.
Map<String, Object?> overTheWire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  // Every field differs from its default and from its neighbours, so that a
  // forgotten or swapped field shows.
  const config = GameConfig(
    format: GameFormat.tournament,
    limit: BettingLimit.potLimit,
    speed: GameSpeed.fast,
    startingStack: 7001,
    smallBlind: 11,
    bigBlind: 23,
    ante: 3,
    handsPerLevel: 7,
    turnSeconds: 17,
    maxSeats: 3,
    allowRebuy: false,
  );
  const legal = LegalActions(
    canCheck: true,
    callAmount: 31,
    canRaise: true,
    minRaiseTo: 62,
    maxRaiseTo: 940,
    isBet: true,
    allInTo: 941,
    potAfterCall: 133,
    currentBet: 32,
  );
  final result = PotResult(
    amount: 301,
    winners: const [PotWinner(2, 151), PotWinner(0, 150)],
    description: 'Pair of nines',
    best: PlayingCard.parseAll('9c 9d as kd 2h'),
  );
  final seat = SeatView(
    index: 2,
    player: const PlayerInfo(
      id: 'x-1',
      name: 'Zoë "Ace" \u{1F0A1}',
      avatar: 'panda',
      isBot: true,
    ),
    stack: 555,
    bet: 41,
    inHand: true,
    folded: true,
    allIn: true,
    sittingOut: true,
    connected: false,
    cards: PlayingCard.parseAll('as 2c'),
    lastAction: ActionType.raise,
    lastActionAmount: 42,
    lastActionWasBet: true,
    handLabel: 'Flush, ace high',
    won: 77,
  );

  test('GameConfig', () {
    expect(GameConfig.fromJson(overTheWire(config.toJson())), config);
    for (final key in config.toJson().keys) {
      expect(
        config.toJson()[key],
        isNot(const GameConfig().toJson()[key]),
        reason: 'the test value of $key is the default',
      );
    }
  });

  test('PlayerAction', () {
    for (final action in const [
      PlayerAction.fold,
      PlayerAction.check,
      PlayerAction.call,
      PlayerAction.raise(120),
    ]) {
      expect(PlayerAction.tryParse(overTheWire(action.toJson())), action);
    }
  });

  test('PlayerAction refuses anything malformed', () {
    for (final json in <Object?>[
      null, 7, 'fold', [], {}, {'t': 'allin'}, {'t': null}, {'t': 'raise'}, //
      {'t': 'raise', 'to': 0}, {'t': 'raise', 'to': -5}, //
      {'t': 'raise', 'to': '50'}, {'t': 'raise', 'to': 50.5}, //
      {
        't': ['fold'],
      }, //
    ]) {
      expect(PlayerAction.tryParse(json), isNull, reason: '$json');
    }
  });

  test('LegalActions', () {
    final copy = LegalActions.fromJson(overTheWire(legal.toJson()));
    expect(copy.canCheck, isTrue);
    expect(copy.callAmount, 31);
    expect(copy.canRaise, isTrue);
    expect(copy.minRaiseTo, 62);
    expect(copy.maxRaiseTo, 940);
    expect(copy.isBet, isTrue);
    expect(copy.allInTo, 941);
    expect(copy.potAfterCall, 133);
    expect(copy.currentBet, 32);
  });

  test('TableEvent, every type', () {
    for (final type in TableEventType.values) {
      final event = TableEvent(
        type,
        seat: 0,
        amount: 12,
        cards: PlayingCard.parseAll('2c as'),
        text: 'été',
        allIn: true,
      );
      final copy = TableEvent.tryParse(overTheWire(event.toJson()))!;
      expect(copy.type, type);
      expect((copy.seat, copy.amount, copy.text), (0, 12, 'été'));
      expect(copy.cards, event.cards);
      expect(copy.allIn, isTrue);
    }
    final bare = TableEvent.tryParse(
      overTheWire(const TableEvent(TableEventType.handEnded).toJson()),
    )!;
    expect((bare.seat, bare.amount, bare.text), (-1, 0, ''));
    expect(bare.cards, isEmpty);
    expect(bare.allIn, isFalse);
  });

  test('an event from a newer version is skipped', () {
    expect(TableEvent.tryParse({'e': 'fireworks', 's': 1}), isNull);
    expect(TableEvent.tryParse('fold'), isNull);
    expect(TableEvent.tryParse(null), isNull);
  });

  test('PotResult', () {
    final copy = PotResult.fromJson(overTheWire(result.toJson()));
    expect(copy.amount, 301);
    expect(
      [for (final w in copy.winners) (w.seat, w.amount)],
      [(2, 151), (0, 150)],
    );
    expect(copy.description, 'Pair of nines');
    expect(copy.best, result.best);
  });

  void expectSameSeat(SeatView copy, SeatView original) {
    expect(copy.index, original.index);
    expect(copy.player.id, original.player.id);
    expect(copy.player.name, original.player.name);
    expect(copy.player.avatar, original.player.avatar);
    expect(copy.player.isBot, original.player.isBot);
    expect(copy.stack, original.stack);
    expect(copy.bet, original.bet);
    expect(copy.inHand, original.inHand);
    expect(copy.folded, original.folded);
    expect(copy.allIn, original.allIn);
    expect(copy.sittingOut, original.sittingOut);
    expect(copy.connected, original.connected);
    expect(copy.cards, original.cards);
    expect(copy.lastAction, original.lastAction);
    expect(copy.lastActionAmount, original.lastActionAmount);
    expect(copy.lastActionWasBet, original.lastActionWasBet);
    expect(copy.handLabel, original.handLabel);
    expect(copy.won, original.won);
  }

  test('SeatView, full and empty', () {
    expectSameSeat(SeatView.fromJson(overTheWire(seat.toJson())), seat);
    const plain = SeatView(
      index: 0,
      player: PlayerInfo(id: 'p', name: 'P', avatar: 'frog'),
      stack: 0,
    );
    expectSameSeat(SeatView.fromJson(overTheWire(plain.toJson())), plain);
  });

  test('TableView, every field', () {
    final view = TableView(
      config: config,
      seats: [null, null, seat],
      seq: 99,
      handNumber: 12,
      phase: HandPhase.betting,
      street: Street.turn,
      board: PlayingCard.parseAll('2c 3c 4c 5d'),
      pots: const [120, 45],
      potTotal: 206,
      button: 1,
      smallBlindSeat: 2,
      bigBlindSeat: 0,
      toAct: 2,
      turnMillisLeft: 9001,
      turnMillisTotal: 17000,
      legal: legal,
      smallBlind: 22,
      bigBlind: 46,
      ante: 6,
      level: 4,
      handsToNextLevel: 5,
      heroSeat: 2,
      heroHand: 'Ace high',
      results: [result],
      paused: true,
      gameOver: true,
      standings: const [
        Standing(1, PlayerInfo(id: 'a', name: 'A', avatar: 'lion')),
        Standing(
          2,
          PlayerInfo(id: 'b', name: 'B', avatar: 'vera', isBot: true),
        ),
      ],
    );
    final copy = TableView.fromJson(overTheWire(view.toJson()));
    expect(copy.config, config);
    expect(copy.seats[0], isNull);
    expect(copy.seats, hasLength(3));
    expectSameSeat(copy.seats[2]!, seat);
    expect((copy.seq, copy.handNumber), (99, 12));
    expect((copy.phase, copy.street), (HandPhase.betting, Street.turn));
    expect(copy.board, view.board);
    expect(copy.pots, [120, 45]);
    expect(copy.potTotal, 206);
    expect((copy.button, copy.smallBlindSeat, copy.bigBlindSeat), (1, 2, 0));
    expect(copy.toAct, 2);
    expect((copy.turnMillisLeft, copy.turnMillisTotal), (9001, 17000));
    expect(copy.legal!.toJson(), legal.toJson());
    expect((copy.smallBlind, copy.bigBlind, copy.ante), (22, 46, 6));
    expect((copy.level, copy.handsToNextLevel), (4, 5));
    expect(copy.heroSeat, 2);
    expect(copy.heroHand, 'Ace high');
    expect(copy.results.single.toJson(), result.toJson());
    expect((copy.paused, copy.gameOver), (true, true));
    expect(
      [
        for (final s in copy.standings)
          (
            s.place,
            s.player.id,
            s.player.name,
            s.player.avatar,
            s.player.isBot,
          ),
      ],
      [(1, 'a', 'A', 'lion', false), (2, 'b', 'B', 'vera', true)],
    );
  });
}
