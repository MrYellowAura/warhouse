import 'dart:async';

import '../core/actions.dart';
import '../core/bots/bot_profile.dart';
import '../core/game_config.dart';
import '../core/table_view.dart';
import '../game/local_session.dart';
import '../game/table_host.dart';
import '../game/table_session.dart';
import 'peer_link.dart';
import 'protocol.dart';
import 'room.dart';

/// Something that lets guests in, such as a Wi-Fi socket or an online room
/// code. It passes new links to [RoomServer.admit].
abstract interface class RoomEntrance {
  Future<void> close();
}

class _Guest {
  _Guest(this.info, this.key);

  final PlayerInfo info;

  /// Secret that lets this guest, and nobody else, take the seat back after
  /// losing the connection. Never sent to other players.
  final String key;

  /// Null while disconnected.
  _GuestLink? link;

  /// Frees the seat if they stay away.
  Timer? giveUp;
}

/// One connection, before and after it has introduced itself.
class _GuestLink {
  _GuestLink(this.peer);

  final PeerLink peer;
  _Guest? guest;
  Timer? silence;
  int budget = _maxBurst;
  int mistakes = 0;

  static const _maxBurst = 60;

  void refill() => budget = (budget + 15).clamp(0, _maxBurst);
}

/// The host's room: keeps the guest list, relays their input to the
/// [TableHost] and sends each of them their own view of the table.
///
/// Everything that arrives from a guest is untrusted. A guest can only ever act
/// for its own seat, which is decided by the link and never by the message.
class RoomServer implements HostedRoom {
  RoomServer({
    required PlayerInfo me,
    required String roomName,
    required this._config,
    this.pacing,
    this.lobbyGrace = const Duration(seconds: 20),
    this.gameGrace = const Duration(seconds: 90),
  }) : _me = PlayerInfo(
         id: playerIdOfHost,
         name: Protocol.cleanText(me.name, Protocol.maxNameLength, 'Host'),
         avatar: me.avatar,
       ),
       _roomName = Protocol.cleanText(
         roomName,
         Protocol.maxRoomNameLength,
         'Poker night',
       ) {
    _housekeeping = Timer.periodic(const Duration(seconds: 1), (_) {
      for (final link in _links) {
        link.refill();
      }
    });
  }

  static const playerIdOfHost = 'host';
  static const _maxLinks = 24;

  final PlayerInfo _me;
  final String _roomName;

  /// Overrides the speed in the config. For tests.
  final Pacing? pacing;

  /// How long a seat is kept for a guest who lost the connection.
  final Duration lobbyGrace;
  final Duration gameGrace;

  GameConfig _config;
  final List<BotProfile> _bots = [];
  final List<_Guest> _guests = [];
  final Set<_GuestLink> _links = {};
  final Set<String> _removedKeys = {};

  /// Guests who gave up their seat during the current game.
  final Set<String> _leftKeys = {};
  final List<RoomEntrance> _entrances = [];
  late final Timer _housekeeping;
  int _nextGuest = 1;

  TableHost? _table;
  StreamSubscription<void>? _tableChanges;
  bool _closed = false;

  final _changes = StreamController<LobbyState>.broadcast();

  String _roomCode = '';
  OnlineState _online = OnlineState.off;
  String _onlineProblem = '';
  List<String> _lanAddresses = const [];

  // HostedRoom ----------------------------------------------------------------

  @override
  String get playerId => _me.id;

  @override
  LobbyState get lobby => LobbyState(
    roomName: _roomName,
    roomCode: _roomCode,
    config: _config,
    started: _table != null,
    players: [
      LobbyPlayer(info: _me, isHost: true),
      for (final g in _guests)
        LobbyPlayer(info: g.info, connected: g.link != null),
      for (final b in _bots)
        LobbyPlayer(
          info: PlayerInfo(id: b.id, name: b.name, avatar: b.id, isBot: true),
        ),
    ],
  );

  @override
  Stream<LobbyState> get changes => _changes.stream;

  @override
  OnlineState get online => _online;

  @override
  String get onlineProblem => _onlineProblem;

  @override
  List<String> get lanAddresses => _lanAddresses;

  @override
  void setConfig(GameConfig config) {
    if (_gameRunning) return;
    // Never shrink the table below the people already at it.
    final count = 1 + _guests.length + _bots.length;
    _config = config.maxSeats < count
        ? config.copyWith(maxSeats: count)
        : config;
    _lobbyChanged();
  }

  @override
  void addBot(BotProfile bot) {
    if (_gameRunning || lobby.isFull || _bots.contains(bot)) return;
    _bots.add(bot);
    _lobbyChanged();
  }

  @override
  void remove(String playerId) {
    if (_bots.any((b) => b.id == playerId)) {
      _bots.removeWhere((b) => b.id == playerId);
      _table?.removePlayer(playerId);
      _lobbyChanged();
      return;
    }
    final guest = _guests.where((g) => g.info.id == playerId).firstOrNull;
    if (guest == null) return;
    _removedKeys.add(guest.key);
    final link = guest.link;
    _dropGuest(guest);
    if (link != null) _dismiss(link, 'The host removed you from the game.');
  }

  @override
  TableSession startGame() {
    if (_closed) throw const RoomException('This room is closed.');
    if (_gameRunning) throw const RoomException('The game is already running.');
    if (lobby.players.length < 2) {
      throw const RoomException('You need at least two players.');
    }
    _tableChanges?.cancel();
    _table?.dispose();
    _leftKeys.clear();

    final table = TableHost(_config, pacing: pacing)..addPlayer(_me);
    _table = table;
    for (final g in _guests) {
      table.addPlayer(g.info);
      if (g.link == null) table.setConnected(g.info.id, false);
    }
    _bots.forEach(table.addBot);
    _tableChanges = table.changes.listen((events) {
      for (final g in _guests) {
        _sendTable(g, [for (final e in events) e.toJson()]);
      }
    });
    final session = LocalSession(
      table,
      _me.id,
      isMultiplayer: true,
      roomCode: _roomCode,
      onLeave: () async {
        // Leaving a finished table after a rematch began changes nothing.
        if (identical(_table, table)) await close();
      },
      onKick: remove,
    );
    _lobbyChanged();
    for (final g in _guests) {
      _sendTable(g, const []);
    }
    table.start();
    return session;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _housekeeping.cancel();
    for (final g in _guests) {
      g.giveUp?.cancel();
    }
    for (final link in _links.toList()) {
      _dismiss(link, 'The host closed the game.');
    }
    await _tableChanges?.cancel();
    _table?.dispose();
    await Future.wait([for (final e in _entrances) e.close()]);
    await _changes.close();
  }

  // Entrances -----------------------------------------------------------------

  bool get isClosed => _closed;

  /// Registers an entrance to be closed with the room.
  void addEntrance(RoomEntrance entrance) => _entrances.add(entrance);

  void setLanAddresses(List<String> addresses) {
    _lanAddresses = List.unmodifiable(addresses);
    _announce();
  }

  void setRoomCode(String code) {
    _roomCode = code;
    _lobbyChanged();
  }

  void setOnline(OnlineState state, [String problem = '']) {
    if (_online == state && _onlineProblem == problem) return;
    _online = state;
    _onlineProblem = problem;
    _announce();
  }

  /// Accepts a new connection. It has to introduce itself promptly.
  void admit(PeerLink peer) {
    if (_closed || _links.length >= _maxLinks) {
      peer.close();
      return;
    }
    final link = _GuestLink(peer);
    _links.add(link);
    _resetSilence(link);
    peer.messages.listen((text) => _receive(link, text));
    peer.done.then((_) => _linkClosed(link));
  }

  // Guests --------------------------------------------------------------------

  bool get _gameRunning => _table != null && !_table!.gameOver;

  void _receive(_GuestLink link, String text) {
    if (_closed || !_links.contains(link)) return;
    _resetSilence(link);
    if (text.length > Protocol.maxGuestMessage || --link.budget < 0) {
      _dismiss(link, 'Disconnected for sending too much data.');
      return;
    }
    final message = Protocol.decode(text);
    if (message == null || !_handle(link, message)) {
      if (++link.mistakes >= 5) {
        _dismiss(link, 'Disconnected because of invalid data.');
      }
    }
  }

  /// Returns false when the message makes no sense.
  bool _handle(_GuestLink link, Map<String, Object?> m) {
    final guest = link.guest;
    if (guest == null) {
      if (m['k'] != 'hello') return false;
      _welcome(link, m);
      return true;
    }
    final id = guest.info.id;
    switch (m['k']) {
      case 'ping':
        link.peer.send(Protocol.encode('pong'));
      case 'act':
        final action = PlayerAction.tryParse(m['a']);
        final seq = m['q'];
        if (action == null || seq is! int) return false;
        // Genuine moves do not count towards the flood limit.
        if (_table?.act(id, action, seq: seq) ?? false) link.budget++;
      case 'rebuy':
        _table?.rebuy(id);
      case 'away':
        _table?.setSittingOut(id, m['v'] == true);
      case 'emote':
        final emote = m['id'];
        if (emote is! String || !RegExp(r'^\w{1,16}$').hasMatch(emote)) {
          return false;
        }
        _table?.emote(id, emote);
      case 'bye':
        _dropGuest(guest);
        _forget(link);
        link.peer.close();
      default:
        return false;
    }
    return true;
  }

  void _welcome(_GuestLink link, Map<String, Object?> m) {
    if (m['v'] != Protocol.version) {
      _refuse(
        link,
        'You and the host have different versions of the game. '
        'Update both and try again.',
      );
      return;
    }
    final key = m['key'];
    if (key is! String || key.length < 16 || key.length > 128) {
      _refuse(link, 'The game could not be joined.');
      return;
    }
    if (_removedKeys.contains(key)) {
      _refuse(link, 'The host removed you from this game.');
      return;
    }

    var guest = _guests.where((g) => g.key == key).firstOrNull;
    if (guest != null) {
      // Coming back. The newest connection wins.
      final old = guest.link;
      if (old != null) {
        old.guest = null;
        _dismiss(old, 'You joined from another window.');
      }
      guest.giveUp?.cancel();
    } else {
      final running = _gameRunning;
      if (running && _config.format == GameFormat.tournament) {
        _refuse(link, 'This tournament has already started.');
        return;
      }
      // Otherwise leaving and coming back would be a free rebuy.
      if (running && !_config.rebuysEnabled && _leftKeys.contains(key)) {
        _refuse(link, 'You already left this game, and it has no rebuys.');
        return;
      }
      if (running ? !_table!.hasRoom : lobby.isFull) {
        _refuse(link, 'This table is full.');
        return;
      }
      guest = _Guest(
        PlayerInfo(
          id: 'g${_nextGuest++}',
          name: _uniqueName(
            Protocol.cleanText(m['name'], Protocol.maxNameLength, 'Guest'),
          ),
          avatar: Protocol.cleanAvatar(m['avatar']),
        ),
        key,
      );
      _guests.add(guest);
    }
    guest.link = link;
    link.guest = guest;
    link.peer.send(
      Protocol.encode('welcome', {
        'id': guest.info.id,
        'lobby': Protocol.lobbyToJson(lobby),
      }),
    );
    final table = _table;
    if (table != null) {
      // Not seated yet if they joined during the game or after it ended.
      table.addPlayer(guest.info);
      table.setConnected(guest.info.id, true);
      _sendTable(guest, const []);
    }
    _lobbyChanged();
  }

  String _uniqueName(String name) {
    final taken = {for (final p in lobby.players) p.info.name.toLowerCase()};
    if (!taken.contains(name.toLowerCase())) return name;
    for (var i = 2; ; i++) {
      final suffix = ' $i';
      final room = Protocol.maxNameLength - suffix.length;
      final candidate =
          '${String.fromCharCodes(name.runes.take(room)).trim()}$suffix';
      if (!taken.contains(candidate.toLowerCase())) return candidate;
    }
  }

  void _sendTable(_Guest guest, List<Object?> events) {
    final peer = guest.link?.peer;
    if (peer == null) return;
    peer.send(
      Protocol.encode('table', {
        'view': _table!.viewFor(guest.info.id).toJson(),
        'ev': events,
      }),
    );
  }

  void _linkClosed(_GuestLink link) {
    if (!_links.contains(link)) return;
    _forget(link);
    final guest = link.guest;
    if (guest == null || _closed) return;
    guest.link = null;
    _table?.setConnected(guest.info.id, false);
    guest.giveUp = Timer(
      _gameRunning ? gameGrace : lobbyGrace,
      () => _dropGuest(guest),
    );
    _lobbyChanged();
  }

  /// Takes a guest out of the room and off the table.
  void _dropGuest(_Guest guest) {
    guest.giveUp?.cancel();
    guest.link?.guest = null;
    guest.link = null;
    if (!_guests.remove(guest)) return;
    if (_gameRunning) _leftKeys.add(guest.key);
    _table?.removePlayer(guest.info.id);
    _lobbyChanged();
  }

  void _refuse(_GuestLink link, String reason) =>
      _farewell(link, 'refuse', reason);

  void _dismiss(_GuestLink link, String reason) =>
      _farewell(link, 'closed', reason);

  void _farewell(_GuestLink link, String kind, String reason) {
    link.peer.send(Protocol.encode(kind, {'reason': reason}));
    final guest = link.guest;
    _forget(link);
    if (guest != null) _dropGuest(guest);
    // Give the message time to get out before the link goes down.
    Timer(const Duration(milliseconds: 300), link.peer.close);
  }

  void _forget(_GuestLink link) {
    link.silence?.cancel();
    _links.remove(link);
  }

  void _resetSilence(_GuestLink link) {
    link.silence?.cancel();
    link.silence = Timer(Protocol.silenceLimit, () {
      link.peer.close();
      _linkClosed(link);
    });
  }

  /// Tells the local UI.
  void _announce() {
    if (!_closed) _changes.add(lobby);
  }

  /// Tells the local UI and every guest.
  void _lobbyChanged() {
    if (_closed) return;
    _announce();
    final message = Protocol.encode('lobby', {
      'lobby': Protocol.lobbyToJson(lobby),
    });
    for (final g in _guests) {
      g.link?.peer.send(message);
    }
  }
}
