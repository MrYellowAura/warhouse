import 'dart:async';

import '../core/actions.dart';
import '../core/table_view.dart';
import 'table_host.dart';
import 'table_session.dart';

/// A player on the same device as the [TableHost]: single player, and the
/// host's own seat in multiplayer.
class LocalSession implements TableSession {
  LocalSession(
    this._host,
    this._playerId, {
    this.isMultiplayer = false,
    this.roomCode = '',
    this._onLeave,
    this._onKick,
  }) {
    _view = _host.viewFor(_playerId);
    _subscription = _host.changes.listen((events) {
      _view = _host.viewFor(_playerId);
      _updates.add(TableUpdate(_view, events));
    });
  }

  final TableHost _host;
  final String _playerId;
  final Future<void> Function()? _onLeave;
  final void Function(String playerId)? _onKick;

  late final StreamSubscription<void> _subscription;
  final _updates = StreamController<TableUpdate>.broadcast();
  final _statuses = StreamController<SessionStatus>.broadcast();
  late TableView _view;
  SessionStatus _status = SessionStatus.connected;

  @override
  final bool isMultiplayer;

  @override
  final String roomCode;

  @override
  bool get isHost => true;

  @override
  TableView get view => _view;

  @override
  Stream<TableUpdate> get updates => _updates.stream;

  @override
  SessionStatus get status => _status;

  @override
  Stream<SessionStatus> get statusChanges => _statuses.stream;

  @override
  String get endReason => '';

  @override
  void act(PlayerAction action) => _host.act(_playerId, action, seq: _view.seq);

  @override
  void rebuy() => _host.rebuy(_playerId);

  @override
  void setSittingOut(bool value) => _host.setSittingOut(_playerId, value);

  @override
  void sendEmote(String id) => _host.emote(_playerId, id);

  @override
  void setPaused(bool value) => _host.setPaused(value);

  @override
  void kick(int seat) {
    final player = _view.seats.elementAtOrNull(seat)?.player;
    if (player == null || player.id == _playerId) return;
    final onKick = _onKick;
    onKick != null ? onKick(player.id) : _host.removePlayer(player.id);
  }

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
