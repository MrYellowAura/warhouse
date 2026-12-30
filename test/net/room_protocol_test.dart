import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/actions.dart';
import 'package:war_house/core/bots/bot_profile.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/poker_table.dart';
import 'package:war_house/game/table_host.dart';
import 'package:war_house/game/table_session.dart';
import 'package:war_house/net/protocol.dart';
import 'package:war_house/net/room.dart';
import 'package:war_house/net/room_server.dart';

import '../support/host_game.dart';
import '../support/raw_guest.dart';
import '../support/table_players.dart';

/// The host against guests that follow the rules and guests that do not.
void main() {
  late RoomServer server;

  RoomServer open([GameConfig config = const GameConfig(turnSeconds: 0)]) =>
      server = RoomServer(
        me: person('me'),
        roomName: 'Test room',
        config: config,
        pacing: Pacing.instant,
      );

  tearDown(() => server.close());

  List<String> names() => [for (final p in server.lobby.players) p.info.name];

  group('joining', () {
    test('a guest gets an id and everybody sees them', () async {
      open();
      final ann = await RawGuest.join(server, 'Ann');
      final bob = await RawGuest.join(server, 'Bob');
      expect(ann.id, isNot(bob.id));
      expect(names(), ['Player me', 'Ann', 'Bob']);
      final lobby = Protocol.lobbyFromJson(
        ann.of('lobby').last['lobby']! as Map<String, Object?>,
      );
      expect([for (final p in lobby.players) p.info.name], names());
      expect(lobby.players.first.isHost, isTrue);
    });

    test('a full room refuses with a reason', () async {
      open(const GameConfig(maxSeats: 2));
      await RawGuest.join(server, 'Ann');
      final bob = await RawGuest.join(server, 'Bob');
      expect(bob.welcomed, isFalse);
      expect(bob.rejection, 'This table is full.');
      await settle(400);
      expect(bob.closed, isTrue);
      expect(server.lobby.players, hasLength(2));
    });

    test('other versions are refused with a reason', () async {
      open();
      for (final version in [0, 1, 3, '2', null, 1.5]) {
        final guest = RawGuest.connect(server)..hello('Old', version: version);
        await settle();
        expect(guest.welcomed, isFalse, reason: '$version');
        expect(guest.rejection, contains('versions'), reason: '$version');
      }
      expect(server.lobby.players, hasLength(1));
    });

    test('bad keys are refused', () async {
      open();
      for (final key in ['', 'short', 'x' * 129]) {
        final guest = RawGuest.connect(server)..hello('Eve', key: key);
        await settle();
        expect(guest.welcomed, isFalse, reason: '"$key"');
      }
      final guest = RawGuest.connect(server)
        ..send({'k': 'hello', 'v': Protocol.version, 'key': 12345678901234567});
      await settle();
      expect(guest.welcomed, isFalse);
    });

    test('names are cleaned, shortened and made unique', () async {
      open();
      for (final name in [
        'Ann',
        'ann',
        'A very long name indeed',
        '  \u202Eevil\u0000\n name ',
        '',
        '\u200B\u200B',
        '\u{1F0A1}' * 30,
      ]) {
        await RawGuest.join(server, name.isEmpty ? '' : name);
      }
      final all = names().skip(1).toList();
      expect(all.first, 'Ann');
      expect(all.toSet(), hasLength(all.length));
      for (final name in all) {
        expect(name.runes.length, inInclusiveRange(1, 14));
        expect(name, isNot(matches(RegExp(r'[\u0000-\u001F\u200B\u202E]'))));
      }
    });

    test('a guest cannot pose as the host, a bot or another id', () async {
      open();
      final eve = RawGuest.connect(server)
        ..send({
          'k': 'hello',
          'v': Protocol.version,
          'key': keyOf('eve'),
          'name': 'Eve',
          'avatar': '../../secret',
          'id': 'host',
          'bot': true,
          'host': true,
        });
      await settle();
      final player = server.lobby.players.last;
      expect(player.info.id, isNot('host'));
      expect(player.info.isBot, isFalse);
      expect(player.isHost, isFalse);
      expect(player.info.avatar, 'panda');
      expect(eve.id, player.info.id);
    });

    test('a new guest joins a running cash game for the next hand', () async {
      open();
      await RawGuest.join(server, 'Ann');
      server.startGame();
      await settle();
      final bob = await RawGuest.join(server, 'Bob');
      expect(bob.welcomed, isTrue);
      expect(bob.view.heroSeat, 2);
      expect(bob.view.hero!.inHand, isFalse);
    });

    test('a running tournament takes no new guests', () async {
      open(const GameConfig(format: GameFormat.tournament, turnSeconds: 0));
      await RawGuest.join(server, 'Ann');
      server.startGame();
      final bob = await RawGuest.join(server, 'Bob');
      expect(bob.rejection, contains('already started'));
    });
  });

  group('hostile guests', () {
    test('nonsense is ignored, and too much of it ends the link', () async {
      open();
      final good = await RawGuest.join(server, 'Ann');
      for (final text in [
        '', '{', 'null', '[]', '"hello"', '{"k":7}', '{"k":"nope"}', //
        '{"k":"act"}', '{"k":"act","a":{"t":"raise"},"q":1}', //
        '{"k":"act","a":{"t":"fold"},"q":"1"}', //
        '{"k":"emote","id":"<script>"}', '{"k":"emote","id":7}', //
        '{"k":"hello","v":1,"key":"${'h' * 32}"}', //
      ]) {
        final eve = await RawGuest.join(server, 'Eve');
        for (var i = 0; i < 5; i++) {
          eve.link.send(text);
        }
        await settle();
        expect(eve.rejection, contains('invalid data'), reason: text);
      }
      expect(names(), ['Player me', 'Ann']);
      good.send({'k': 'ping'});
      await settle();
      expect(good.of('pong'), hasLength(1));
    });

    test('a huge message ends the link', () async {
      open();
      final eve = await RawGuest.join(server, 'Eve');
      eve.link.send('{"k":"ping","x":"${'x' * 5000}"}');
      await settle();
      expect(eve.rejection, contains('too much data'));
      expect(server.lobby.players, hasLength(1));
    });

    test('a flood ends the link, a busy player is left alone', () async {
      open();
      final busy = await RawGuest.join(server, 'Ann');
      for (var i = 0; i < 40; i++) {
        busy.send({'k': 'ping'});
      }
      final eve = await RawGuest.join(server, 'Eve');
      for (var i = 0; i < 500; i++) {
        eve.send({'k': 'ping'});
      }
      await settle();
      expect(busy.rejection, isNull);
      expect(eve.rejection, contains('too much data'));
      expect(eve.of('pong').length, lessThan(70));
    });

    test('nobody can be reached before saying hello', () async {
      open();
      await RawGuest.join(server, 'Ann');
      server.startGame();
      await settle();
      final seq = server.lobby;
      final eve = RawGuest.connect(server)
        ..send({'k': 'act', 'a': PlayerAction.fold.toJson(), 'q': 99})
        ..send({'k': 'rebuy'})
        ..send({'k': 'ping'});
      await settle();
      expect(eve.received, isEmpty, reason: 'nothing to learn either');
      expect(server.lobby.players.length, seq.players.length);
    });

    test('only a limited number of links is accepted', () async {
      open();
      final links = [for (var i = 0; i < 40; i++) RawGuest.connect(server)];
      await settle();
      expect(links.where((l) => l.closed), hasLength(16));
    });

    test('acting for another seat only ever plays the own seat', () async {
      open();
      final ann = await RawGuest.join(server, 'Ann');
      final bob = await RawGuest.join(server, 'Bob');
      final session = server.startGame() as TableSession;
      await settle();
      final turn = session.view.seats[session.view.toAct]!.player.id;
      final others = {ann.id: ann, bob.id: bob}..remove(turn);
      for (final other in others.values) {
        other.send({
          'k': 'act',
          'a': {'t': 'fold'},
          'q': 1 << 40,
          'id': turn,
          'seat': session.view.toAct,
          'player': turn,
        });
      }
      await settle();
      expect(session.view.seats[session.view.toAct]!.player.id, turn);
      expect(session.view.seats.nonNulls.where((s) => s.folded), isEmpty);
    });

    test('guests cannot use the powers of the host', () async {
      open();
      final ann = await RawGuest.join(server, 'Ann');
      final session = server.startGame() as TableSession;
      await settle();
      for (final kind in ['pause', 'kick', 'remove', 'start']) {
        ann.send({'k': kind, 'v': true, 'seat': 0, 'id': 'host'});
      }
      await settle();
      expect(session.view.paused, isFalse);
      expect(session.view.seats[0], isNotNull);
    });
  });

  test('no message ever carries somebody else\'s hidden cards', () async {
    // Many short games, as a guest who plays faster than a person could is cut
    // off for flooding.
    var hands = 0;
    var checked = 0;
    for (var game = 0; game < 12; game++) {
      open(const GameConfig(turnSeconds: 0, startingStack: 400));
      server.addBot(BotProfile.byId('finn')!);
      final guests = [
        for (final name in ['Ann', 'Bob', 'Cat'])
          await RawGuest.join(server, name),
      ];
      final session = server.startGame() as TableSession;
      autoPlay(session);
      final answered = <RawGuest, int>{};
      while (session.view.handNumber < 8) {
        await settle(0);
        if (session.view.hero!.busted) session.rebuy();
        for (final g in guests) {
          if (g.of('table').isEmpty) continue;
          final view = g.view;
          if (answered[g] == view.seq) continue;
          answered[g] = view.seq;
          if (view.hero!.busted) g.send({'k': 'rebuy'});
          final legal = view.legal;
          if (legal == null) continue;
          final action = legal.canRaise && view.seq % 5 == 0
              ? PlayerAction.raise(legal.minRaiseTo)
              : legal.canCheck
              ? PlayerAction.check
              : PlayerAction.call;
          g.send({'k': 'act', 'q': view.seq, 'a': action.toJson()});
        }
      }
      hands += session.view.handNumber;
      for (final g in guests) {
        expect(g.rejection, isNull);
        checked += _checkSecrets(g, [...guests]..remove(g));
      }
      await server.close();
    }
    expect(hands, greaterThanOrEqualTo(96));
    expect(checked, greaterThan(5000));
  });

  group('the guest list', () {
    test('bye frees the place at once', () async {
      open();
      final ann = await RawGuest.join(server, 'Ann');
      ann.send({'k': 'bye'});
      await settle();
      expect(names(), ['Player me']);
      expect(ann.closed, isTrue);
    });

    test('a removed guest is told why and cannot come back', () async {
      open();
      final ann = await RawGuest.join(server, 'Ann');
      server.remove(ann.id);
      await settle();
      expect(ann.rejection, 'The host removed you from the game.');
      final again = await RawGuest.join(server, 'Ann');
      expect(again.welcomed, isFalse);
      expect(again.rejection, contains('removed you'));
    });

    test('kicking from the table does the same mid-hand', () async {
      open();
      final ann = await RawGuest.join(server, 'Ann');
      final bob = await RawGuest.join(server, 'Bob');
      final session = server.startGame() as TableSession;
      await settle();
      session.kick(
        session.view.seats.indexWhere((s) => s?.player.id == ann.id),
      );
      await settle(50);
      expect(ann.rejection, contains('removed you'));
      expect(names(), isNot(contains('Ann')));
      expect(bob.rejection, isNull);
      expect((await RawGuest.join(server, 'Ann')).welcomed, isFalse);
    });

    test(
      'leaving and rejoining does not refill a stack when rebuys are off',
      () async {
        open(const GameConfig(allowRebuy: false, turnSeconds: 0));
        final ann = await RawGuest.join(server, 'Ann');
        await RawGuest.join(server, 'Bob');
        final session = server.startGame() as TableSession;
        await settle();
        final before = session.view.seats.nonNulls.fold(
          session.view.potTotal,
          (sum, s) => sum + s.stack,
        );
        ann.send({'k': 'bye'});
        await settle();
        final again = await RawGuest.join(server, 'Ann');
        await settle();
        final after = session.view.seats.nonNulls.fold(
          session.view.potTotal,
          (sum, s) => sum + s.stack,
        );
        expect(after, lessThanOrEqualTo(before), reason: '${again.rejection}');
      },
    );

    test('settings never leave somebody without a seat', () async {
      open();
      await RawGuest.join(server, 'Ann');
      await RawGuest.join(server, 'Bob');
      server.setConfig(const GameConfig(maxSeats: 2));
      expect(server.lobby.config.maxSeats, 3);
      server.addBot(BotProfile.byId('finn')!);
      expect(server.lobby.players, hasLength(3), reason: 'no room for a bot');
    });

    test('bots join once and can be removed', () async {
      open();
      final finn = BotProfile.byId('finn')!;
      server
        ..addBot(finn)
        ..addBot(finn);
      expect(server.lobby.players, hasLength(2));
      server.remove('finn');
      expect(server.lobby.players, hasLength(1));
      server
        ..remove('host')
        ..remove('nobody');
      expect(server.lobby.players, hasLength(1));
    });
  });

  group('starting', () {
    test('needs two players', () {
      open();
      expect(server.startGame, throwsA(isA<RoomException>()));
    });

    test('cannot happen twice, nor after closing', () async {
      open();
      server.addBot(BotProfile.byId('finn')!);
      server.startGame();
      expect(server.startGame, throwsA(isA<RoomException>()));
      await server.close();
      expect(server.startGame, throwsA(isA<RoomException>()));
    });

    test('settings are fixed while the game runs', () async {
      open();
      server
        ..addBot(BotProfile.byId('finn')!)
        ..startGame()
        ..setConfig(const GameConfig(bigBlind: 50))
        ..addBot(BotProfile.byId('vera')!);
      expect((server.lobby.config as GameConfig).bigBlind, 20);
      expect(server.lobby.players, hasLength(2));
    });
  });

  group('closing', () {
    test('tells every guest and releases every link', () async {
      open();
      final guests = [
        for (final name in ['Ann', 'Bob']) await RawGuest.join(server, name),
      ];
      final session = server.startGame() as TableSession;
      await settle();
      await session.leave();
      await settle(400);
      expect(session.status, SessionStatus.ended);
      expect(server.isClosed, isTrue);
      for (final guest in guests) {
        expect(guest.rejection, 'The host closed the game.');
        expect(guest.closed, isTrue);
      }
      final late = await RawGuest.join(server, 'Late');
      expect(late.welcomed, isFalse);
      expect(late.closed, isTrue);
    });

    test('a guest leaving mid-hand does not stop the others', () async {
      open();
      final ann = await RawGuest.join(server, 'Ann');
      await RawGuest.join(server, 'Bob');
      final session = server.startGame() as TableSession;
      await settle();
      ann.send({'k': 'bye'});
      await settle();
      expect(server.lobby.players, hasLength(2));
      expect(session.view.phase, isNot(HandPhase.idle));
    });
  });
}

/// Looks through everything [guest] was ever sent for cards or keys of other
/// players. Returns how many hidden hands it found properly hidden.
int _checkSecrets(RawGuest guest, List<RawGuest> others) {
  final shown = <int>{};
  var hidden = 0;
  for (final message in guest.received) {
    if (message['k'] != 'table') {
      expect(jsonEncode(message), isNot(contains('"c":')));
      continue;
    }
    for (final event in (message['ev']! as List).cast<Map>()) {
      if (event['e'] == 'handStarted') shown.clear();
      if (event['e'] == 'cardsRevealed') shown.add(event['s'] as int);
      if (event.containsKey('c')) {
        expect(event['e'], anyOf('cardsRevealed', 'streetDealt'));
      }
    }
    final view = message['view']! as Map;
    for (final seat in (view['seats'] as List).nonNulls.cast<Map>()) {
      if (seat['id'] == guest.id || shown.contains(seat['i'])) continue;
      expect(seat.containsKey('c'), isFalse, reason: jsonEncode(message));
      if (seat['in'] == true) hidden++;
    }
  }
  final everything = guest.raw.join();
  for (final other in others) {
    expect(everything, isNot(contains(keyOf(other.name))));
  }
  return hidden;
}
