import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/poker_table.dart';
import 'package:war_house/game/table_host.dart';
import 'package:war_house/game/table_session.dart';
import 'package:war_house/net/lan_io.dart';
import 'package:war_house/net/protocol.dart';
import 'package:war_house/net/room.dart';
import 'package:war_house/net/room_client.dart';
import 'package:war_house/net/room_server.dart';

import '../support/host_game.dart';
import '../support/raw_guest.dart';
import '../support/table_players.dart';

Future<String> _get(int port, String path) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      Uri.parse('http://127.0.0.1:$port$path'),
    );
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    return '${response.statusCode} $body';
  } on SocketException {
    return 'closed';
  } finally {
    client.close(force: true);
  }
}

/// The port [server] was opened on: the first free one from 45455 on.
Future<int> portOf(RoomServer server) async {
  for (var port = 45455; port < 45463; port++) {
    final info = await _get(port, '/info');
    if (info.contains('"${server.lobby.roomName}"')) return port;
  }
  throw StateError('The room is not open');
}

/// Wi-Fi play over real sockets on this machine. Discovery needs two devices,
/// see `tool/e2e/lan`.
void main() {
  late RoomServer server;
  late int port;
  var rooms = 0;

  setUp(() async {
    server = RoomServer(
      me: person('me'),
      // Unlike any other room on this machine, so that it can be found.
      roomName: 'Room $pid-${rooms++}',
      config: const GameConfig(maxSeats: 3, turnSeconds: 0),
      pacing: Pacing.instant,
      lobbyGrace: const Duration(milliseconds: 500),
    );
    server.addEntrance(await LanEntrance.open(server));
    port = await portOf(server);
  });
  tearDown(() => server.close());

  Future<RoomClient> join(String name) => RoomClient.join(
    dial: () => dialLan('127.0.0.1:$port'),
    me: person(name),
    key: keyOf(name),
  );

  test('three devices play a game, then the host closes', () async {
    final ann = await join('Ann');
    final bob = await join('Bob');
    final host = server.startGame() as TableSession;
    autoPlay(host);
    final sessions = [
      await ann.gameStarted as TableSession,
      await bob.gameStarted as TableSession,
    ];
    sessions.forEach(autoPlay);
    while (host.view.handNumber < 5) {
      await settle(10);
    }
    for (final session in sessions) {
      expect(session.view.handNumber, greaterThanOrEqualTo(4));
      expect(session.view.hero!.cards, hasLength(2));
      expect(session.isHost, isFalse);
      expect(session.isMultiplayer, isTrue);
    }
    await host.leave();
    await settle(600);
    for (final session in sessions) {
      expect(session.status, SessionStatus.ended);
      expect(session.endReason, 'The host closed the game.');
    }
  });

  test('the room is described without secrets', () async {
    await join('Ann');
    final info = await _get(port, '/info');
    expect(info, startsWith('200 '));
    final json = jsonDecode(info.substring(4)) as Map<String, Object?>;
    expect(json, {
      'v': Protocol.version,
      'game': 'poker',
      'room': server.lobby.roomName,
      'host': 'Player me',
      'port': port,
      'players': 2,
      'seats': 3,
      'started': false,
    });
  });

  test('a full room refuses over the network too', () async {
    await join('Ann');
    await join('Bob');
    await expectLater(
      join('Cat'),
      throwsA(
        isA<RoomException>().having(
          (e) => e.message,
          'message',
          'This table is full.',
        ),
      ),
    );
  });

  test('a cable pulled without a goodbye is noticed and forgiven', () async {
    final socket = await WebSocket.connect('ws://127.0.0.1:$port/play');
    socket
      ..listen(null)
      ..add(
        jsonEncode({
          'k': 'hello',
          'v': Protocol.version,
          'key': keyOf('Ann'),
          'name': 'Ann',
          'avatar': 'frog',
        }),
      );
    await settle(100);
    expect(server.lobby.players.last.connected, isTrue);
    await socket.close();
    await settle(100);
    expect(server.lobby.players.last.connected, isFalse);
    final ann = await join('Ann');
    expect(server.lobby.players, hasLength(2));
    expect(server.lobby.players.last.connected, isTrue);
    await ann.leave();
    await settle(100);
    expect(server.lobby.players, hasLength(1));
  });

  test('rubbish from the network does not disturb the room', () async {
    final ann = await join('Ann');
    for (final bytes in [
      utf8.encode('hello?\r\n\r\n'),
      utf8.encode('GET /play HTTP/1.1\r\nHost: x\r\n\r\n'),
      utf8.encode('GET /%FF%zz HTTP/1.1\r\nHost: x\r\n\r\n'),
      utf8.encode(
        'POST /info HTTP/1.1\r\nHost: x\r\nContent-Length: 9\r\n\r\n',
      ),
      List.filled(5000, 0xFF),
    ]) {
      final socket = await Socket.connect('127.0.0.1', port);
      socket.listen(null, onError: (_) {});
      socket.add(bytes);
      await settle(30);
      socket.destroy();
    }
    final binary = await WebSocket.connect('ws://127.0.0.1:$port/play');
    binary.add([1, 2, 3]);
    await binary.drain<void>().timeout(const Duration(seconds: 3));
    expect(await _get(port, '/other'), startsWith('404'));
    expect(await _get(port, '/info'), startsWith('200'));
    expect(server.lobby.players, hasLength(2));
    await ann.leave();
  });

  test('two rooms on one device use different ports', () async {
    final other = RoomServer(
      me: person('other'),
      roomName: 'Second $pid',
      config: const GameConfig(),
    );
    other.addEntrance(await LanEntrance.open(other));
    final otherPort = await portOf(other);
    expect(otherPort, isNot(port));
    final guest = await RoomClient.join(
      dial: () => dialLan('127.0.0.1:$otherPort'),
      me: person('Ann'),
      key: keyOf('Ann'),
    );
    expect(guest.lobby.roomName, 'Second $pid');
    await guest.leave();
    await other.close();
  });

  test('closing frees the port', () async {
    await server.close();
    await settle(350);
    await expectLater(join('Ann'), throwsA(isA<RoomException>()));
  });

  test('addresses are checked before dialling', () async {
    for (final address in [
      '', 'abc', '192.168.1', '1.2.3.4.5', '300.1.1.1', '10.0.0.1:0', //
      '10.0.0.1:70000', '10.0.0.1:', 'http://10.0.0.1', '10.0.0.1/play', //
    ]) {
      await expectLater(
        dialLan(address),
        throwsA(
          isA<RoomException>().having(
            (e) => e.message,
            'message',
            contains('not a valid address'),
          ),
        ),
        reason: '"$address"',
      );
    }
  });

  test('hands stay hidden on the wire', () async {
    final socket = await WebSocket.connect('ws://127.0.0.1:$port/play');
    final messages = <Map<String, Object?>>[];
    socket
      ..listen((m) => messages.add(jsonDecode(m as String)))
      ..add(
        jsonEncode({
          'k': 'hello',
          'v': Protocol.version,
          'key': keyOf('Eve'),
          'name': 'Eve',
          'avatar': 'frog',
        }),
      );
    await settle(50);
    final host = server.startGame() as TableSession;
    await settle(100);
    expect(host.view.phase, HandPhase.betting);
    final seats = [
      for (final m in messages)
        if (m['k'] == 'table')
          ...((m['view']! as Map)['seats'] as List).nonNulls,
    ].cast<Map>();
    expect(seats.where((s) => s['id'] == 'host'), isNotEmpty);
    for (final seat in seats.where((s) => s['id'] == 'host')) {
      expect(seat.containsKey('c'), isFalse);
    }
    await socket.close();
  });
}
