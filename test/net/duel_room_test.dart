import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/blackjack/duel.dart';
import 'package:war_house/core/blackjack/duel_config.dart';
import 'package:war_house/core/bots/bot_profile.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/room_rules.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/game/duel_session.dart';
import 'package:war_house/game/game_session.dart';
import 'package:war_house/game/table_host.dart';
import 'package:war_house/net/peer_link.dart';
import 'package:war_house/net/room_client.dart';
import 'package:war_house/net/room_server.dart';

import '../support/raw_guest.dart';

/// A blackjack duel through a real room, connected in memory.
void main() {
  late RoomServer server;

  Future<void> settle([int ms = 20]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  Future<RoomClient> join(String name) => RoomClient.join(
    dial: () async {
      final (near, far) = MemoryLink.pair();
      server.admit(far);
      return near;
    },
    me: PlayerInfo(id: name, name: name, avatar: 'frog'),
    key: keyOf(name),
  );

  setUp(
    () => server = RoomServer(
      me: const PlayerInfo(id: 'me', name: 'Host', avatar: 'lion'),
      roomName: 'Duel',
      config: const DuelConfig(rounds: 5, turnSeconds: 0),
      pacing: Pacing.instant,
    ),
  );
  tearDown(() => server.close());

  void step(DuelSession s) {
    final view = s.view;
    if (!(view.me?.isDeciding ?? false)) return;
    if (view.phase == DuelPhase.betting) {
      s.bet(DuelConfig.minBet);
    } else {
      s.act(DuelMove.stand);
    }
  }

  test('the lobby says what is played, for two people only', () async {
    server.addBot(BotProfile.all.first);
    server.setConfig(const GameConfig());
    final guest = await join('Ann');
    expect(guest.lobby.game, GameKind.blackjack);
    expect(guest.lobby.config, const DuelConfig(rounds: 5, turnSeconds: 0));
    expect(guest.lobby.players, hasLength(2));
    expect(guest.lobby.isFull, isTrue);
    await expectLater(join('Bob'), throwsA(anything));
    await guest.leave();
  });

  test('a duel to the end, and a rematch', () async {
    final guest = await join('Ann');
    for (var game = 0; game < 2; game++) {
      final host = server.startGame() as DuelSession;
      final session = await guest.gameStarted as DuelSession;
      await settle();
      expect(session.view.isOver, isFalse);
      expect(session.view.hero, 1);
      for (var i = 0; !session.view.isOver; i++) {
        expect(i, lessThan(500));
        step(host);
        step(session);
        await settle(2);
      }
      expect(session.view.round, 5);
      expect(session.view.winner, host.view.winner);
      expect(
        [for (final s in session.view.seats) s.chips],
        [for (final s in host.view.seats) s.chips],
      );
    }
    await guest.leave();
  });

  test('reactions reach the other side', () async {
    final guest = await join('Ann');
    final host = server.startGame() as DuelSession;
    await guest.gameStarted;
    final seen = <String>[];
    host.updates.listen((u) => seen.addAll([for (final e in u.emotes) e.id]));
    (await guest.gameStarted).sendEmote('wow');
    await settle();
    expect(seen, ['wow']);
    await guest.leave();
  });

  test('when the guest leaves, the host has won', () async {
    final guest = await join('Ann');
    final host = server.startGame() as DuelSession;
    await guest.gameStarted;
    await guest.leave();
    await settle();
    expect(host.view.isForfeit, isTrue);
    expect(host.view.winner, host.view.hero);
  });

  test('when the host leaves, the guest is told', () async {
    final guest = await join('Ann');
    final host = server.startGame();
    final session = await guest.gameStarted;
    await host.leave();
    await settle();
    expect(session.status, SessionStatus.ended);
    expect(session.endReason, 'The host closed the game.');
  });

  test(
    'nonsense is not obeyed, and too much of it is shown the door',
    () async {
      final eve = RawGuest.connect(server)..hello('Eve');
      await settle();
      final host = server.startGame() as DuelSession;
      await settle();
      eve
        ..send({'k': 'bet', 'q': 0, 'n': 999999})
        ..send({'k': 'bet', 'q': 0, 'n': -50})
        ..send({'k': 'move', 'q': 0, 'm': 'hit'});
      await settle();
      expect(host.view.far.isReady, isFalse);
      expect(eve.closed, isFalse, reason: 'late moves are honest mistakes');
      for (final m in <Map<String, Object?>>[
        {'k': 'bet', 'q': 0, 'n': 'all'},
        {'k': 'move', 'q': 0, 'm': 'cheat'},
        {'k': 'move', 'q': 'x', 'm': 'hit'},
        {'k': 'act', 'q': 0},
        {'k': 'emote', 'id': '<b>'},
      ]) {
        eve.send(m);
      }
      await settle(400);
      expect(eve.closed, isTrue);
    },
  );
}
