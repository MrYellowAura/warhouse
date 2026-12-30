import 'dart:async';
import 'dart:math';

import '../core/table_view.dart';
import '../core/truce/seal.dart';
import '../core/truce/truce.dart';
import '../core/truce/truce_config.dart';
import '../core/truce/truce_view.dart';
import 'game_host.dart';

/// Runs a match of The Truce. It passes locks, openings and messages around
/// and keeps time, but it never knows a card before all of them are locked.
class TruceHost implements GameHost {
  TruceHost(this.config, {this.pace = 1, int Function()? clock})
    : _clock = clock ?? _monotonicClock();

  static int Function() _monotonicClock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  /// How long the match waits for somebody who lost the connection.
  static const grace = Duration(seconds: 60);

  /// Time to see the cards turned, in milliseconds.
  static const revealTime = 7500;

  /// Apps lock a card by themselves when the time is up. Whoever is still
  /// missing this much later, or does not open a locked card, is out.
  static const _late = 6000;
  static const _openTime = 15000;

  /// A War Council goes on until fewer than this are left.
  static const _smallestCouncil = 3;

  final TruceConfig config;

  /// Multiplies the time to look at the cards. Zero for tests.
  final double pace;
  final int Function() _clock;
  final String match = randomHex(16);

  final List<_Seat> _seats = [];
  final List<TruceRound> _history = [];
  // Synchronous, so a listener sees exactly the state that led to it.
  final _changes = StreamController<void>.broadcast(sync: true);

  TrucePhase _phase = TrucePhase.choosing;
  int _turn = 0;
  Pairing _pairing = const Pairing([]);
  bool _started = false;
  bool _ending = false;
  bool _endedEarly = false;
  bool _disposed = false;

  Timer? _timer;
  int _endsAt = 0;

  /// What was left on the clock when the match was paused.
  int? _held;

  /// Fires after every change. Read [viewFor] for the new state.
  Stream<void> get changes => _changes.stream;

  @override
  bool get gameOver => _phase == TrucePhase.over;

  @override
  bool get hasRoom => !_started && _seats.length < config.maxSeats;

  bool get _paused =>
      _started && !gameOver && _seats.any((s) => !s.left && !s.connected);

  List<int> get _active => [
    for (final (i, s) in _seats.indexed)
      if (!s.left) i,
  ];

  int _seatOf(String id) => _seats.indexWhere((s) => s.info.id == id);

  @override
  int addPlayer(PlayerInfo info) {
    if (!hasRoom || _seatOf(info.id) >= 0) return -1;
    _seats.add(_Seat(info));
    return _seats.length - 1;
  }

  @override
  void removePlayer(String id) {
    final seat = _seatOf(id);
    if (seat < 0 || _disposed) return;
    if (!_started) {
      _seats.removeAt(seat);
      return;
    }
    _seats[seat].connected = false;
    _drop([seat]);
  }

  @override
  void setConnected(String id, bool value) {
    final seat = _seatOf(id);
    if (seat < 0 || _seats[seat].connected == value) return;
    _seats[seat]
      ..connected = value
      ..awayUntil = _clock() + grace.inMilliseconds;
    _checkPause();
    _emit();
  }

  @override
  void start() {
    if (_started || _disposed) return;
    if (_seats.length < config.minPlayers) {
      throw StateError('Not enough players');
    }
    _started = true;
    _deal();
    _checkPause();
    _emit();
  }

  // Moves ---------------------------------------------------------------------
  // [turn] is the choice a move belongs to, see [TruceView.turn].

  /// The seat of [id] if it may do something in [phase] now, or null.
  _Seat? _mover(String id, int turn, TrucePhase phase) {
    final seat = _seatOf(id);
    final ready =
        seat >= 0 &&
        _started &&
        !_disposed &&
        _phase == phase &&
        _turn == turn &&
        !_seats[seat].left;
    return ready ? _seats[seat] : null;
  }

  /// One message for this round's opponent, before the card is locked.
  bool say(String id, String text, {required int turn}) {
    final seat = _mover(id, turn, TrucePhase.choosing);
    final message = TruceView.cleanMessage(text);
    if (seat == null || _paused || message == null) return false;
    if (seat.said != null || seat.lock != null) return false;
    if (_pairing.rest == _seats.indexOf(seat)) return false;
    seat.said = message;
    _emit();
    return true;
  }

  /// Locks a card. While nobody can have seen a card yet this may be done
  /// again: an app that was closed has lost the secrets of its first lock.
  bool lock(String id, TruceLock lock, {required int turn}) {
    final seat = _mover(id, turn, TrucePhase.choosing);
    if (seat == null || _paused) return false;
    if ((lock.roll != null) != config.random) return false;
    seat.lock = lock;
    if (_active.every((s) => _seats[s].lock != null)) {
      _phase = TrucePhase.opening;
      _waitForOpenings();
    }
    _emit();
    return true;
  }

  /// Shows what is behind the lock. Whoever shows something else is out.
  bool open(String id, TruceOpening opening, {required int turn}) {
    final seat = _mover(id, turn, TrucePhase.opening);
    if (seat == null || seat.opening != null) return false;
    final index = _seats.indexOf(seat);
    final fits =
        opening.lockFor(match, _history.length + 1, id) == seat.lock &&
        (opening.choice == null) == (_pairing.rest == index);
    if (!fits) {
      _drop([index]);
      return false;
    }
    seat.opening = opening;
    if (_active.every((s) => _seats[s].opening != null)) _settle();
    _emit();
    return true;
  }

  /// Ends the pause for looking at the cards.
  void goOn() {
    if (_phase == TrucePhase.revealed && !_paused && !_disposed) _afterReveal();
  }

  // Course of the match -------------------------------------------------------

  void _deal() {
    _turn++;
    for (final s in _seats) {
      s
        ..lock = null
        ..opening = null
        ..said = null;
    }
    _pairing = pairUp(_active, _history);
    _phase = TrucePhase.choosing;
    _timer?.cancel();
    if (config.turnSeconds > 0) _waitForCards(config.turnSeconds * 1000);
  }

  void _waitForCards(int ms) {
    _wait(ms + _late, () {
      _drop([
        for (final s in _active)
          if (_seats[s].lock == null) s,
      ]);
    });
  }

  void _waitForOpenings() => _wait(_openTime, () {
    _drop([
      for (final s in _active)
        if (_seats[s].opening == null) s,
    ]);
  });

  void _settle() {
    _history.add(
      TruceRound(
        _pairing,
        [for (final s in _seats) s.opening?.choice],
        [for (final s in _seats) s.said],
      ),
    );
    _ending = config.random
        ? endsByChance(match, _history.length, [
            for (final s in _seats) ?s.opening?.roll,
          ])
        : _history.length >= config.rounds;
    _phase = TrucePhase.revealed;
    _wait((revealTime * pace).round(), _afterReveal);
    // Somebody may have gone right after opening a card.
    _held = null;
    _checkPause();
  }

  void _afterReveal() {
    _ending ? _finish() : _deal();
    _emit();
  }

  void _finish() {
    _phase = TrucePhase.over;
    _timer?.cancel();
  }

  /// Goes on without these players. A round that was not finished is dealt
  /// again, and nobody learns what was locked in it.
  void _drop(List<int> seats) {
    if (gameOver || _disposed || seats.isEmpty) return _emit();
    // The last cards are on the table: running away changes nothing.
    if (_phase == TrucePhase.revealed && _ending) _finish();
    for (final s in seats) {
      _seats[s].left = true;
    }
    if (!gameOver) {
      if (_active.length < (config.council ? _smallestCouncil : 2)) {
        _endedEarly = true;
        _finish();
      } else {
        if (_phase != TrucePhase.revealed) {
          _held = null;
          _deal();
        }
        _checkPause();
      }
    }
    _emit();
  }

  /// Stops the clock while somebody is away, and starts it again.
  void _checkPause() {
    if (_paused) {
      if (_held != null) return;
      _held = max(0, _endsAt - _clock());
      _timer?.cancel();
    } else if (_held case final left?) {
      _held = null;
      if (gameOver) return;
      switch (_phase) {
        case TrucePhase.choosing:
          if (config.turnSeconds > 0) {
            _waitForCards(max(left - _late, 10000));
          }
        case TrucePhase.opening:
          _waitForOpenings();
        case TrucePhase.revealed:
          _wait((max(left, 1500) * pace).round(), _afterReveal);
        case TrucePhase.over:
          break;
      }
    }
  }

  void _wait(int ms, void Function() action) {
    _timer?.cancel();
    _endsAt = _clock() + ms;
    _timer = Timer(Duration(milliseconds: ms), action);
  }

  // Views ---------------------------------------------------------------------

  /// What the player [id] may see. Messages stay between the two they were
  /// meant for until the match is over.
  TruceView viewFor(String id) {
    final hero = _seatOf(id);
    bool mayRead(int seat, Pairing pairing) =>
        gameOver || seat == hero || pairing.opponentOf(hero) == seat;
    final now = _clock();
    final away = [
      for (final s in _seats)
        if (!s.left && !s.connected) max(0, s.awayUntil - now),
    ];
    final clockRuns =
        _phase == TrucePhase.choosing && config.turnSeconds > 0 && _started;
    return TruceView(
      match: match,
      config: config,
      phase: _phase,
      turn: _turn,
      hero: hero,
      seats: [
        for (final (i, s) in _seats.indexed)
          TruceSeat(
            player: s.info,
            connected: s.connected,
            hasLeft: s.left,
            isLocked: s.lock != null,
            hasOpened: s.opening != null,
            said: mayRead(i, _pairing) ? s.said : null,
          ),
      ],
      history: [
        for (final r in _history)
          TruceRound(r.pairing, r.choices, [
            for (final (i, text) in r.said.indexed)
              mayRead(i, r.pairing) ? text : null,
          ]),
      ],
      locks: _phase == TrucePhase.opening
          ? [for (final s in _seats) s.left ? null : s.lock]
          : const [],
      openings: _phase == TrucePhase.revealed
          ? [for (final s in _seats) s.opening]
          : const [],
      endedEarly: _endedEarly,
      leftMs: clockRuns ? max(1, (_held ?? _endsAt - now) - _late) : 0,
      pausedMs: _paused ? away.reduce(max) : null,
    );
  }

  @override
  Map<String, Object?> viewJsonFor(String id) => viewFor(id).toJson();

  @override
  StreamSubscription<void> watch(
    void Function(List<Object?> events) onChange,
  ) => changes.listen((_) => onChange(const []));

  void _emit() {
    if (!_disposed) _changes.add(null);
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    // Later, because this may be called by somebody listening to a change.
    scheduleMicrotask(_changes.close);
  }
}

class _Seat {
  _Seat(this.info);

  final PlayerInfo info;
  bool connected = true;
  bool left = false;
  int awayUntil = 0;

  TruceLock? lock;
  TruceOpening? opening;
  String? said;
}
