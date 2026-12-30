import 'dart:async';
import 'dart:math';

import '../core/blackjack/duel.dart';
import '../core/blackjack/duel_config.dart';
import '../core/blackjack/duel_view.dart';
import '../core/table_view.dart';
import 'game_host.dart';

/// A reaction, on its way to both players.
typedef DuelEmote = ({int seat, String id});

/// Runs a blackjack duel: owns the [BlackjackDuel], the clocks and the pacing.
///
/// Both players decide at the same time, so each has a clock of their own.
/// What nobody decides, the dealer's cards and the next round, waits in
/// [_step].
class DuelHost implements GameHost {
  DuelHost(this.config, {Random? random, this.pace = 1, int Function()? clock})
    : duel = BlackjackDuel(config, random: random),
      _clock = clock ?? _monotonicClock();

  static int Function() _monotonicClock() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  /// How long a disconnected player's decision waits when there is no clock.
  static const disconnectGrace = Duration(seconds: 12);

  // How long people need to see what happened, in milliseconds.
  static const dealTime = 1900;
  static const _revealTime = 900;
  static const _drawTime = 750;
  static const _resultTime = 4200;

  final DuelConfig config;

  /// Multiplies every wait. Zero for tests.
  final double pace;
  final BlackjackDuel duel;
  final int Function() _clock;

  final List<_Player> _players = [];
  // Synchronous, so a listener sees exactly the state that led to it.
  final _changes = StreamController<List<DuelEmote>>.broadcast(sync: true);

  Timer? _step;
  bool _started = false;
  bool _forfeit = false;
  bool _disposed = false;

  /// Fires after every change. Read [viewFor] for the new state.
  Stream<List<DuelEmote>> get changes => _changes.stream;

  @override
  bool get gameOver => duel.phase == DuelPhase.over;

  @override
  bool get hasRoom => !_started && _players.length < BlackjackDuel.players;

  @override
  int addPlayer(PlayerInfo info) {
    if (!hasRoom || _seatOf(info.id) >= 0) return -1;
    _players.add(_Player(info));
    return _players.length - 1;
  }

  int _seatOf(String id) => _players.indexWhere((p) => p.info.id == id);

  @override
  void removePlayer(String id) {
    final seat = _seatOf(id);
    if (seat < 0 || _disposed) return;
    if (!_started) {
      _players.removeAt(seat);
      return;
    }
    _players[seat].connected = false;
    if (!gameOver) {
      duel.forfeit(seat);
      _forfeit = true;
      _stopClocks();
    }
    _emit();
  }

  @override
  void setConnected(String id, bool value) {
    final seat = _seatOf(id);
    if (seat < 0 || _players[seat].connected == value) return;
    _players[seat].connected = value;
    if (config.turnSeconds == 0) _startClock(seat);
    _emit();
  }

  @override
  void start() {
    if (_started || _disposed) return;
    if (_players.length < BlackjackDuel.players) {
      throw StateError('A duel needs two players');
    }
    _started = true;
    _go();
    _emit();
  }

  /// Bets [amount]. [turn] is the decision it answers, see [DuelSeat.turn].
  bool bet(String id, int amount, {required int turn}) =>
      _decide(id, turn, (seat) => duel.bet(seat, amount));

  bool act(String id, DuelMove move, {required int turn}) =>
      _decide(id, turn, (seat) => duel.act(seat, move));

  bool _decide(String id, int turn, bool Function(int seat) make) {
    final seat = _seatOf(id);
    if (seat < 0 || !_started || _disposed) return false;
    if (_players[seat].turn != turn) return false;
    final before = duel.phase;
    if (!make(seat)) {
      // Send a fresh view so the player's controls recover.
      _emit();
      return false;
    }
    _decided(seat, before);
    return true;
  }

  void _decided(int seat, DuelPhase before) {
    _players[seat].turn++;
    if (duel.phase != before) {
      _go(dealt: before == DuelPhase.betting);
    } else {
      _startClock(seat);
    }
    _emit();
  }

  void emote(String id, String emote) {
    final seat = _seatOf(id);
    if (seat >= 0) _emit([(seat: seat, id: emote)]);
  }

  /// Begins whatever the phase asks for. With [dealt] cards on their way,
  /// everything waits until they have arrived.
  void _go({bool dealt = false}) {
    _stopClocks();
    final extra = dealt ? dealTime : 0;
    switch (duel.phase) {
      case DuelPhase.betting || DuelPhase.playing:
        for (var seat = 0; seat < _players.length; seat++) {
          _startClock(seat, extra: extra);
        }
      case DuelPhase.dealer:
        _after(_revealTime + extra, _dealerStep);
      case DuelPhase.settled:
        _after(_resultTime, () {
          duel.next();
          _go();
          _emit();
        });
      case DuelPhase.over:
        break;
    }
  }

  void _dealerStep() {
    duel.dealerStep();
    if (duel.phase == DuelPhase.dealer) {
      _after(_drawTime, _dealerStep);
    } else {
      _go();
    }
    _emit();
  }

  void _after(int ms, void Function() action) =>
      _step = Timer(Duration(milliseconds: (ms * pace).round()), action);

  void _stopClocks() {
    _step?.cancel();
    for (final p in _players) {
      p.stopClock();
    }
  }

  void _startClock(int seat, {int extra = 0}) {
    final player = _players[seat]..stopClock();
    if (!_started || !duel.isWaitingFor(seat)) return;
    final limit = config.turnSeconds > 0
        ? Duration(seconds: config.turnSeconds)
        : player.connected
        ? null
        : disconnectGrace;
    if (limit == null) return;
    player
      ..limit = limit.inMilliseconds
      ..endsAt = _clock() + limit.inMilliseconds + (extra * pace).round()
      ..timer = Timer(
        limit + Duration(milliseconds: (extra * pace).round()),
        () => _timeUp(seat),
      );
  }

  /// Decides for a player who did not: the last bet again, or no more cards.
  void _timeUp(int seat) {
    final before = duel.phase;
    if (before == DuelPhase.betting) {
      final last = max(duel.lastBets[seat], DuelConfig.minBet);
      duel.bet(seat, min(last, duel.boxes[seat].chips));
    } else {
      while (duel.isWaitingFor(seat) && duel.phase == before) {
        duel.act(seat, DuelMove.stand);
      }
    }
    _decided(seat, before);
  }

  /// What the player [id] may see. Anybody else sees no more than both do.
  DuelView viewFor(String id) {
    final hero = _seatOf(id);
    final now = _clock();
    final betting = duel.phase == DuelPhase.betting;
    return DuelView(
      config: config,
      phase: duel.phase,
      round: duel.round,
      dealer: [
        for (final (i, card) in duel.dealer.indexed)
          i == 1 && !duel.dealerOpen ? null : card,
      ],
      hero: hero,
      winner: duel.winner,
      isForfeit: _forfeit,
      seats: [
        for (final (i, p) in _players.indexed)
          DuelSeat(
            player: p.info,
            connected: p.connected,
            // A smaller pile would give the hidden bet away.
            chips:
                duel.boxes[i].chips -
                (betting && i == hero ? duel.bets[i] ?? 0 : 0),
            bet: betting && i == hero ? duel.bets[i] : null,
            isReady: betting && duel.bets[i] != null,
            hands: List.of(duel.boxes[i].hands),
            active: duel.boxes[i].active,
            isDeciding: duel.isWaitingFor(i),
            turn: p.turn,
            leftMs: p.timer == null ? 0 : max(0, p.endsAt - now),
            totalMs: p.timer == null ? 0 : p.limit,
          ),
      ],
    );
  }

  @override
  Map<String, Object?> viewJsonFor(String id) => viewFor(id).toJson();

  @override
  StreamSubscription<void> watch(
    void Function(List<Object?> events) onChange,
  ) => changes.listen(
    (emotes) => onChange([
      for (final e in emotes) {'s': e.seat, 'id': e.id},
    ]),
  );

  void _emit([List<DuelEmote> emotes = const []]) {
    if (!_disposed) _changes.add(emotes);
  }

  @override
  void dispose() {
    _disposed = true;
    _stopClocks();
    // Later, because this may be called by somebody listening to a change.
    scheduleMicrotask(_changes.close);
  }
}

class _Player {
  _Player(this.info);

  final PlayerInfo info;
  bool connected = true;

  /// Decisions made so far, by the player or by the clock.
  int turn = 0;

  Timer? timer;
  int endsAt = 0;
  int limit = 0;

  void stopClock() {
    timer?.cancel();
    timer = null;
  }
}
