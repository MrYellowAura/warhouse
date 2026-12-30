import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/room_rules.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/core/truce/seal.dart';
import 'package:war_house/core/truce/truce.dart';
import 'package:war_house/core/truce/truce_config.dart';
import 'package:war_house/core/truce/truce_view.dart';
import 'package:war_house/game/table_host.dart';
import 'package:war_house/game/truce_session.dart';
import 'package:war_house/net/peer_link.dart';
import 'package:war_house/net/room.dart';
import 'package:war_house/net/room_client.dart';
import 'package:war_house/net/room_server.dart';

import '../support/raw_guest.dart';

/// The Truce through a real room, connected in memory.
void main() {
  late RoomServer server;
  final links = <String, MemoryLink>{};

  Future<RoomClient> join(String name) => RoomClient.join(
    dial: () async {
      final (near, far) = MemoryLink.pair();
      server.admit(far);
      return links[name] = near;
    },
    me: PlayerInfo(id: name, name: name, avatar: 'frog'),
    key: keyOf(name),
    retryDelays: const [Duration(milliseconds: 60)],
  );

  void open(TruceConfig config, {Pacing? pacing = Pacing.instant}) {
    server = RoomServer(
      me: const PlayerInfo(id: 'me', name: 'Host', avatar: 'lion'),
      roomName: 'Bunker',
      config: config,
      pacing: pacing,
    );
    addTearDown(server.close);
  }

  Future<void> playOut(
    List<TruceSession> all,
    TruceChoice Function(int seat, int round) card,
  ) async {
    for (var i = 0; !all.every((s) => s.view.isOver); i++) {
      expect(i, lessThan(3000));
      for (final s in all) {
        if (s.view.phase == TrucePhase.choosing && s.chosen == null) {
          s.choose(card(s.view.hero, s.view.round));
        }
      }
      await settle(1);
    }
    await settle();
  }

  test('a duel of random length, and a rematch', () async {
    open(const TruceConfig(random: true));
    final guest = await join('Ann');
    expect(guest.lobby.game, GameKind.truce);
    expect(guest.lobby.isFull, isTrue);
    final matches = <String>{};
    for (var game = 0; game < 2; game++) {
      final host = server.startGame() as TruceSession;
      final session = await guest.gameStarted as TruceSession;
      await settle();
      expect(session.view.round, 1);
      expect(matches.add(session.view.match), isTrue);
      session.say('  I will\nshare  ');
      await settle();
      expect(host.view.seats[1].said, 'I will share');
      await playOut([
        host,
        session,
      ], (seat, _) => seat == 0 ? TruceChoice.share : TruceChoice.betray);
      expect(session.foulPlay, isNull);
      expect(host.foulPlay, isNull);
      expect(session.view.history.length, greaterThanOrEqualTo(3));
      expect(session.view.winners, [1]);
      expect(
        fingerprint(session.view.match, session.view.history),
        fingerprint(host.view.match, host.view.history),
      );
    }
    await guest.leave();
  });

  for (final n in [4, 7, 8]) {
    test('a War Council of $n', () async {
      open(const TruceConfig(council: true, rounds: 10));
      final guests = [for (var i = 1; i < n; i++) await join('G$i')];
      final all = <TruceSession>[server.startGame() as TruceSession];
      for (final g in guests) {
        all.add(await g.gameStarted as TruceSession);
      }
      await playOut(all, (seat, round) => TruceChoice.values[seat * round % 2]);
      expect({
        for (final s in all) fingerprint(s.view.match, s.view.history),
      }, hasLength(1));
      for (final s in all) {
        expect(s.foulPlay, isNull);
        expect(s.view.history, hasLength(10));
        expect(s.view.endedEarly, isFalse);
      }
    });
  }

  test('a War Council needs four', () async {
    open(const TruceConfig(council: true));
    await join('Ann');
    await join('Bob');
    expect(server.startGame, throwsA(isA<RoomException>()));
    // Three people cannot be squeezed into a duel.
    server.setConfig(const TruceConfig());
    expect((server.lobby.config as TruceConfig).council, isTrue);
  });

  test('a lost connection comes back with the locked card', () async {
    open(const TruceConfig());
    final guest = await join('Ann');
    final host = server.startGame() as TruceSession;
    final session = await guest.gameStarted as TruceSession;
    await settle();
    session.choose(TruceChoice.betray);
    await settle();
    await links['Ann']!.close();
    await settle();
    expect(host.view.isPaused, isTrue);
    host.choose(TruceChoice.share);
    expect(host.chosen, isNull);
    await settle(150);
    expect(host.view.isPaused, isFalse);
    host.choose(TruceChoice.share);
    await settle();
    expect(host.view.history.single.choices, [
      TruceChoice.share,
      TruceChoice.betray,
    ]);
    expect([host.foulPlay, session.foulPlay], [null, null]);
    await guest.leave();
  });

  test('nobody joins a running match', () async {
    open(const TruceConfig(council: true));
    for (final n in ['Ann', 'Bob', 'Cid']) {
      await join(n);
    }
    server.startGame();
    await expectLater(
      join('Dan'),
      throwsA(predicate((e) => '$e' == 'This match has already started.')),
    );
  });

  test('nonsense is not obeyed, and too much of it ends the visit', () async {
    open(const TruceConfig());
    final eve = await RawGuest.join(server, 'Eve');
    final host = server.startGame() as TruceSession;
    await settle();
    final seal = TruceOpening.fresh(TruceChoice.share, random: false);
    // Honest shapes at the wrong time.
    eve
      ..send({'k': 'open', 'q': 1, 'o': seal.toJson()})
      ..send({
        'k': 'lock',
        'q': 7,
        'l': ['a' * 64, null],
      });
    await settle();
    expect(eve.closed, isFalse);
    expect(host.view.seats[1].isLocked, isFalse);
    for (final m in <Map<String, Object?>>[
      {'k': 'lock', 'q': 1, 'l': 'share'},
      {
        'k': 'lock',
        'q': 1,
        'l': ['zz', null],
      },
      {
        'k': 'open',
        'q': 1,
        'o': [9, 'x', null, null],
      },
      {'k': 'say', 'q': 1, 't': 5},
      {'k': 'bet', 'q': 1, 'n': 5},
    ]) {
      eve.send(m);
    }
    await settle(400);
    expect(eve.closed, isTrue);
    expect(host.view.winners, [0]);
  });

  test('a guest never receives a card before all are locked', () async {
    open(const TruceConfig(random: true));
    final eve = await RawGuest.join(server, 'Eve');
    final host = server.startGame() as TruceSession;
    await settle();
    host.choose(TruceChoice.betray);
    await settle();
    final view = eve.of('table').last['view']! as Map;
    expect((view['s'] as List)[0], containsPair('lk', true));
    expect(view.containsKey('l') || view.containsKey('o'), isFalse);
    expect(view['h'], isEmpty);
  });
}
