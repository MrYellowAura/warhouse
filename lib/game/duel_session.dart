import 'dart:async';

import '../core/blackjack/duel.dart';
import '../core/blackjack/duel_view.dart';
import 'duel_host.dart';
import 'game_session.dart';

/// A new picture of the duel, and the reaction that came with it, if any.
class DuelUpdate {
  const DuelUpdate(this.view, [this.emotes = const []]);
  final DuelView view;
  final List<DuelEmote> emotes;
}

/// One player's connection to a blackjack duel. The only thing its screen
/// talks to.
abstract interface class DuelSession implements GameSession {
  DuelView get view;

  /// Broadcast stream of changes. Read [view] for the current state first.
  Stream<DuelUpdate> get updates;

  /// Both are ignored when it is too late or against the rules.
  void bet(int amount);
  void act(DuelMove move);
}

/// The host's own seat.
class LocalDuelSession implements DuelSession {
  LocalDuelSession(
    this._host,
    this._playerId, {
    this.roomCode = '',
    this._onLeave,
  }) {
    _view = _host.viewFor(_playerId);
    _subscription = _host.changes.listen((emotes) {
      _view = _host.viewFor(_playerId);
      _updates.add(DuelUpdate(_view, emotes));
    });
  }

  final DuelHost _host;
  final String _playerId;
  final Future<void> Function()? _onLeave;

  late final StreamSubscription<void> _subscription;
  final _updates = StreamController<DuelUpdate>.broadcast();
  final _statuses = StreamController<SessionStatus>.broadcast();
  late DuelView _view;
  SessionStatus _status = SessionStatus.connected;

  @override
  final String roomCode;

  @override
  bool get isHost => true;

  @override
  bool get isMultiplayer => true;

  @override
  String get endReason => '';

  @override
  DuelView get view => _view;

  @override
  Stream<DuelUpdate> get updates => _updates.stream;

  @override
  SessionStatus get status => _status;

  @override
  Stream<SessionStatus> get statusChanges => _statuses.stream;

  @override
  void bet(int amount) =>
      _host.bet(_playerId, amount, turn: _view.me?.turn ?? -1);

  @override
  void act(DuelMove move) =>
      _host.act(_playerId, move, turn: _view.me?.turn ?? -1);

  @override
  void sendEmote(String id) => _host.emote(_playerId, id);

  @override
  Future<void> leave() async {
    if (_status == SessionStatus.ended) return;
    _status = SessionStatus.ended;
    _statuses.add(_status);
    await _subscription.cancel();
    final onLeave = _onLeave;
    onLeave != null ? await onLeave() : _host.dispose();
    await _updates.close();
    await _statuses.close();
  }
}
