import 'dart:async';

import '../core/table_view.dart';
import '../game/game_session.dart';
import 'peer_link.dart';
import 'protocol.dart';
import 'room.dart';
import 'room_game.dart';

/// Opens a fresh link to the host. Throws [RoomException] if it cannot.
typedef Dial = Future<PeerLink> Function();

/// The guest's side of a room. Reconnects on its own when the link breaks and
/// takes its seat back.
class RoomClient implements JoinedRoom, RemoteLink {
  RoomClient._(this._dial, this._hello, this._retryDelays);

  static const _answerTimeout = Duration(seconds: 10);

  /// Waits between attempts to get back in, about 75 seconds in total.
  static const defaultRetryDelays = [
    Duration(milliseconds: 300),
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 6),
    Duration(seconds: 8),
    Duration(seconds: 10),
    Duration(seconds: 12),
    Duration(seconds: 15),
    Duration(seconds: 15),
  ];

  /// Joins through [dial]. [key] is this guest's secret for the room, see
  /// `RoomServer`. Throws [RoomException] when refused or out of reach.
  static Future<RoomClient> join({
    required Dial dial,
    required PlayerInfo me,
    required String key,
    List<Duration> retryDelays = defaultRetryDelays,
  }) async {
    final client = RoomClient._(
      dial,
      Protocol.encode('hello', {
        'v': Protocol.version,
        'key': key,
        'name': me.name,
        'avatar': me.avatar,
      }),
      retryDelays,
    );
    await client._connect();
    return client;
  }

  final Dial _dial;
  final String _hello;
  final List<Duration> _retryDelays;

  PeerLink? _link;
  Timer? _ping;
  Timer? _silence;
  bool _over = false;

  late String _playerId;
  late LobbyState _lobby;
  RemoteSession? _session;

  final _changes = StreamController<LobbyState>.broadcast();
  final _gameStarted = Completer<GameSession>();
  final _closed = Completer<String>();

  @override
  String get playerId => _playerId;

  @override
  LobbyState get lobby => _lobby;

  @override
  Stream<LobbyState> get changes => _changes.stream;

  @override
  Future<GameSession> get gameStarted => _gameStarted.future;

  @override
  Future<String> get closed => _closed.future;

  @override
  Future<void> leave() async {
    if (_over) return;
    send('bye');
    final link = _link;
    _finish('');
    // Give the goodbye time to get out before the link goes down.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await link?.close();
  }

  @override
  String get roomCode => _lobby.roomCode;

  @override
  void send(String kind, [Map<String, Object?> body = const {}]) =>
      _link?.send(Protocol.encode(kind, body));

  /// Dials, introduces itself and waits to be let in.
  Future<void> _connect() async {
    final link = await _dial();
    if (_over) {
      await link.close();
      return;
    }
    final answer = Completer<void>();
    link.messages.listen((text) {
      final message = Protocol.decode(text);
      if (message == null) return;
      if (answer.isCompleted) {
        if (identical(_link, link)) _receive(message);
        return;
      }
      switch (message['k']) {
        case 'welcome':
          if (_over) {
            // Left while the host was answering. Say so, or the seat is kept.
            link.send(Protocol.encode('bye'));
            answer.completeError(const RoomException('You left the game.'));
            return;
          }
          try {
            _playerId = message['id']! as String;
            _setLobby(message['lobby']);
          } catch (_) {
            answer.completeError(
              const RoomException('The host sent an answer we cannot read.'),
            );
            return;
          }
          _link = link;
          _hearSomething(link);
          answer.complete();
        case 'refuse' || 'closed':
          answer.completeError(_Refused(_reason(message)));
      }
    });
    unawaited(
      link.done.then((_) {
        if (!answer.isCompleted) {
          answer.completeError(
            const RoomException('The host closed the connection.'),
          );
        } else {
          _linkLost(link);
        }
      }),
    );
    link.send(_hello);
    try {
      await answer.future.timeout(
        _answerTimeout,
        onTimeout: () =>
            throw const RoomException('The host did not answer. Try again.'),
      );
    } catch (_) {
      unawaited(link.close());
      rethrow;
    }
    _ping?.cancel();
    _ping = Timer.periodic(Protocol.pingInterval, (_) => send('ping'));
  }

  static String _reason(Map<String, Object?> message) =>
      Protocol.cleanText(message['reason'], 160, 'The host closed the game.');

  void _hearSomething(PeerLink link) {
    _silence?.cancel();
    _silence = Timer(Protocol.silenceLimit, () {
      link.close();
      _linkLost(link);
    });
  }

  void _receive(Map<String, Object?> message) {
    _hearSomething(_link!);
    try {
      switch (message['k']) {
        case 'lobby':
          _setLobby(message['lobby']);
        case 'table':
          final session = _session;
          if (session != null) {
            session.receive(message);
          } else {
            _gameStarted.complete(
              _session = RoomGame.of(_lobby.game).connect(this, message),
            );
          }
        case 'closed':
          _finish(_reason(message));
      }
    } catch (_) {
      // A message this version cannot read. The next one is a full picture.
    }
  }

  void _setLobby(Object? json) {
    _lobby = Protocol.lobbyFromJson(json! as Map<String, Object?>);
    if (!_changes.isClosed) _changes.add(_lobby);
  }

  Future<void> _linkLost(PeerLink link) async {
    if (_over || !identical(_link, link)) return;
    _link = null;
    _ping?.cancel();
    _silence?.cancel();
    _session?.setStatus(SessionStatus.reconnecting);
    for (final delay in _retryDelays) {
      await Future<void>.delayed(delay);
      if (_over) return;
      try {
        await _connect();
        _session?.setStatus(SessionStatus.connected);
        return;
      } on _Refused catch (e) {
        _finish(e.message);
        return;
      } on RoomException {
        continue;
      }
    }
    _finish('The connection to the host was lost.');
  }

  /// Ends everything. An empty [reason] means this player chose to leave.
  void _finish(String reason) {
    if (_over) return;
    _over = true;
    _link = null;
    _ping?.cancel();
    _silence?.cancel();
    final session = _session;
    if (session != null) {
      session.end(reason);
    } else if (reason.isNotEmpty) {
      _closed.complete(reason);
    }
    _changes.close();
  }
}

/// The host answered and said no, so trying again is pointless.
class _Refused extends RoomException {
  const _Refused(super.message);
}
