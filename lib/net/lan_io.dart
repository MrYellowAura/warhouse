import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/room_rules.dart';
import 'peer_link.dart';
import 'protocol.dart';
import 'room.dart';
import 'room_server.dart';

const bool lanSupported = true;

/// Guests connect here. If it is taken, the next few ports are tried.
const _gamePort = 45455;

/// Hosts and guests find each other through broadcasts on this UDP port.
const _discoveryPort = 45454;
const _probe = 'war-house?';
const _announcement = 'war-house!';

class _SocketLink extends BasePeerLink {
  _SocketLink(this._socket) {
    _socket.pingInterval = Protocol.pingInterval;
    _socket.listen(
      (data) => data is String ? receive(data) : close(),
      onError: (_) => markClosed(),
      onDone: markClosed,
      cancelOnError: true,
    );
  }

  final WebSocket _socket;

  @override
  void send(String message) {
    if (isClosed) return;
    try {
      _socket.add(message);
    } on StateError {
      // Closed underneath us, for example after missed pings.
      markClosed();
    }
  }

  @override
  Future<void> close() async {
    markClosed();
    await _socket.close().timeout(
      const Duration(seconds: 2),
      onTimeout: () => null,
    );
  }
}

/// Android drops Wi-Fi broadcasts to save power unless a lock is held.
abstract final class _MulticastLock {
  static const _channel = MethodChannel('war_house/wifi');

  static Future<void> acquire() => _invoke('acquireMulticastLock');
  static Future<void> release() => _invoke('releaseMulticastLock');

  static Future<void> _invoke(String method) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>(method);
    } on PlatformException {
      // Discovery still has the address scan to fall back on.
    } on MissingPluginException {
      // As above.
    }
  }
}

/// Private IPv4 addresses of this device, Wi-Fi first.
Future<List<InternetAddress>> _localAddresses() async {
  final List<NetworkInterface> interfaces;
  try {
    interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  } on SocketException {
    return const [];
  }
  final virtual = RegExp(r'^(docker|br-|veth|virbr|tun|utun|ppp|rmnet|ccmni)');
  int order(String name) => name.startsWith(RegExp('wl|en0|ap|swlan')) ? 0 : 1;
  final usable = interfaces.where((i) => !virtual.hasMatch(i.name)).toList()
    ..sort((a, b) => order(a.name).compareTo(order(b.name)));
  return [
    for (final i in usable)
      for (final a in i.addresses)
        if (_isPrivate(a)) a,
  ];
}

bool _isPrivate(InternetAddress a) {
  final b = a.rawAddress;
  return b[0] == 10 ||
      (b[0] == 172 && b[1] >= 16 && b[1] < 32) ||
      (b[0] == 192 && b[1] == 168);
}

/// Addresses that reach the whole local network. Home networks use a mask of
/// 255.255.255.0, and the general broadcast address covers most others.
List<InternetAddress> _broadcastTargets(List<InternetAddress> own) => [
  InternetAddress('255.255.255.255'),
  for (final a in own)
    InternetAddress(
      '${a.address.substring(0, a.address.lastIndexOf('.'))}.255',
    ),
];

void _sendQuietly(
  RawDatagramSocket socket,
  String text,
  InternetAddress to,
  int port,
) {
  try {
    socket.send(utf8.encode(text), to, port);
  } on SocketException {
    // Not every network allows broadcasts.
  }
}

/// Lets guests on the same network into [server].
class LanEntrance implements RoomEntrance {
  LanEntrance._(this._server, this._http);

  /// Throws [RoomException] when no port can be opened.
  static Future<LanEntrance> open(RoomServer server) async {
    HttpServer? http;
    for (var port = _gamePort; http == null && port < _gamePort + 8; port++) {
      try {
        http = await HttpServer.bind(InternetAddress.anyIPv4, port);
      } on SocketException {
        continue;
      }
    }
    if (http == null) {
      throw const RoomException('Wi-Fi play could not be started.');
    }
    final entrance = LanEntrance._(server, http);
    http.listen(entrance._serve, onError: (_) {});
    server.setLanAddresses([
      for (final a in await _localAddresses()) '${a.address}:${http.port}',
    ]);
    await entrance._startAnnouncing();
    return entrance;
  }

  final RoomServer _server;
  final HttpServer _http;
  RawDatagramSocket? _udp;
  Timer? _beacon;

  Future<void> _serve(HttpRequest request) async {
    try {
      if (request.uri.path == '/play' &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        _server.admit(_SocketLink(await WebSocketTransformer.upgrade(request)));
        return;
      }
      if (request.uri.path == '/info') {
        request.response
          ..headers.contentType = ContentType.json
          ..write(_describe());
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    } on Exception {
      // A broken request from the network must not affect the game.
    }
  }

  String _describe() {
    final lobby = _server.lobby;
    return jsonEncode({
      'v': Protocol.version,
      'game': lobby.game.name,
      'room': lobby.roomName,
      'host': lobby.players.first.info.name,
      'port': _http.port,
      'players': lobby.players.length,
      'seats': lobby.config.maxSeats,
      'started': lobby.started,
    });
  }

  Future<void> _startAnnouncing() async {
    await _MulticastLock.acquire();
    try {
      final udp = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _discoveryPort,
        reuseAddress: true,
      );
      _udp = udp..broadcastEnabled = true;
      udp.listen((event) {
        final packet = event == RawSocketEvent.read ? udp.receive() : null;
        if (packet == null || !_isText(packet, _probe)) return;
        _sendQuietly(
          udp,
          '$_announcement${_describe()}',
          packet.address,
          packet.port,
        );
      }, onError: (_) {});
      _beacon = Timer.periodic(const Duration(seconds: 2), (_) async {
        final targets = _broadcastTargets(await _localAddresses());
        if (_udp == null) return;
        for (final to in targets) {
          _sendQuietly(udp, '$_announcement${_describe()}', to, _discoveryPort);
        }
      });
    } on SocketException {
      // Guests can still find the game by scanning or typing the address.
    }
  }

  @override
  Future<void> close() async {
    _beacon?.cancel();
    _udp?.close();
    _udp = null;
    await _MulticastLock.release();
    await _http.close(force: true);
  }
}

bool _isText(Datagram packet, String text) =>
    packet.data.length < 64 &&
    utf8.decode(packet.data, allowMalformed: true) == text;

LanGame? _parseGame(String json, String address) {
  try {
    final j = jsonDecode(json) as Map<String, Object?>;
    if (j['v'] is! int) return null;
    return LanGame(
      // A game this version does not know refuses to be joined, and says why.
      game: GameKind.values.asNameMap()[j['game']] ?? GameKind.poker,
      roomName: Protocol.cleanText(
        j['room'],
        Protocol.maxRoomNameLength,
        'Game night',
      ),
      hostName: Protocol.cleanText(j['host'], Protocol.maxNameLength, 'Host'),
      address: address,
      port: j['port']! as int,
      players: j['players']! as int,
      maxSeats: j['seats']! as int,
      started: j['started']! as bool,
    );
  } catch (_) {
    return null;
  }
}

/// Connects to a host at `ip` or `ip:port`.
Future<PeerLink> dialLan(String address) async {
  final match = RegExp(r'^\s*(\d{1,3}(?:\.\d{1,3}){3})(?::(\d{1,5}))?\s*$')
      .firstMatch(address);
  final ip = match == null ? null : InternetAddress.tryParse(match[1]!);
  final port = int.parse(match?[2] ?? '$_gamePort');
  if (ip == null || port < 1 || port > 65535) {
    throw const RoomException(
      'That is not a valid address. It should look like 192.168.1.20.',
    );
  }
  try {
    final socket = await WebSocket.connect('ws://${ip.address}:$port/play')
        .timeout(const Duration(seconds: 6));
    return _SocketLink(socket);
  } on Exception {
    throw const RoomException(
      'No game answered at that address. Check that both devices are on the '
      'same Wi-Fi and that the host has the room open.',
    );
  }
}

/// Finds games in three ways, because no single one works on every phone and
/// router: listening for the hosts' beacons, asking by broadcast, and, while
/// that finds nothing, trying every address on the network.
Stream<List<LanGame>> discoverLan() {
  late final StreamController<List<LanGame>> out;
  final search = _Search((games) {
    if (!out.isClosed) out.add(games);
  });
  out = StreamController(onListen: search.start, onCancel: search.stop);
  return out.stream;
}

class _Search {
  _Search(this._report);

  static const _forgetAfter = Duration(seconds: 7);
  static const _scanWorkers = 32;

  final void Function(List<LanGame>) _report;
  final Map<String, (LanGame, DateTime)> _found = {};
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(milliseconds: 600);

  RawDatagramSocket? _asking;
  RawDatagramSocket? _listening;
  Timer? _tick;
  int _ticks = 0;
  bool _scanning = false;
  bool _stopped = false;

  Future<void> start() async {
    _report(const []);
    await _MulticastLock.acquire();
    _asking = await _open(0);
    _listening = await _open(_discoveryPort);
    if (_stopped) {
      await stop();
      return;
    }
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _search());
    await _search();
  }

  Future<RawDatagramSocket?> _open(int port) async {
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        port,
        reuseAddress: true,
      );
      socket
        ..broadcastEnabled = true
        ..listen((event) {
          final packet = event == RawSocketEvent.read ? socket.receive() : null;
          if (packet != null) _hear(packet);
        }, onError: (_) {});
      return socket;
    } on SocketException {
      return null;
    }
  }

  void _hear(Datagram packet) {
    if (packet.data.length > 1024) return;
    final text = utf8.decode(packet.data, allowMalformed: true);
    if (!text.startsWith(_announcement)) return;
    _add(
      _parseGame(text.substring(_announcement.length), packet.address.address),
    );
  }

  void _add(LanGame? game) {
    if (game == null || _stopped) return;
    _found['${game.address}:${game.port}'] = (game, DateTime.now());
    _publish();
  }

  void _publish() => _report([for (final (game, _) in _found.values) game]);

  Future<void> _search() async {
    final own = await _localAddresses();
    if (_stopped) return;
    final asking = _asking;
    if (asking != null) {
      for (final to in _broadcastTargets(own)) {
        _sendQuietly(asking, _probe, to, _discoveryPort);
      }
    }
    await _refresh();
    if (_stopped) return;
    final now = DateTime.now();
    final before = _found.length;
    _found.removeWhere((_, f) => now.difference(f.$2) > _forgetAfter);
    if (_found.length != before) _publish();
    // Broadcasts usually answer within a second. Scan if they do not.
    if (++_ticks % 6 == 2 && _found.isEmpty && own.isNotEmpty) {
      unawaited(_scan(own.first));
    }
  }

  Future<void> _scan(InternetAddress own) async {
    if (_scanning) return;
    _scanning = true;
    final prefix = own.address.substring(0, own.address.lastIndexOf('.') + 1);
    final queue = [
      for (var i = 1; i < 255; i++)
        if ('$prefix$i' != own.address) '$prefix$i',
    ].iterator;
    await Future.wait([
      for (var w = 0; w < _scanWorkers; w++)
        () async {
          while (!_stopped && queue.moveNext()) {
            _add(await _ask(queue.current));
          }
        }(),
    ]);
    _scanning = false;
  }

  /// Keeps known games up to date where broadcasts do not get through.
  Future<void> _refresh() => Future.wait([
    for (final (game, _) in _found.values.toList())
      _ask(game.address, game.port).then(_add),
  ]);

  Future<LanGame?> _ask(String ip, [int port = _gamePort]) async {
    try {
      final request = await _http.getUrl(Uri.parse('http://$ip:$port/info'));
      final response = await request.close().timeout(
        const Duration(seconds: 1),
      );
      if (response.statusCode != HttpStatus.ok ||
          response.contentLength > 1024) {
        return null;
      }
      final body = await utf8
          .decodeStream(response)
          .timeout(const Duration(seconds: 1));
      return _parseGame(body, ip);
    } on Exception {
      return null;
    }
  }

  Future<void> stop() async {
    _stopped = true;
    _tick?.cancel();
    _asking?.close();
    _listening?.close();
    _asking = _listening = null;
    _http.close(force: true);
    await _MulticastLock.release();
  }
}
