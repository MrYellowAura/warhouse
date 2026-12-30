import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/game/table_session.dart';
import 'package:war_house/net/multiplayer.dart';

// The server is a package of its own, so it can be deployed without Flutter.
// ignore: avoid_relative_lib_imports
import '../../tool/signaling_server/lib/signaling_server.dart';
import '../support/fake_webrtc.dart';
import '../support/host_game.dart';
import '../support/raw_guest.dart';
import '../support/table_players.dart';

/// Room codes, with the real signaling server and a stand-in for WebRTC.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SignalingServer broker;
  late FakeWebRtc webRtc;
  final rooms = <HostedRoom>[];

  Future<SignalingServer> startBroker([int port = 0]) => SignalingServer.start(
    address: InternetAddress.loopbackIPv4,
    port: port,
    expireAfter: const Duration(milliseconds: 200),
  );

  setUp(() async {
    // The test binding blocks the network unless told otherwise.
    HttpOverrides.global = null;
    webRtc = FakeWebRtc.install();
    broker = await startBroker();
  });

  tearDown(() async {
    for (final room in rooms) {
      await room.close();
    }
    rooms.clear();
    webRtc.uninstall();
    await broker.close();
  });

  String url() => 'ws://127.0.0.1:${broker.port}/peerjs';

  Future<HostedRoom> host({String? signalingUrl}) async {
    final room = await Multiplayer.host(
      me: person('me'),
      roomName: 'Online room',
      config: const GameConfig(turnSeconds: 0, speed: GameSpeed.fast),
      lan: false,
      signalingUrl: signalingUrl ?? url(),
    );
    rooms.add(room);
    return room;
  }

  Future<void> until(bool Function() condition, [int seconds = 10]) async {
    final watch = Stopwatch()..start();
    while (!condition()) {
      if (watch.elapsed.inSeconds >= seconds) fail('waited $seconds seconds');
      await settle(10);
    }
  }

  Future<HostedRoom> readyRoom() async {
    final room = await host();
    await until(() => room.online == OnlineState.ready);
    return room;
  }

  Future<JoinedRoom> join(String code, [String name = 'Ann']) =>
      Multiplayer.joinOnline(me: person(name), code: code, signalingUrl: url());

  Matcher throwsRoomException(String text) => throwsA(
    isA<RoomException>().having((e) => e.message, 'message', contains(text)),
  );

  /// A peer that speaks to the broker directly, to see what is really sent.
  Future<(WebSocket, List<Map<String, Object?>>)> rawPeer(String id) async {
    final socket = await WebSocket.connect('${url()}?id=$id&token=t');
    final messages = <Map<String, Object?>>[];
    socket.listen(
      (data) =>
          messages.add(jsonDecode(data as String) as Map<String, Object?>),
    );
    return (socket, messages);
  }

  test('a code is short, unambiguous and becomes ready', () async {
    final room = await host();
    expect(room.online, OnlineState.connecting);
    expect(room.lobby.roomCode, matches(RegExp(r'^[2-9A-HJKMNP-Z]{6}$')));
    expect(room.lanAddresses, isEmpty);
    await until(() => room.online == OnlineState.ready);
    expect(room.onlineProblem, isEmpty);
  });

  test('friends join with the code however they type it, and play', () async {
    final room = await readyRoom();
    final code = room.lobby.roomCode;
    final sloppy =
        ' ${code.substring(0, 3).toLowerCase()}-${code.substring(3)} ';
    final ann = await join(sloppy);
    expect(ann.lobby.players, hasLength(2));
    final bob = await join(code, 'Bob');
    expect(bob.lobby.players, hasLength(3));
    expect(bob.lobby.roomCode, code);

    final session = room.startGame() as TableSession;
    autoPlay(session);
    final annSession = await ann.gameStarted as TableSession;
    final bobSession = await bob.gameStarted as TableSession;
    autoPlay(annSession);
    autoPlay(bobSession);
    expect(session.roomCode, code);
    await until(() => annSession.view.board.length == 5, 25);
    expect(annSession.view.handNumber, 1);
    expect(bobSession.view.hero!.cards, hasLength(2));

    await session.leave();
    await until(() => annSession.status == SessionStatus.ended);
    expect(annSession.endReason, 'The host closed the game.');
    await until(() => webRtc.open == 0);
  });

  test('a lost connection is made again through the broker', () async {
    final room = await readyRoom();
    final ann = await join(room.lobby.roomCode);
    final id = ann.playerId;
    webRtc.cutAll();
    await until(() => !room.lobby.players.last.connected);
    await until(() => room.lobby.players.last.connected);
    expect(room.lobby.players, hasLength(2));
    expect(room.lobby.players.last.info.id, id);
    await ann.leave();
  });

  test('the host coming back online after losing the broker', () async {
    final room = await readyRoom();
    final code = room.lobby.roomCode;
    final ann = await join(code);
    final port = broker.port;
    await broker.close();
    await until(() => room.online != OnlineState.ready);
    expect(
      room.lobby.players.last.connected,
      isTrue,
      reason: 'the game does not need the broker',
    );
    broker = await startBroker(port);
    await until(() => room.online == OnlineState.ready, 15);
    expect(room.lobby.roomCode, code, reason: 'friends already have it');
    final bob = await join(code, 'Bob');
    expect(bob.lobby.players, hasLength(3));
    await ann.leave();
    await bob.leave();
  });

  test('problems are explained', () async {
    await expectLater(join('ABC'), throwsRoomException('6 letters'));
    await expectLater(join('ABCDE0'), throwsRoomException('6 letters'));
    await expectLater(join('ABCDEF'), throwsRoomException('no open room'));
    await expectLater(
      Multiplayer.joinOnline(
        me: person('Ann'),
        code: 'ABCDEF',
        signalingUrl: 'ws://127.0.0.1:1/peerjs',
      ),
      throwsRoomException('matchmaking server cannot be reached'),
    );
    expect(webRtc.open, 0, reason: 'failed attempts clean up');

    final room = await host(signalingUrl: 'ws://127.0.0.1:1/peerjs');
    await until(() => room.online == OnlineState.failed);
    expect(room.onlineProblem, contains('cannot be reached'));
  });

  test('a room needs some way in', () async {
    await expectLater(
      Multiplayer.host(
        me: person('me'),
        roomName: 'Room',
        config: const GameConfig(),
        lan: false,
        internet: false,
      ),
      throwsRoomException('at least one way'),
    );
  });

  // The public PeerJS broker silently drops anything that does not look exactly
  // like a PeerJS data connection.
  group('messages have the shape of PeerJS', () {
    void expectCandidate(Map<String, Object?> message, Object? connectionId) {
      expect(message['payload'], {
        'candidate': {
          'candidate': startsWith('candidate of '),
          'sdpMid': '0',
          'sdpMLineIndex': 0,
        },
        'type': 'data',
        'connectionId': connectionId,
      });
    }

    test('what a guest sends', () async {
      final (socket, messages) = await rawPeer('war-house-abcdef');
      final attempt = join('ABCDEF');
      attempt.ignore();
      await until(() => messages.length >= 3);
      expect(
        [for (final m in messages) m['type']],
        ['OPEN', 'OFFER', 'CANDIDATE'],
      );
      final offer = messages[1]['payload']! as Map<String, Object?>;
      final id = offer['connectionId']! as String;
      expect(id, startsWith('dc_'));
      expect(offer, {
        'sdp': {'type': 'offer', 'sdp': startsWith('offer of ')},
        'type': 'data',
        'connectionId': id,
        'label': id,
        'reliable': true,
        'serialization': 'raw',
      });
      expectCandidate(messages[2], id);
      await socket.close();
    }, timeout: const Timeout(Duration(seconds: 40)));

    test('what a host answers', () async {
      final room = await readyRoom();
      final (socket, messages) = await rawPeer('some-guest');
      // Any connection the fake knows will do as the other side.
      final (other, offers) = await rawPeer('war-house-abcdef');
      join('ABCDEF').ignore();
      await until(() => offers.length >= 2);
      socket.add(
        jsonEncode({
          'type': 'OFFER',
          'dst': 'war-house-${room.lobby.roomCode.toLowerCase()}',
          'payload': offers[1]['payload'],
        }),
      );
      await until(() => messages.length >= 3);
      final id = (offers[1]['payload']! as Map)['connectionId'];
      final byType = {for (final m in messages) m['type']: m};
      expect(byType['ANSWER']!['payload'], {
        'sdp': {'type': 'answer', 'sdp': startsWith('answer of ')},
        'type': 'data',
        'connectionId': id,
      });
      expectCandidate(byType['CANDIDATE']!, id);
      await socket.close();
      await other.close();
    }, timeout: const Timeout(Duration(seconds: 40)));
  });

  test('broken offers do not close the room to others', () async {
    final room = await readyRoom();
    final hostId = 'war-house-${room.lobby.roomCode.toLowerCase()}';
    final (socket, _) = await rawPeer('evil');
    for (final payload in <Object?>[
      null, 'x', <String, Object?>{}, {'sdp': 5}, //
      {
        'sdp': {'sdp': 'rubbish'},
        'connectionId': 'x',
      }, //
      {
        'sdp': {'type': 'offer', 'sdp': 'offer of pc999'},
        'connectionId': 'x',
      },
    ]) {
      for (final type in ['OFFER', 'CANDIDATE', 'ANSWER', 'LEAVE']) {
        socket.add(
          jsonEncode({'type': type, 'dst': hostId, 'payload': payload}),
        );
      }
    }
    await settle(200);
    final ann = await join(room.lobby.roomCode);
    expect(ann.lobby.players, hasLength(2));
    await ann.leave();
    await socket.close();
  });
}
