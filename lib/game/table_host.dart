import 'dart:async';
import 'dart:math';

import '../core/actions.dart';
import '../core/bots/bot_brain.dart';
import '../core/bots/bot_profile.dart';
import '../core/cards.dart';
import '../core/game_config.dart';
import '../core/hand_evaluator.dart';
import '../core/poker_table.dart';
import '../core/table_event.dart';
import '../core/table_view.dart';
import 'game_host.dart';

/// How long the table waits between steps, so people can follow the action.
class Pacing {
  const Pacing({
    required this.beforeFirstHand,
    required this.deal,
    required this.thinkMin,
    required this.thinkMax,
    required this.nextStreet,
    required this.runoutStreet,
    required this.afterFold,
    required this.afterShowdown,
  });

  factory Pacing.forSpeed(GameSpeed speed) => _normal.scaled(switch (speed) {
    GameSpeed.relaxed => 1.4,
    GameSpeed.normal => 1.0,
    GameSpeed.fast => 0.55,
  });

  static const _normal = Pacing(
    beforeFirstHand: Duration(milliseconds: 900),
    deal: Duration(milliseconds: 1100),
    thinkMin: Duration(milliseconds: 700),
    thinkMax: Duration(milliseconds: 2400),
    nextStreet: Duration(milliseconds: 900),
    runoutStreet: Duration(milliseconds: 1700),
    afterFold: Duration(milliseconds: 2600),
    afterShowdown: Duration(milliseconds: 5600),
  );

  /// No waiting at all, for tests and simulations.
  static const instant = Pacing(
    beforeFirstHand: Duration.zero,
    deal: Duration.zero,
    thinkMin: Duration.zero,
    thinkMax: Duration.zero,
    nextStreet: Duration.zero,
    runoutStreet: Duration.zero,
    afterFold: Duration.zero,
    afterShowdown: Duration.zero,
  );

  final Duration beforeFirstHand;

  /// How long the cards take to reach everybody. No bot starts to think about
  /// a hand it has not been dealt yet.
  final Duration deal;

  /// Range of a bot's thinking time.
  final Duration thinkMin;
  final Duration thinkMax;

  /// From the last action of a street to the next card.
  final Duration nextStreet;

  /// The same when everybody is all-in.
  final Duration runoutStreet;

  /// From the end of a hand to the next deal.
  final Duration afterFold;
  final Duration afterShowdown;

  Pacing scaled(double f) => Pacing(
    beforeFirstHand: beforeFirstHand * f,
    deal: deal * f,
    thinkMin: thinkMin * f,
    thinkMax: thinkMax * f,
    nextStreet: nextStreet * f,
    runoutStreet: runoutStreet * f,
    afterFold: afterFold * f,
    afterShowdown: afterShowdown * f,
  );
}

class _Player {
  _Player(this.info, [this.brain]);

  final PlayerInfo info;

  /// Null for people.
  final BotBrain? brain;

  bool connected = true;

  /// Has left. The seat is freed as soon as the current hand allows.
  bool leaving = false;

  /// Asked to sit out, or timed out repeatedly.
  bool away = false;

  /// Turns missed in a row.
  int missedTurns = 0;
}

/// Runs a game: owns the [PokerTable], the clock, the bots and the pacing.
/// Knows nothing about networks or screens.
///
/// There is always at most one pending step (a bot decision, a turn clock, the
/// next street, the next hand), held in [_step] and driven by [_timer].
class TableHost implements GameHost {
  TableHost(
    this.config, {
    Random? random,
    Pacing? pacing,
    int Function()? clock,
  }) : _random = random ?? Random.secure(),
       _pacing = pacing ?? Pacing.forSpeed(config.speed),
       _clock = clock ?? _monotonicClock() {
    _table = PokerTable(config, random: _random);
  }

  /// A single player game as [toJson] left it, with [me] back in their seat.
  /// Goes on after [start]. Throws if [j] is malformed or somebody else's game.
  ///
  /// Whoever was to act gets a full clock, and the bots have forgotten how
  /// everybody plays.
  TableHost.fromJson(
    Map<String, Object?> j, {
    required PlayerInfo me,
    Random? random,
    Pacing? pacing,
    int Function()? clock,
  }) : this._restored(
         GameConfig.fromJson((j['config']! as Map).cast()),
         j,
         me,
         random ?? Random.secure(),
         pacing,
         clock,
       );

  TableHost._restored(
    this.config,
    Map<String, Object?> j,
    PlayerInfo me,
    this._random,
    Pacing? pacing,
    int Function()? clock,
  ) : _pacing = pacing ?? Pacing.forSpeed(config.speed),
      _clock = clock ?? _monotonicClock() {
    _table = PokerTable.fromJson(
      config,
      (j['table']! as Map).cast(),
      random: _random,
    );
    if (_table.seatOf(me.id) == null) {
      throw FormatException('Not a game of ${me.id}');
    }
    for (final seat in _table.occupied) {
      final id = seat.playerId;
      _players[id] = id == me.id ? _Player(me) : _bot(BotProfile.byId(id)!);
    }
    _players[me.id]!.away = j['away']! as bool;
    for (final s in j['standings']! as List) {
      final [place as int, id as String] = s as List;
      _standings.add(Standing(place, _players[id]!.info));
    }
  }

  /// How long a disconnected player's turn is held for them.
  static const disconnectGrace = Duration(seconds: 12);

  /// The least a player gets to act after reconnecting during their turn.
  static const _returnGrace = Duration(seconds: 5);

  static const _missedTurnsBeforeAway = 2;

  static int Function() _monotonicClock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  final GameConfig config;
  final Random _random;
  final Pacing _pacing;
  final int Function() _clock;
  late final PokerTable _table;

  final Map<String, _Player> _players = {};
  final List<Standing> _standings = [];

  // Synchronous, so a listener sees exactly the state the events led to.
  final _changes = StreamController<List<TableEvent>>.broadcast(sync: true);

  Timer? _timer;
  void Function()? _step;
  int _stepStartedAt = 0;
  Duration _stepWait = Duration.zero;

  int _seq = 0;

  /// [_seq] when the current turn began. Input based on older views is stale.
  int _turnSeq = 0;

  /// [_clock] when the current turn began, moved on by any time spent paused.
  int _turnStartedAt = 0;

  /// When the current hand was dealt.
  int _dealtAt = 0;
  int _pausedAt = 0;

  bool _started = false;
  bool _paused = false;
  bool _gameOver = false;
  bool _disposed = false;

  /// Fires after every change with what happened, possibly nothing notable.
  /// Read [viewFor] for the new state.
  Stream<List<TableEvent>> get changes => _changes.stream;

  @override
  StreamSubscription<void> watch(
    void Function(List<Object?> events) onChange,
  ) => changes.listen(
    (events) => onChange([for (final e in events) e.toJson()]),
  );

  @override
  Map<String, Object?> viewJsonFor(String id) => viewFor(id).toJson();

  bool get started => _started;
  @override
  bool get gameOver => _gameOver;
  bool get paused => _paused;

  /// Whether a new player could take a seat now.
  @override
  bool get hasRoom =>
      _table.seats.contains(null) &&
      !(_started && config.format == GameFormat.tournament);

  Iterable<PlayerInfo> get players =>
      _players.values.where((p) => !p.leaving).map((p) => p.info);

  // Seats -------------------------------------------------------------------

  /// Seats a person and returns the seat index, or -1 when there is no room.
  /// Someone joining mid-hand is dealt in from the next one.
  @override
  int addPlayer(PlayerInfo info, {int? seat}) => _add(_Player(info), seat);

  int addBot(BotProfile bot) => _add(_bot(bot), null);

  _Player _bot(BotProfile bot) => _Player(
    PlayerInfo(id: bot.id, name: bot.name, avatar: bot.id, isBot: true),
    BotBrain(bot, _random),
  );

  int _add(_Player player, int? wanted) {
    if (!hasRoom || _disposed || _players.containsKey(player.info.id)) {
      return -1;
    }
    final seats = _table.seats;
    final wantedIsFree =
        wanted != null &&
        wanted >= 0 &&
        wanted < seats.length &&
        seats[wanted] == null;
    final seat = wantedIsFree ? wanted : seats.indexOf(null);
    _table.sit(seat, player.info.id, config.startingStack);
    _players[player.info.id] = player;
    _emit([
      TableEvent(
        TableEventType.playerJoined,
        seat: seat,
        text: player.info.name,
      ),
    ]);
    _wakeIfWaiting();
    return seat;
  }

  /// Takes a player out for good. During a hand they fold when their turn
  /// comes, and the seat is freed once the hand is over.
  @override
  void removePlayer(String id) {
    final player = _players[id];
    final seat = _table.seatOf(id);
    if (player == null || player.leaving || seat == null || _disposed) return;
    player
      ..leaving = true
      ..connected = false;
    final events = <TableEvent>[];
    if (!_table.handInProgress || !seat.inHand) _release(player, events);
    _checkGameOver(events);
    _emit(events);
    if (_isTurnOf(id)) _planNext();
    _wakeIfWaiting();
  }

  void _release(_Player player, List<TableEvent> events) {
    final seat = _table.seatOf(player.info.id)!;
    events.add(
      TableEvent(
        TableEventType.playerLeft,
        seat: seat.index,
        text: player.info.name,
      ),
    );
    if (_started && _isTournament && seat.stack > 0) {
      _place([seat], events, announce: false);
    }
    _table.stand(seat.index);
    _players.remove(player.info.id);
  }

  /// Marks a remote player as connected or not. Their turns are held for
  /// [disconnectGrace], then checked or folded.
  @override
  void setConnected(String id, bool value) {
    final player = _players[id];
    if (player == null || player.leaving || player.connected == value) return;
    player.connected = value;
    if (value) player.missedTurns = 0;
    if (_isTurnOf(id)) _planNext();
    _emit(const []);
    _wakeIfWaiting();
  }

  /// In cash games the player is not dealt in while sitting out. In
  /// tournaments they are, but check or fold immediately.
  void setSittingOut(String id, bool value) {
    final player = _players[id];
    if (player == null || player.leaving || player.away == value) return;
    player
      ..away = value
      ..missedTurns = 0;
    if (!_table.handInProgress) _syncSittingOut();
    if (_isTurnOf(id) && _isTournament) _planNext();
    _emit(const []);
    _wakeIfWaiting();
  }

  void rebuy(String id) {
    final player = _players[id];
    final seat = _table.seatOf(id);
    if (player == null || seat == null || _gameOver) return;
    if (!config.rebuysEnabled || seat.stack > 0) return;
    if (_table.handInProgress && seat.inHand) return;
    seat.stack = config.startingStack;
    player.away = false;
    if (!_table.handInProgress) _syncSittingOut();
    _emit([
      TableEvent(
        TableEventType.playerRebought,
        seat: seat.index,
        amount: seat.stack,
      ),
    ]);
    _wakeIfWaiting();
  }

  void emote(String id, String emote) {
    final seat = _table.seatOf(id);
    if (seat == null || _players[id]!.leaving) return;
    _emit([TableEvent(TableEventType.emote, seat: seat.index, text: emote)]);
  }

  // Flow --------------------------------------------------------------------

  @override
  void start() {
    if (_started || _disposed) return;
    _started = true;
    // A game that goes on may do so in the middle of somebody's turn.
    _turnStartedAt = _clock();
    _planNext();
  }

  void setPaused(bool value) {
    if (_paused == value || _gameOver || _disposed) return;
    if (value) {
      _stepWait = _remaining;
      _timer?.cancel();
      _timer = null;
      _paused = true;
      _pausedAt = _clock();
    } else {
      _paused = false;
      _turnStartedAt += _clock() - _pausedAt;
      _resumeStep();
    }
    _emit(const []);
  }

  /// Plays [action] for [id]. Returns false, changing nothing, when it is not
  /// their turn, the action is illegal, or [seq] (the view it was based on)
  /// predates the current turn.
  bool act(String id, PlayerAction action, {int? seq}) {
    if (!_isTurnOf(id) || _paused || _disposed) return false;
    if (seq != null && seq < _turnSeq) return false;
    final List<TableEvent> events;
    try {
      events = _table.act(_table.toAct, action);
    } on IllegalActionException {
      // Send a fresh view so the player's controls recover.
      _emit(const []);
      return false;
    }
    _players[id]!.missedTurns = 0;
    _afterStep(events);
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _step = null;
    // Later, because this may be called by somebody listening to a change.
    scheduleMicrotask(_changes.close);
  }

  bool get _isTournament => config.format == GameFormat.tournament;

  bool _isTurnOf(String id) =>
      _table.phase == HandPhase.betting &&
      _table.seats[_table.toAct]!.playerId == id;

  void _emit(List<TableEvent> events) {
    if (_disposed) return;
    _seq++;
    if (events.isNotEmpty) {
      for (final p in _players.values) {
        p.brain?.observe(events, (i) => _table.seats[i]?.playerId);
      }
    }
    _changes.add(events);
  }

  /// Emits [events] and plans what follows, after the rules moved on.
  void _afterStep(List<TableEvent> events) {
    if (_table.phase == HandPhase.complete) _finishHand(events);
    _turnSeq = _seq + 1;
    _turnStartedAt = _paused ? _pausedAt : _clock();
    _planNext();
    _emit(events);
  }

  Duration get _remaining {
    if (_timer == null) return _stepWait;
    final left = _stepWait - Duration(milliseconds: _clock() - _stepStartedAt);
    return left.isNegative ? Duration.zero : left;
  }

  /// Works out the next step and starts waiting for it.
  void _planNext() {
    _timer?.cancel();
    _timer = null;
    _step = null;
    _stepWait = Duration.zero;
    if (!_started || _gameOver || _disposed) return;
    final next = _nextStep();
    if (next == null) return;
    _stepWait = next.$1;
    _step = next.$2;
    _resumeStep();
  }

  void _resumeStep() {
    if (_paused || _step == null) return;
    _stepStartedAt = _clock();
    _timer = Timer(_stepWait, () {
      final step = _step;
      _timer = null;
      _step = null;
      step?.call();
    });
  }

  /// Deals again if the table was idle for lack of players.
  void _wakeIfWaiting() {
    if (_step == null && !_table.handInProgress) _planNext();
  }

  (Duration, void Function())? _nextStep() {
    switch (_table.phase) {
      case HandPhase.idle || HandPhase.complete:
        if (!_shouldDeal) return null;
        final wait = _table.handNumber == 0
            ? _pacing.beforeFirstHand
            : _table.results.any((r) => r.description.isNotEmpty)
            ? _pacing.afterShowdown
            : _pacing.afterFold;
        return (wait, _startHand);

      case HandPhase.awaitingAdvance:
        final wait = _table.isRunout
            ? _pacing.runoutStreet
            : _pacing.nextStreet * _hurry;
        return (wait, () => _afterStep(_table.advance()));

      case HandPhase.betting:
        final player = _players[_table.seats[_table.toAct]!.playerId]!;
        if (player.brain != null) return (_thinkingTime(), _botAct);
        if (player.leaving || (player.away && _isTournament)) {
          return (Duration.zero, _autoAct);
        }
        if (config.turnSeconds == 0) {
          return player.connected ? null : (disconnectGrace, _autoAct);
        }
        return (_turnTimeLeft(connected: player.connected), _autoAct);
    }
  }

  /// Dropping out shortens a turn to [disconnectGrace] at most. Coming back
  /// gives what is left of the clock or a short grace, but never more than a
  /// fixed total, so that nobody can hold up the table by reconnecting.
  Duration _turnTimeLeft({required bool connected}) {
    final used = Duration(
      milliseconds: (_paused ? _pausedAt : _clock()) - _turnStartedAt,
    );
    final clock = Duration(seconds: config.turnSeconds);
    var left = clock - used;
    if (!connected) {
      if (left > disconnectGrace) left = disconnectGrace;
    } else if (left < _returnGrace && used > Duration.zero) {
      final hardLimit = clock + disconnectGrace - used;
      left = hardLimit < _returnGrace ? hardLimit : _returnGrace;
    }
    return left.isNegative ? Duration.zero : left;
  }

  /// Things speed up once no person has a stake in the hand.
  double get _hurry {
    final people = _players.values.where((p) => p.brain == null);
    final watching =
        people.isNotEmpty &&
        !people.any((p) => _table.seatOf(p.info.id)?.live ?? false);
    return watching ? 0.4 : 1;
  }

  Duration _thinkingTime() {
    final span = _pacing.thinkMax - _pacing.thinkMin;
    // Squaring favours quick decisions, with the odd long one.
    final r = _random.nextDouble();
    final thinking = (_pacing.thinkMin + span * (r * r)) * _hurry;
    final dealing = _pacing.deal - Duration(milliseconds: _clock() - _dealtAt);
    return dealing.isNegative ? thinking : dealing + thinking;
  }

  void _botAct() {
    final seat = _table.toAct;
    final id = _table.seats[seat]!.playerId;
    final action = _players[id]!.brain!.decide(viewFor(id));
    _afterStep(_table.act(seat, action));
  }

  /// Checks if possible, otherwise folds, for somebody who did not act. A
  /// player who left always folds.
  void _autoAct() {
    final seat = _table.toAct;
    final player = _players[_table.seats[seat]!.playerId]!;
    if (++player.missedTurns >= _missedTurnsBeforeAway) player.away = true;
    final checks = !player.leaving && _table.legalActions!.canCheck;
    _afterStep(
      _table.act(seat, checks ? PlayerAction.check : PlayerAction.fold),
    );
  }

  // Between hands -----------------------------------------------------------

  void _syncSittingOut() {
    for (final seat in _table.occupied) {
      final p = _players[seat.playerId]!;
      seat.sittingOut = !_isTournament && (p.away || !p.connected);
    }
  }

  /// Bots wait for people: when everybody who could come back to a cash table
  /// is sitting out, disconnected or broke, nothing is dealt.
  bool get _shouldDeal {
    final ready = _table.occupied.where(_canPlayNext).toList();
    if (ready.length < 2) return false;
    if (_isTournament) return true;
    bool isPerson(TableSeat s) => _players[s.playerId]!.brain == null;
    final couldReturn = _table.occupied.any(
      (s) => isPerson(s) && (s.stack > 0 || config.rebuysEnabled),
    );
    return !couldReturn || ready.any(isPerson);
  }

  bool _canPlayNext(TableSeat seat) {
    final p = _players[seat.playerId]!;
    if (p.leaving) return false;
    if (seat.stack == 0) return p.brain != null && config.rebuysEnabled;
    return _isTournament || (!p.away && p.connected);
  }

  void _startHand() {
    // Somebody may have left or sat out since this was scheduled.
    if (!_shouldDeal) return;
    final events = <TableEvent>[];
    for (final seat in _table.occupied.toList()) {
      if (_players[seat.playerId]!.brain != null &&
          seat.stack == 0 &&
          config.rebuysEnabled) {
        seat.stack = config.startingStack;
        events.add(
          TableEvent(
            TableEventType.playerRebought,
            seat: seat.index,
            amount: seat.stack,
          ),
        );
      }
    }
    _syncSittingOut();
    events.addAll(_table.startHand());
    _dealtAt = _clock();
    _afterStep(events);
  }

  void _finishHand(List<TableEvent> events) {
    final broke = [
      for (final s in _table.occupied)
        if (s.inHand && s.stack == 0) s,
    ];
    if (_isTournament) {
      // Out in the same hand: whoever started it with more chips places higher.
      broke.sort((a, b) => a.stackAtStart.compareTo(b.stackAtStart));
      _place(broke, events, announce: true);
    } else {
      for (final s in broke) {
        events.add(TableEvent(TableEventType.playerBusted, seat: s.index));
      }
    }
    for (final p in _players.values.where((p) => p.leaving).toList()) {
      _release(p, events);
    }
    _checkGameOver(events);
  }

  /// Records tournament finishes for [out], worst first.
  void _place(
    List<TableSeat> out,
    List<TableEvent> events, {
    required bool announce,
  }) {
    var place =
        _table.occupied.where((s) => s.stack > 0 && !out.contains(s)).length +
        out.length;
    for (final s in out) {
      _standings.insert(0, Standing(place, _players[s.playerId]!.info));
      if (announce) {
        events.add(
          TableEvent(TableEventType.playerBusted, seat: s.index, amount: place),
        );
      }
      place--;
    }
  }

  void _checkGameOver(List<TableEvent> events) {
    if (!_started || _gameOver || _table.handInProgress) return;
    if (config.rebuysEnabled) return;
    final alive = _table.occupied.where((s) => s.stack > 0).toList();
    if (alive.length > 1) return;
    // A cash table without rebuys can still be joined by somebody new.
    if (!_isTournament && _players.length < 2) return;
    _gameOver = true;
    _timer?.cancel();
    _timer = null;
    _step = null;
    if (_isTournament) {
      if (alive.isNotEmpty) {
        _standings.insert(0, Standing(1, _players[alive.first.playerId]!.info));
      }
    } else {
      final ranked = _table.occupied.toList()
        ..sort((a, b) => b.stack.compareTo(a.stack));
      for (final (i, s) in ranked.indexed) {
        _standings.add(Standing(i + 1, _players[s.playerId]!.info));
      }
    }
    events.add(
      TableEvent(
        TableEventType.gameOver,
        seat: alive.isEmpty ? -1 : alive.first.index,
      ),
    );
  }

  /// A game of one person, [playerId], against bots, to be continued later. It
  /// knows every card, so it is for this device only.
  Map<String, Object?> toJson(String playerId) => {
    'config': config.toJson(),
    'table': _table.toJson(),
    'away': _players[playerId]!.away,
    'standings': [
      for (final s in _standings) [s.place, s.player.id],
    ],
  };

  // Views -------------------------------------------------------------------

  /// What the clock of the player to act shows, in milliseconds. All zero when
  /// there is no time limit.
  ///
  /// Bots always act long before their time is up, but their clock runs like
  /// everybody else's.
  ({int left, int total}) _turnClock() {
    const none = (left: 0, total: 0);
    if (_table.phase != HandPhase.betting) return none;
    final total = config.turnSeconds * 1000;
    if (_step == _botAct && total > 0) {
      final used = (_paused ? _pausedAt : _clock()) - _turnStartedAt;
      return (left: (total - used).clamp(1, total), total: total);
    }
    if (_step != _autoAct || _stepWait == Duration.zero) return none;
    final left = _remaining.inMilliseconds;
    // Coming back at the last moment earns a few seconds on top.
    return (left: left, total: max(total, left));
  }

  /// The table as [id] may see it. Null, or somebody without a seat, sees only
  /// what is public.
  TableView viewFor(String? id) {
    final t = _table;
    final hero = id == null ? null : t.seatOf(id);
    final complete = t.phase == HandPhase.complete;
    final won = <int, int>{};
    for (final r in t.results) {
      for (final w in r.winners) {
        won[w.seat] = (won[w.seat] ?? 0) + w.amount;
      }
    }
    final (left: turnLeft, total: turnTotal) = _turnClock();

    String handOf(TableSeat s) =>
        HandEvaluator.evaluate([...s.hole, ...t.board]).description;

    return TableView(
      config: config,
      seq: _seq,
      handNumber: t.handNumber,
      phase: t.phase,
      street: t.street,
      board: List<PlayingCard>.unmodifiable(t.board),
      pots: [for (final p in t.collectedPots) p.amount],
      potTotal: t.potTotal,
      button: t.button,
      smallBlindSeat: t.smallBlindSeat,
      bigBlindSeat: t.bigBlindSeat,
      toAct: t.toAct,
      turnMillisLeft: turnLeft,
      turnMillisTotal: turnTotal,
      legal: hero != null && t.toAct == hero.index ? t.legalActions : null,
      smallBlind: t.smallBlind,
      bigBlind: t.bigBlind,
      ante: t.ante,
      level: t.level,
      handsToNextLevel: config.handsPerLevel == 0
          ? 0
          : config.handsPerLevel -
                (max(0, t.handNumber - 1) % config.handsPerLevel),
      heroSeat: hero?.index ?? -1,
      heroHand: hero != null && hero.live && hero.hole.length == 2
          ? handOf(hero)
          : '',
      results: t.results,
      paused: _paused,
      gameOver: _gameOver,
      standings: List.unmodifiable(_standings),
      seats: [
        for (final s in t.seats)
          if (s == null)
            null
          else
            _seatView(
              s,
              _players[s.playerId]!,
              showCards: s == hero || s.revealed,
              handLabel: complete && s.revealed && s.live ? handOf(s) : '',
              won: complete ? won[s.index] ?? 0 : 0,
            ),
      ],
    );
  }

  SeatView _seatView(
    TableSeat s,
    _Player p, {
    required bool showCards,
    required String handLabel,
    required int won,
  }) => SeatView(
    index: s.index,
    player: p.info,
    stack: s.stack,
    bet: s.streetBet,
    inHand: s.inHand,
    folded: s.folded,
    allIn: s.allIn && _table.phase != HandPhase.complete,
    sittingOut: p.away || s.sittingOut,
    connected: p.connected,
    cards: showCards && s.hole.isNotEmpty ? s.hole : null,
    lastAction: s.lastAction,
    lastActionAmount: s.lastActionAmount,
    lastActionWasBet: s.lastActionWasBet,
    handLabel: handLabel,
    won: won,
  );
}
