import 'dart:math';

import 'actions.dart';
import 'cards.dart';
import 'game_config.dart';
import 'hand_evaluator.dart';
import 'table_event.dart';

enum Street {
  preflop('Pre-flop'),
  flop('Flop'),
  turn('Turn'),
  river('River');

  const Street(this.label);
  final String label;
}

enum HandPhase {
  /// No hand in progress.
  idle,

  /// Waiting for [PokerTable.toAct].
  betting,

  /// Betting is closed. Call [PokerTable.advance] for the next card or showdown.
  awaitingAdvance,

  /// Pots have been paid. Results stay readable until the next hand starts.
  complete,
}

/// A player's chips and cards. Identity (name, avatar) lives outside the rules.
class TableSeat {
  TableSeat(this.index, this.playerId, this.stack);

  final int index;
  final String playerId;
  int stack;

  /// Skipped when the next hand is dealt.
  bool sittingOut = false;

  List<PlayingCard> hole = const [];

  /// Dealt into the current hand.
  bool inHand = false;
  bool folded = false;

  /// Hole cards have been shown to the table.
  bool revealed = false;

  /// Chips bet on this street and not yet collected.
  int streetBet = 0;

  /// All chips put in during this hand, blinds and antes included.
  int handBet = 0;

  /// Stack before the hand began, to work out the net result.
  int stackAtStart = 0;

  ActionType? lastAction;

  /// Street total after the last action, for the label by the seat.
  int lastActionAmount = 0;

  /// The last raise opened the betting, so it is called a bet.
  bool lastActionWasBet = false;

  /// The bet to match when this player last acted on this street, or null if
  /// they have not acted. Decides whether a short all-in reopens raising.
  int? _actedAtBet;

  /// The same for [PokerTable._fullBet].
  int _actedAtFullBet = 0;

  /// Still contesting the pot.
  bool get live => inHand && !folded;
  bool get allIn => live && stack == 0;
  bool get canAct => live && stack > 0;

  Map<String, Object?> _toJson() => {
    'i': index,
    'id': playerId,
    'stack': stack,
    'out': sittingOut,
    'hole': [for (final c in hole) c.id],
    'in': inHand,
    'folded': folded,
    'shown': revealed,
    'bet': streetBet,
    'handBet': handBet,
    'start': stackAtStart,
    'last': lastAction?.name,
    'lastTo': lastActionAmount,
    'lastBet': lastActionWasBet,
    'actedAt': _actedAtBet,
    'actedFull': _actedAtFullBet,
  };

  factory TableSeat._fromJson(Map<String, Object?> j) =>
      TableSeat(j['i']! as int, j['id']! as String, j['stack']! as int)
        ..sittingOut = j['out']! as bool
        ..hole = _cards(j['hole'])
        ..inHand = j['in']! as bool
        ..folded = j['folded']! as bool
        ..revealed = j['shown']! as bool
        ..streetBet = j['bet']! as int
        ..handBet = j['handBet']! as int
        ..stackAtStart = j['start']! as int
        ..lastAction = ActionType.values.asNameMap()[j['last']]
        ..lastActionAmount = j['lastTo']! as int
        ..lastActionWasBet = j['lastBet']! as bool
        .._actedAtBet = j['actedAt'] as int?
        .._actedAtFullBet = j['actedFull']! as int;
}

List<PlayingCard> _cards(Object? ids) => [
  for (final id in ids! as List) PlayingCard.fromId(id as int),
];

class PotWinner {
  const PotWinner(this.seat, this.amount);
  final int seat;
  final int amount;
}

class PotResult {
  const PotResult({
    required this.amount,
    required this.winners,
    this.description = '',
    this.best = const [],
  });

  final int amount;
  final List<PotWinner> winners;

  /// The winning hand in words, or empty when everyone else folded.
  final String description;

  /// The five cards of the (first) winning hand.
  final List<PlayingCard> best;

  Map<String, Object?> toJson() => {
    'a': amount,
    'w': [
      for (final w in winners) [w.seat, w.amount],
    ],
    'd': description,
    'b': [for (final c in best) c.id],
  };

  factory PotResult.fromJson(Map<String, Object?> j) => PotResult(
    amount: j['a']! as int,
    winners: [
      for (final w in j['w']! as List)
        PotWinner((w as List)[0] as int, w[1] as int),
    ],
    description: j['d']! as String,
    best: [for (final id in j['b']! as List) PlayingCard.fromId(id as int)],
  );
}

/// A pot and the seats that can win it.
class Pot {
  const Pot(this.amount, this.eligible);
  final int amount;
  final List<int> eligible;
}

/// The rules of Texas Hold'em for one table: pure, synchronous, no timers.
///
/// Drive it with [startHand], then [act] while [phase] is
/// [HandPhase.betting], and [advance] while it is
/// [HandPhase.awaitingAdvance]. Each call returns what happened. Splitting out
/// [advance] lets the caller pace the reveal of each street.
///
/// Cards are dealt one at a time from the left of the button, two rounds, then
/// the board. There are no burn cards, which changes nothing with a random deck.
class PokerTable {
  PokerTable(this.config, {Random? random})
    : _random = random ?? Random.secure(),
      seats = List.filled(config.maxSeats, null);

  /// The table as [toJson] left it, in the middle of a hand or between two.
  /// Throws if [j] is malformed.
  factory PokerTable.fromJson(
    GameConfig config,
    Map<String, Object?> j, {
    Random? random,
  }) {
    final table = PokerTable(config, random: random)
      ..handNumber = j['hand']! as int
      ..phase = HandPhase.values.byName(j['phase']! as String)
      ..street = Street.values.byName(j['street']! as String)
      ..button = j['button']! as int
      ..smallBlindSeat = j['sb']! as int
      ..bigBlindSeat = j['bb']! as int
      ..toAct = j['toAct']! as int
      ..currentBet = j['bet']! as int
      .._lastRaise = j['lastRaise']! as int
      .._fullBet = j['fullBet']! as int
      .._betsThisStreet = j['bets']! as int
      .._lastAggressor = j['aggressor']! as int
      .._deck = Deck.stacked(_cards(j['deck']))
      ..level = j['level']! as int
      ..results = [
        for (final r in j['results']! as List)
          PotResult.fromJson((r as Map).cast()),
      ];
    table.board.addAll(_cards(j['board']));
    for (final s in j['seats']! as List) {
      final seat = TableSeat._fromJson((s as Map).cast());
      table.seats[seat.index] = seat;
    }
    return table;
  }

  final GameConfig config;
  final Random _random;
  final List<TableSeat?> seats;

  int handNumber = 0;
  HandPhase phase = HandPhase.idle;
  Street street = Street.preflop;
  final List<PlayingCard> board = [];

  int button = -1;
  int smallBlindSeat = -1;
  int bigBlindSeat = -1;

  /// Seat whose turn it is, or -1.
  int toAct = -1;

  /// The street total every player has to match.
  int currentBet = 0;

  /// Size of the last full bet or raise, the minimum for the next one.
  int _lastRaise = 0;

  /// Fixed limit only: the last bet level that counts as a full bet. An all-in
  /// for less than half a bet more leaves it where it was.
  int _fullBet = 0;
  int _betsThisStreet = 0;
  int _lastAggressor = -1;
  Deck? _deck;

  List<PotResult> results = const [];

  /// Blind level used by the current hand.
  int level = 0;

  int get smallBlind => config.smallBlindAt(level);
  int get bigBlind => config.bigBlindAt(level);
  int get ante => config.anteAt(level);

  Iterable<TableSeat> get occupied => seats.nonNulls;
  Iterable<TableSeat> get _live => occupied.where((s) => s.live);

  /// Players who could be dealt into the next hand.
  Iterable<TableSeat> get eligible =>
      occupied.where((s) => s.stack > 0 && !s.sittingOut);

  bool get handInProgress =>
      phase == HandPhase.betting || phase == HandPhase.awaitingAdvance;

  bool get canStartHand => !handInProgress && eligible.length >= 2;

  /// Every chip put in so far, including bets not yet collected.
  int get potTotal => occupied.fold(0, (sum, s) => sum + s.handBet);

  /// Betting is over because at most one live player still has chips.
  bool get isRunout =>
      handInProgress && toAct < 0 && _live.where((s) => s.canAct).length <= 1;

  TableSeat? seatOf(String playerId) =>
      occupied.where((s) => s.playerId == playerId).firstOrNull;

  /// Everything but the [config], to go on later from exactly this point. Holds
  /// every card, the deck included, so it must never leave the device.
  Map<String, Object?> toJson() => {
    'hand': handNumber,
    'phase': phase.name,
    'street': street.name,
    'board': [for (final c in board) c.id],
    'button': button,
    'sb': smallBlindSeat,
    'bb': bigBlindSeat,
    'toAct': toAct,
    'bet': currentBet,
    'lastRaise': _lastRaise,
    'fullBet': _fullBet,
    'bets': _betsThisStreet,
    'aggressor': _lastAggressor,
    'deck': [for (final c in _deck?.cards ?? const <PlayingCard>[]) c.id],
    'results': [for (final r in results) r.toJson()],
    'level': level,
    'seats': [for (final s in occupied) s._toJson()],
  };

  // Seating -----------------------------------------------------------------

  TableSeat sit(int index, String playerId, int stack) {
    if (index < 0 || index >= seats.length || seats[index] != null) {
      throw ArgumentError('Seat $index is not free');
    }
    if (seatOf(playerId) != null) {
      throw ArgumentError('$playerId is already seated');
    }
    return seats[index] = TableSeat(index, playerId, stack);
  }

  /// Removes a player. Not allowed while they are contesting a hand.
  void stand(int index) {
    final seat = seats[index];
    if (seat == null) return;
    if (handInProgress && seat.inHand) {
      throw StateError('Seat $index is in the current hand');
    }
    seats[index] = null;
  }

  // Hand flow ---------------------------------------------------------------

  List<TableEvent> startHand({Deck? deck}) {
    if (!canStartHand) throw StateError('Cannot start a hand now');
    final events = <TableEvent>[];
    handNumber++;
    final previousLevel = level;
    level = config.levelForHand(handNumber);
    events.add(TableEvent(TableEventType.handStarted, amount: handNumber));
    if (level != previousLevel) {
      events.add(TableEvent(TableEventType.blindsUp, amount: bigBlind));
    }

    _deck = deck ?? Deck.shuffled(_random);
    board.clear();
    results = const [];
    street = Street.preflop;
    _lastAggressor = -1;
    for (final s in occupied) {
      s
        ..hole = const []
        ..inHand = s.stack > 0 && !s.sittingOut
        ..folded = false
        ..revealed = false
        ..streetBet = 0
        ..handBet = 0
        ..stackAtStart = s.stack
        ..lastAction = null
        ..lastActionAmount = 0
        .._actedAtBet = null;
    }

    button = button < 0
        ? (_live.toList()[_random.nextInt(_live.length)]).index
        : _nextLive(button);
    final headsUp = _live.length == 2;
    // When play becomes heads-up the button may have to skip a seat, so that
    // nobody pays the big blind twice in a row.
    if (headsUp && _nextLive(button) == bigBlindSeat) button = bigBlindSeat;
    smallBlindSeat = headsUp ? button : _nextLive(button);
    bigBlindSeat = _nextLive(smallBlindSeat);

    if (ante > 0) {
      for (final s in _clockwiseFrom(button)) {
        final paid = _commit(s, ante, toStreet: false);
        events.add(
          TableEvent(TableEventType.antePosted, seat: s.index, amount: paid),
        );
      }
    }
    for (final (index, amount) in [
      (smallBlindSeat, smallBlind),
      (bigBlindSeat, bigBlind),
    ]) {
      final paid = _commit(seats[index]!, amount);
      if (paid > 0) {
        events.add(
          TableEvent(TableEventType.blindPosted, seat: index, amount: paid),
        );
      }
    }
    currentBet = bigBlind;
    _lastRaise = bigBlind;
    _fullBet = bigBlind;
    _betsThisStreet = 1;

    final order = _clockwiseFrom(button).toList();
    for (var round = 0; round < 2; round++) {
      for (final s in order) {
        s.hole = [...s.hole, _deck!.deal()];
        events.add(TableEvent(TableEventType.holeDealt, seat: s.index));
      }
    }

    _setTurnAfter(bigBlindSeat);
    return events;
  }

  /// Bet size in fixed limit: one big blind, doubled from the turn on.
  int get _fixedBet =>
      street.index < Street.turn.index ? bigBlind : bigBlind * 2;

  /// The choices of the player to act, or null when nobody is.
  LegalActions? get legalActions {
    if (phase != HandPhase.betting) return null;
    final s = seats[toAct]!;
    final toCall = min(_facing(s), s.stack);
    final allInTo = s.streetBet + s.stack;
    var maxTo = allInTo;
    var minTo = currentBet + _lastRaise;
    switch (config.limit) {
      case BettingLimit.noLimit:
        break;
      case BettingLimit.potLimit:
        maxTo = min(maxTo, currentBet + potTotal + _facing(s));
      case BettingLimit.fixedLimit:
        minTo = _fullBet + _fixedBet;
        maxTo = min(maxTo, minTo);
    }
    final reopened =
        s._actedAtBet == null ||
        (config.limit == BettingLimit.fixedLimit
            ? _fullBet > s._actedAtFullBet
            : currentBet - s._actedAtBet! >= _lastRaise);
    final capped =
        config.limit == BettingLimit.fixedLimit &&
        _betsThisStreet >= 4 &&
        _live.length > 2;
    final canRaise =
        allInTo > currentBet &&
        reopened &&
        !capped &&
        _live.any((o) => o != s && o.stack > 0);
    return LegalActions(
      canCheck: toCall == 0,
      callAmount: toCall,
      canRaise: canRaise,
      minRaiseTo: canRaise ? min(minTo, maxTo) : 0,
      maxRaiseTo: canRaise ? maxTo : 0,
      isBet: currentBet == 0,
      allInTo: allInTo,
      potAfterCall: potTotal + toCall,
      currentBet: currentBet,
    );
  }

  /// Applies [action] for the seat to act. Throws [IllegalActionException] and
  /// changes nothing if the rules forbid it.
  List<TableEvent> act(int seat, PlayerAction action) {
    final legal = legalActions;
    if (legal == null || seat != toAct) {
      throw const IllegalActionException('It is not your turn');
    }
    final s = seats[seat]!;
    final TableEvent event;
    switch (action.type) {
      case ActionType.fold:
        s.folded = true;
        event = TableEvent(TableEventType.fold, seat: seat);
      case ActionType.check:
        if (!legal.canCheck) {
          throw const IllegalActionException('There is a bet to call');
        }
        event = TableEvent(TableEventType.check, seat: seat);
      case ActionType.call:
        if (!legal.canCall) {
          throw const IllegalActionException('There is nothing to call');
        }
        final paid = _commit(s, legal.callAmount);
        event = TableEvent(
          TableEventType.call,
          seat: seat,
          amount: paid,
          allIn: s.stack == 0,
        );
      case ActionType.raise:
        final to = action.raiseTo;
        if (!legal.canRaise) {
          throw const IllegalActionException('You cannot raise now');
        }
        if (to < legal.minRaiseTo || to > legal.maxRaiseTo) {
          throw IllegalActionException(
            'Raise must be from ${legal.minRaiseTo} to ${legal.maxRaiseTo}',
          );
        }
        _commit(s, to - s.streetBet);
        // An all-in below the minimum does not change the raise size.
        if (to - currentBet >= _lastRaise) _lastRaise = to - currentBet;
        currentBet = to;
        if ((to - _fullBet) * 2 >= _fixedBet) {
          _fullBet = to;
          _betsThisStreet++;
        }
        _lastAggressor = seat;
        event = TableEvent(
          legal.isBet ? TableEventType.bet : TableEventType.raise,
          seat: seat,
          amount: to,
          allIn: s.stack == 0,
        );
    }
    s
      ..lastAction = action.type
      ..lastActionAmount = s.streetBet
      ..lastActionWasBet = action.type == ActionType.raise && legal.isBet
      .._actedAtBet = currentBet
      .._actedAtFullBet = _fullBet;

    final events = [event];
    if (_live.length == 1) {
      _collectBets(events);
      _payPots(events, showdown: false);
    } else {
      _setTurnAfter(seat);
    }
    return events;
  }

  /// Collects bets, then deals the next street or, after the river, holds the
  /// showdown.
  List<TableEvent> advance() {
    if (phase != HandPhase.awaitingAdvance) {
      throw StateError('Nothing to advance');
    }
    final events = <TableEvent>[];
    _collectBets(events);
    // With no more betting possible, hands are shown before the board runs out.
    if (isRunout) _reveal(events);
    if (street == Street.river) {
      _reveal(events);
      _payPots(events, showdown: true);
      return events;
    }

    street = Street.values[street.index + 1];
    final dealt = [
      for (var i = 0; i < (street == Street.flop ? 3 : 1); i++) _deck!.deal(),
    ];
    board.addAll(dealt);
    events.add(TableEvent(TableEventType.streetDealt, cards: dealt));
    currentBet = 0;
    _lastRaise = bigBlind;
    _fullBet = 0;
    _betsThisStreet = 0;
    _lastAggressor = -1;
    for (final s in occupied) {
      s._actedAtBet = null;
      if (s.canAct) {
        s
          ..lastAction = null
          ..lastActionAmount = 0;
      }
    }
    _setTurnAfter(button);
    return events;
  }

  /// Main pot first, then side pots, from everything committed so far.
  List<Pot> get pots => _potsFrom((s) => s.handBet);

  /// Like [pots] but without the bets still in front of the players.
  List<Pot> get collectedPots => _potsFrom((s) => s.handBet - s.streetBet);

  List<Pot> _potsFrom(int Function(TableSeat) chips) {
    final levels = {for (final s in _live) chips(s)}.toList()..sort();
    final out = <Pot>[];
    var previous = 0;
    for (final cap in levels) {
      if (cap == previous) continue;
      var amount = 0;
      for (final s in occupied) {
        amount += min(chips(s), cap) - min(chips(s), previous);
      }
      out.add(
        Pot(amount, [
          for (final s in _live)
            if (chips(s) >= cap) s.index,
        ]),
      );
      previous = cap;
    }
    return out;
  }

  // Internals ---------------------------------------------------------------

  /// What [s] has to add to stay in. When everyone else is all-in it is enough
  /// to match the largest of their bets, even if a blind was posted short.
  int _facing(TableSeat s) {
    final others = _live.where((o) => o != s);
    final target = others.any((o) => o.stack > 0)
        ? currentBet
        : others.fold(0, (m, o) => max(m, o.streetBet));
    return max(0, target - s.streetBet);
  }

  bool _needsToAct(TableSeat s) {
    if (!s.canAct) return false;
    final facing = _facing(s);
    if (facing > 0) return true;
    // Nobody left to bet against.
    if (!_live.any((o) => o != s && o.stack > 0)) return false;
    return s._actedAtBet == null;
  }

  void _setTurnAfter(int index) {
    for (final s in _clockwiseFrom(index)) {
      if (_needsToAct(s)) {
        toAct = s.index;
        phase = HandPhase.betting;
        return;
      }
    }
    toAct = -1;
    phase = HandPhase.awaitingAdvance;
  }

  /// Live seats clockwise, starting left of [index] and ending with it.
  Iterable<TableSeat> _clockwiseFrom(int index) sync* {
    for (var i = 1; i <= seats.length; i++) {
      final s = seats[(index + i) % seats.length];
      if (s != null && s.live) yield s;
    }
  }

  int _nextLive(int index) => _clockwiseFrom(index).first.index;

  int _commit(TableSeat s, int amount, {bool toStreet = true}) {
    final paid = min(amount, s.stack);
    s.stack -= paid;
    s.handBet += paid;
    if (toStreet) s.streetBet += paid;
    return paid;
  }

  void _collectBets(List<TableEvent> events) {
    final bettors = occupied.where((s) => s.streetBet > 0).toList()
      ..sort((a, b) => b.streetBet.compareTo(a.streetBet));
    if (bettors.isNotEmpty) {
      final top = bettors.first;
      final extra =
          top.streetBet - (bettors.length > 1 ? bettors[1].streetBet : 0);
      if (extra > 0) {
        top
          ..stack += extra
          ..handBet -= extra;
        events.add(
          TableEvent(
            TableEventType.uncalledReturned,
            seat: top.index,
            amount: extra,
          ),
        );
      }
    }
    for (final s in occupied) {
      s.streetBet = 0;
    }
  }

  void _reveal(List<TableEvent> events) {
    final first = _lastAggressor >= 0 && seats[_lastAggressor]!.live
        ? (_lastAggressor - 1 + seats.length) % seats.length
        : button;
    for (final s in _clockwiseFrom(first)) {
      if (s.revealed) continue;
      s.revealed = true;
      events.add(
        TableEvent(TableEventType.cardsRevealed, seat: s.index, cards: s.hole),
      );
    }
  }

  void _payPots(List<TableEvent> events, {required bool showdown}) {
    final ranks = <int, HandRank>{
      if (showdown)
        for (final s in _live)
          s.index: HandEvaluator.evaluate([...s.hole, ...board]),
    };
    final paid = <PotResult>[];
    for (final pot in pots) {
      var winners = pot.eligible;
      if (showdown) {
        final best = winners.map((i) => ranks[i]!.score).reduce(max);
        winners = winners.where((i) => ranks[i]!.score == best).toList();
      }
      // Odd chips go one each to the winners closest to the button's left.
      final ordered = [
        for (final s in _clockwiseFrom(button))
          if (winners.contains(s.index)) s,
      ];
      final share = pot.amount ~/ ordered.length;
      var odd = pot.amount % ordered.length;
      final rank = ranks[ordered.first.index];
      final shares = <PotWinner>[];
      for (final s in ordered) {
        final amount = share + (odd > 0 ? 1 : 0);
        if (odd > 0) odd--;
        s.stack += amount;
        shares.add(PotWinner(s.index, amount));
        events.add(
          TableEvent(
            TableEventType.potAwarded,
            seat: s.index,
            amount: amount,
            text: rank?.description ?? '',
          ),
        );
      }
      paid.add(
        PotResult(
          amount: pot.amount,
          winners: shares,
          description: rank?.description ?? '',
          best: rank?.best ?? const [],
        ),
      );
    }
    results = paid;
    toAct = -1;
    phase = HandPhase.complete;
    events.add(const TableEvent(TableEventType.handEnded));
  }
}
