import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/net/signaling_client.dart';

// The server is a package of its own, so it can be deployed without Flutter.
// ignore: avoid_relative_lib_imports
import '../../tool/signaling_server/lib/signaling_server.dart';

void main() {
  late SignalingServer server;
  late Directory folder;

  /// Errors nobody handled. In the real server any of these ends the process.
  final uncaught = <Object>[];

  setUp(() async {
    uncaught.clear();
    folder = await Directory.systemTemp.createTemp('signaling_test');
    final web = Directory('${folder.path}/web')..createSync();
    File('${web.path}/index.html').writeAsStringSync('<html>game</html>');
    File('${web.path}/main.dart.js').writeAsStringSync('main()');
    File('${folder.path}/secret.txt').writeAsStringSync('top secret');
    final started = Completer<SignalingServer>();
    runZonedGuarded(
      () => SignalingServer.start(
        address: InternetAddress.loopbackIPv4,
        port: 0,
        webRoot: web.path,
        expireAfter: const Duration(milliseconds: 200),
      ).then(started.complete),
      (error, _) => uncaught.add(error),
    );
    server = await started.future;
  });

  tearDown(() async {
    await server.close();
    await folder.delete(recursive: true);
  });

  String url() => 'ws://127.0.0.1:${server.port}/peerjs';

  Future<SignalingClient> connect(String id, [String token = 'token']) =>
      SignalingClient.connect(url: url(), id: id, token: token);

  Future<WebSocket> rawPeer(String id) =>
      WebSocket.connect('${url()}?key=peerjs&id=$id&token=t');

  /// Sends [target] exactly as written, which HTTP clients would tidy up.
  Future<String> rawGet(String target) async {
    final socket = await Socket.connect('127.0.0.1', server.port);
    socket.write(
      'GET $target HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n',
    );
    final reply = await utf8
        .decodeStream(socket)
        .timeout(const Duration(seconds: 3), onTimeout: () => 'no answer');
    socket.destroy();
    return reply;
  }

  Future<void> expectAlive() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(uncaught, isEmpty, reason: 'would have crashed the server');
    expect(await rawGet('/health'), startsWith('HTTP/1.1 200'));
  }

  group('introducing peers', () {
    test('messages reach the addressed peer with the true sender', () async {
      final a = await connect('a');
      final b = await connect('b');
      final received = StreamIterator(a.messages);
      b.send('OFFER', 'a', {'sdp': 'one'});
      b.send('CANDIDATE', 'a', {'candidate': 'two'});
      for (final (type, payload) in [
        ('OFFER', {'sdp': 'one'}),
        ('CANDIDATE', {'candidate': 'two'}),
      ]) {
        expect(await received.moveNext(), isTrue);
        final message = received.current;
        expect((message.type, message.from), (type, 'b'));
        expect(message.payload, payload);
      }
      await received.cancel();
      a.close();
      b.close();
    });

    test('a sender cannot pretend to be somebody else', () async {
      final a = await connect('a');
      final evil = await rawPeer('evil');
      evil.add(
        jsonEncode({
          'type': 'OFFER',
          'src': 'friend',
          'dst': 'a',
          'payload': {'sdp': 'x'},
        }),
      );
      expect((await a.messages.first).from, 'evil');
      a.close();
      await evil.close();
    });

    test('an offer to an unknown room expires', () async {
      final guest = await connect('guest');
      guest.send('OFFER', 'nobody', {'sdp': 'x'});
      expect((await guest.messages.first).type, 'EXPIRE');
      guest.close();
    });

    test('an offer waits a moment for a host that is reconnecting', () async {
      final guest = await connect('guest');
      guest.send('OFFER', 'host', {'sdp': 'x'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final host = await connect('host');
      expect((await host.messages.first).from, 'guest');
      guest.close();
      host.close();
    });

    test('an id is taken until its owner leaves', () async {
      final first = await connect('room', 'mine');
      await expectLater(
        connect('room', 'other'),
        throwsA(
          isA<SignalingException>().having(
            (e) => e.error,
            'error',
            SignalingError.idTaken,
          ),
        ),
      );
      // The owner may replace its own dead connection.
      final again = await connect('room', 'mine');
      await first.done;
      again.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(server.peerCount, 0);
      final next = await connect('room', 'other');
      next.close();
    });

    test('invalid ids are refused', () async {
      for (final id in ['', 'a b', '../x', 'x' * 65, 'é']) {
        await expectLater(
          connect(id),
          throwsA(isA<SignalingException>()),
          reason: '"$id"',
        );
      }
    });

    test('an unreachable broker is reported, not thrown at random', () async {
      for (final url in [
        'ws://127.0.0.1:1/peerjs',
        'http://127.0.0.1/peerjs',
        'nonsense',
        '',
        'ws://',
      ]) {
        await expectLater(
          SignalingClient.connect(url: url, id: 'a', token: 't'),
          throwsA(isA<SignalingException>()),
          reason: '"$url"',
        );
      }
    });
  });

  group('hostile input does not take the server down', () {
    test('garbage messages', () async {
      final peer = await rawPeer('peer');
      for (final text in [
        'hello', '[]', 'null', '7', '{"type":7}', '{"type":"OFFER"}', //
        '{"type":"OFFER","dst":5}', '{"type":"OFFER","dst":null}', //
        '{"type":"SHUTDOWN","dst":"peer"}', '{"type":"OPEN","dst":"peer"}', //
      ]) {
        peer.add(text);
      }
      await expectAlive();
      await peer.close();
    });

    test('an offer from a peer that was cut off before it expired', () async {
      final peer = await rawPeer('peer');
      peer.listen(null);
      peer.add(jsonEncode({'type': 'OFFER', 'dst': 'nobody', 'payload': {}}));
      // Too much data: the server closes the connection itself.
      peer.add('x' * 70000);
      await expectAlive();
    });

    test('messages for a peer that is being cut off', () async {
      final victim = await Socket.connect('127.0.0.1', server.port);
      // A client that never answers the closing handshake.
      victim
        ..listen(null, onError: (_) {})
        ..write(
          'GET /peerjs?id=victim&token=t HTTP/1.1\r\nHost: x\r\n'
          'Upgrade: websocket\r\nConnection: Upgrade\r\n'
          'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n'
          'Sec-WebSocket-Version: 13\r\n\r\n',
        );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      // A masked binary frame, which the server answers by closing.
      victim.add([0x82, 0x81, 0, 0, 0, 0, 1]);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final sender = await connect('sender');
      sender.send('OFFER', 'victim', {'sdp': 'x'});
      await expectAlive();
      victim.destroy();
      sender.close();
    });

    test('floods are cut off', () async {
      final peer = await rawPeer('peer');
      for (var i = 0; i < 400; i++) {
        peer.add('{"type":"HEARTBEAT"}');
      }
      await peer.drain<void>().timeout(const Duration(seconds: 3));
      expect(peer.closeCode, WebSocketStatus.policyViolation);
      await expectAlive();
    });

    test('broken escapes in addresses', () async {
      for (final target in ['/%zz', '/%FF', '/?id=%zz', '/%00', '/a%00.js']) {
        await rawGet(target);
      }
      for (final query in ['id=%zz&token=t', 'id=%FF&token=t']) {
        final socket = await Socket.connect('127.0.0.1', server.port);
        socket
          ..listen(null, onError: (_) {})
          ..write(
            'GET /peerjs?$query HTTP/1.1\r\nHost: x\r\n'
            'Upgrade: websocket\r\nConnection: Upgrade\r\n'
            'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n'
            'Sec-WebSocket-Version: 13\r\n\r\n',
          );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        socket.destroy();
      }
      await expectAlive();
    });
  });

  group('serving the web build', () {
    test('files, the start page and what does not exist', () async {
      expect(await rawGet('/'), endsWith('<html>game</html>'));
      expect(await rawGet('/table/42'), endsWith('<html>game</html>'));
      final script = await rawGet('/main.dart.js');
      expect(script, contains('text/javascript'));
      expect(script, endsWith('main()'));
      expect(await rawGet('/missing.js'), startsWith('HTTP/1.1 404'));
    });

    test('nothing outside the folder', () async {
      for (final target in [
        '/../secret.txt',
        '/%2e%2e/secret.txt',
        '/..%2Fsecret.txt',
        '/%2e%2e%2fsecret.txt',
        '/x/..%2F..%2Fsecret.txt',
        '/..%5Csecret.txt',
        '//../secret.txt',
      ]) {
        final reply = await rawGet(target);
        expect(reply, isNot(contains('top secret')), reason: target);
      }
    });
  });
}
