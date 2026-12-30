import 'dart:async';
import 'dart:math';

import '../core/truce/enemies.dart';
import '../core/truce/seal.dart';
import '../core/truce/truce.dart';
import '../core/truce/truce_view.dart';
import 'game_session.dart';
import 'truce_host.dart';

/// One player's connection to a match of The Truce. The only thing its screen
/// talks to.
///
/// There are no reactions here. All a player can say is one message a round.
abstract interface class TruceSession implements GameSession {
  TruceView get view;

  /// Broadcast stream of changes. Read [view] for the current state first.
  Stream<TruceView> get updates;

  /// The card chosen for this turn, which nobody else knows yet.
  TruceChoice? get chosen;

  /// What does not add up, in plain words, or null. The match is void then.
  String? get foulPlay;

  /// All are ignored when it is too late or against the rules.
  void say(String text);
  void choose(TruceChoice choice);

  /// Next round, in a game for one. With others the host's clock decides.
  void goOn();
}

/// The part of a player that needs no trust in the host. It keeps the secrets,
/// locks and opens the cards, and checks everything the others show.
mixin TrucePlayer {
  final _updates = StreamController<TruceView>.broadcast();
  TruceView? _view;

  int _turn = -1;
  TruceOpening? _secret;

  /// Already sent, and on the way or answered.
  bool _lockSent = false;
  bool _openingSent = false;

  /// All locks of this turn as they were before any card was open.
  List<TruceLock?>? _locks;

  /// Rounds seen so far.
  List<TruceRound> _known = const [];

  /// What the last round decided, null when that could not be checked.
  bool? _mustEnd;
  String? _foul;

  TruceView get view => _view!;
  Stream<TruceView> get updates => _updates.stream;
  String? get foulPlay => _foul;
  TruceChoice? get chosen => _secret?.choice;

  void sendMessage(String text, int turn);
  void sendLock(TruceLock lock, int turn);
  void sendOpening(TruceOpening opening, int turn);

  bool get canChoose =>
      view.phase == TrucePhase.choosing &&
      view.opponent != null &&
      _secret == null &&
      _foul == null &&
      !view.isPaused;

  void say(String text) {
    final message = TruceView.cleanMessage(text);
    if (message == null || !canChoose || view.me!.said != null) return;
    sendMessage(message, _turn);
  }

  void choose(TruceChoice choice) {
    if (canChoose) _lock(choice);
  }

  void _lock(TruceChoice? choice) {
    final secret = _secret = TruceOpening.fresh(
      choice,
      random: view.config.random,
    );
    _lockSent = true;
    sendLock(_lockOf(secret), _turn);
  }

  /// Sends again what the host may have missed.
  void resend() {
    _lockSent = _openingSent = false;
    scheduleMicrotask(_act);
  }

  TruceLock _lockOf(TruceOpening secret) =>
      secret.lockFor(view.match, view.round, view.me!.player.id);

  void closeUpdates() => _updates.close();

  /// Takes in a new picture of the match, and does what needs no decision.
  void take(TruceView now) {
    if (_updates.isClosed || _foul != null) return;
    final before = _view;
    if (before == null || before.match != now.match) {
      _turn = -1;
      _known = const [];
      _mustEnd = null;
    }
    _view = now;
    _foul = _check(now);
    if (now.turn != _turn) {
      _turn = now.turn;
      _secret = null;
      _locks = null;
      _lockSent = _openingSent = false;
    }
    // Nothing is taken during a pause.
    if (before != null && before.isPaused && !now.isPaused) _lockSent = false;
    if (now.phase == TrucePhase.opening) _locks ??= now.locks;
    _updates.add(now);
    // Later, because the host may be in the middle of telling everybody.
    if (_foul == null && now.hero >= 0) scheduleMicrotask(_act);
  }

  void _act() {
    if (_updates.isClosed || _foul != null || view.hero < 0) return;
    if (view.turn == 0 || view.me!.hasLeft) return;
    final me = view.me!;
    switch (view.phase) {
      case TrucePhase.choosing when !view.isPaused:
        if (_secret case final secret?) {
          if (!me.isLocked && !_lockSent) {
            _lockSent = true;
            sendLock(_lockOf(secret), _turn);
          }
        } else if (view.isResting) {
          _lock(null);
        }
      case TrucePhase.opening when !me.hasOpened && !_openingSent:
        final secret = _secret;
        // Without the secret there is nothing to show, and the host will
        // notice. A lock that is not mine must not be answered with it.
        if (secret != null && _locks![view.hero] == _lockOf(secret)) {
          _openingSent = true;
          sendOpening(secret, _turn);
        }
      default:
        break;
    }
  }

  /// Follows the match with its own eyes. Returns what is wrong, or null.
  String? _check(TruceView now) {
    final rounds = now.history;
    if (rounds.length < _known.length) return 'A round has disappeared.';
    for (final (i, round) in _known.indexed) {
      if (!_same(round, rounds[i])) return 'A past round was changed.';
    }
    // One new round, with the locks seen before: everything can be checked.
    final locks = _locks;
    if (now.phase == TrucePhase.opening &&
        locks != null &&
        now.turn == _turn &&
        !_equal(locks, now.locks)) {
      return 'A lock was changed after it was closed.';
    }
    if (rounds.length == _known.length + 1 &&
        now.phase == TrucePhase.revealed &&
        now.turn == _turn &&
        locks != null) {
      final number = rounds.length;
      final last = rounds.last;
      final seats = last.pairing.seats;
      final fair = pairUp(seats, _known);
      for (final s in seats) {
        final opening = now.openings.elementAtOrNull(s);
        final id = now.seats[s].player.id;
        if (opening == null ||
            opening.choice != last.choices[s] ||
            opening.lockFor(now.match, number, id) != locks[s] ||
            fair.opponentOf(s) != last.pairing.opponentOf(s)) {
          return 'The card of ${now.seats[s].player.name} does not fit '
              'its lock.';
        }
      }
      _mustEnd = now.config.random
          ? endsByChance(now.match, number, [
              for (final o in now.openings) ?o?.roll,
            ])
          : number >= now.config.rounds;
    } else if (rounds.length == _known.length && _mustEnd != null) {
      final ended = now.isOver && !now.endedEarly;
      final went = now.turn != _turn;
      if (_mustEnd! ? went : ended) {
        return 'The match did not end when it had to.';
      }
    } else if (rounds.length > _known.length) {
      // Was away meanwhile.
      _mustEnd = null;
    }
    _known = rounds;
    return null;
  }

  static bool _same(TruceRound a, TruceRound b) =>
      _equal(a.choices, b.choices) &&
      a.pairing.rest == b.pairing.rest &&
      _equal(a.pairing.pairs, b.pairing.pairs);

  static bool _equal<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// A seat on the device that runs the match.
class LocalTruceSession with TrucePlayer implements TruceSession {
  LocalTruceSession(
    this._host,
    this._playerId, {
    this.isMultiplayer = false,
    this.roomCode = '',
    this._onLeave,
  }) {
    take(_host.viewFor(_playerId));
    _subscription = _host.changes.listen((_) => take(_host.viewFor(_playerId)));
  }

  final TruceHost _host;
  final String _playerId;
  final Future<void> Function()? _onLeave;

  late final StreamSubscription<void> _subscription;
  final _statuses = StreamController<SessionStatus>.broadcast();
  SessionStatus _status = SessionStatus.connected;

  @override
  final bool isMultiplayer;

  @override
  final String roomCode;

  @override
  bool get isHost => true;

  @override
  String get endReason => '';

  @override
  SessionStatus get status => _status;

  @override
  Stream<SessionStatus> get statusChanges => _statuses.stream;

  @override
  void sendMessage(String text, int turn) =>
      _host.say(_playerId, text, turn: turn);

  @override
  void sendLock(TruceLock lock, int turn) =>
      _host.lock(_playerId, lock, turn: turn);

  @override
  void sendOpening(TruceOpening opening, int turn) =>
      _host.open(_playerId, opening, turn: turn);

  @override
  void sendEmote(String id) {}

  @override
  void goOn() {
    if (!isMultiplayer) _host.goOn();
  }

  @override
  Future<void> leave() async {
    if (_status == SessionStatus.ended) return;
    _status = SessionStatus.ended;
    _statuses.add(_status);
    await _subscription.cancel();
    final onLeave = _onLeave;
    onLeave != null ? await onLeave() : _host.dispose();
    closeUpdates();
    await _statuses.close();
  }
}

/// Plays an [Enemy] in the seat [playerId].
///
/// It locks its card the moment a round begins, before the player can have
/// chosen, and sees only what a person in that seat would see.
class TruceBot {
  TruceBot(
    TruceHost host,
    String playerId,
    this.enemy, {
    required this.reads,
    Random? random,
  }) : _random = random ?? Random.secure(),
       _session = LocalTruceSession(host, playerId) {
    _session.updates.listen((_) => _play());
    _play();
  }

  final Enemy enemy;
  final PlayerReads reads;
  final Random _random;
  final LocalTruceSession _session;
  int _played = -1;

  void _play() {
    final view = _session.view;
    if (view.phase != TrucePhase.choosing || view.turn == _played) return;
    if (view.turn == 0) return;
    _played = view.turn;
    final me = view.hero, you = 1 - me;
    final card = enemy.decide(
      yours: [for (final r in view.history) r.choices[you]!],
      own: [for (final r in view.history) r.choices[me]!],
      random: _random,
      reads: reads,
    );
    // After everybody has heard about the new round.
    scheduleMicrotask(() {
      if (_random.nextInt(5) < 2) {
        _session.say(Enemy.lines[_random.nextInt(Enemy.lines.length)]);
      }
      _session.choose(card);
    });
  }
}
