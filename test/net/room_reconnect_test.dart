import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/actions.dart';
import 'package:war_house/core/bots/bot_profile.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/game/table_host.dart';
import 'package:war_house/game/table_session.dart';
import 'package:war_house/net/peer_link.dart';
import 'package:war_house/net/room.dart';
import 'package:war_house/net/room_client.dart';
import 'package:war_house/net/room_server.dart';

import '../support/host_game.dart';
import '../support/raw_guest.dart';
import '../support/table_players.dart';

/// A link on which everything the host says arrives late.
class SlowLink implements PeerLink {
  SlowLink(this._link, this._delay);

  final PeerLink _link;
  final Duration _delay;

  @override
  Stream<String> get messages => _link.messages.asyncMap(
    (message) => Future.delayed(_delay, () => message),
  );

  @override
  void send(String message) => _link.send(message);

  @override
  Future<void> get done => _link.done;

  @override
  Future<void> close() => _link.close();
}

/// Reaches a [RoomServer] in memory, and can be made to fail.
class Network {
  Network(this.server);

  final RoomServer server;
  bool down = false;
  int dials = 0;
  MemoryLink? link;

  /// Waits for this before a new link is handed over.
  Future<void>? gate;

  /// How long answers of the host take.
  Duration? lag;

  Future<PeerLink> dial() async {
    dials++;
    if (down) throw const RoomException('No network.');
    final (guest, host) = MemoryLink.pair();
    await gate;
    server.admit(host);
    link = guest;
    return lag == null ? guest : SlowLink(guest, lag!);
  }

  /// Cuts the current link without a goodbye.
  void cut() => link!.close();
}

void main() {
  late RoomServer server;

  RoomServer open({
    GameConfig config = const GameConfig(turnSeconds: 0),
    Duration grace = const Duration(milliseconds: 400),
  }) => server = RoomServer(
    me: person('me'),
    roomName: 'Room',
    config: config,
    pacing: Pacing.instant,
    lobbyGrace: grace,
    gameGrace: grace,
  );

  tearDown(() => server.close());

  Future<RoomClient> join(
    Network network,
    String name, {
    List<Duration>? retryDelays,
  }) => RoomClient.join(
    dial: network.dial,
    me: PlayerInfo(id: name, name: name, avatar: 'frog'),
    key: keyOf(name),
    retryDelays:
        retryDelays ??
        [for (var i = 0; i < 8; i++) const Duration(milliseconds: 20)],
  );

  LobbyPlayer inLobby(String name) =>
      server.lobby.players.singleWhere((p) => p.info.name == name);

  group('in the waiting room', () {
    test('a guest gets back in by itself and keeps the place', () async {
      open();
      final network = Network(server);
      final ann = await join(network, 'Ann');
      final id = ann.playerId;
      network.cut();
      await settle(5);
      expect(inLobby('Ann').connected, isFalse);
      await settle(100);
      expect(inLobby('Ann').connected, isTrue);
      expect(inLobby('Ann').info.id, id);
      expect(ann.playerId, id);
      expect(network.dials, 2);
      await ann.leave();
    });

    test('a guest who stays away loses the place', () async {
      open(grace: const Duration(milliseconds: 100));
      final network = Network(server);
      final ann = await join(network, 'Ann');
      network
        ..down = true
        ..cut();
      final reason = await ann.closed;
      expect(reason, contains('lost'));
      expect(server.lobby.players, hasLength(1));
    });

    test('being removed ends it, without another attempt', () async {
      open();
      final network = Network(server);
      final ann = await join(network, 'Ann');
      server.remove(ann.playerId);
      expect(await ann.closed, 'The host removed you from the game.');
      await settle(400);
      expect(network.dials, 1);
      await expectLater(
        join(network, 'Ann'),
        throwsA(
          isA<RoomException>().having(
            (e) => e.message,
            'message',
            contains('removed you'),
          ),
        ),
      );
    });

    test('the host closing the room is reported', () async {
      open();
      final ann = await join(Network(server), 'Ann');
      unawaited(server.close());
      expect(await ann.closed, 'The host closed the game.');
    });

    test('a host that cannot be reached is reported', () async {
      open();
      await expectLater(
        join(Network(server)..down = true, 'Ann'),
        throwsA(isA<RoomException>()),
      );
    });
  });

  group('at the table', () {
    /// A running game of the host, Ann and a bot, up to Ann's turn.
    Future<(RoomClient, Network, TableSession, TableSession)> annToAct() async {
      open();
      server.addBot(BotProfile.byId('finn')!);
      final network = Network(server);
      final ann = await join(network, 'Ann');
      final host = server.startGame() as TableSession;
      autoPlay(host);
      final session = await ann.gameStarted as TableSession;
      while (session.view.legal == null) {
        await settle(5);
      }
      return (ann, network, host, session);
    }

    test(
      'losing the link on the own turn keeps seat, cards and turn',
      () async {
        final (ann, network, host, session) = await annToAct();
        final statuses = <SessionStatus>[];
        session.statusChanges.listen(statuses.add);
        final cards = session.view.hero!.cards;
        final hand = session.view.handNumber;
        network.cut();
        await settle(5);
        expect(session.status, SessionStatus.reconnecting);
        expect(
          host.view.seats[session.view.heroSeat]!.connected,
          isFalse,
          reason: 'the others can see it',
        );
        // Pressing a button now must not do anything later.
        session.act(PlayerAction.fold);
        await settle(100);
        expect(statuses, [SessionStatus.reconnecting, SessionStatus.connected]);
        expect(session.view.handNumber, hand);
        expect(session.view.hero!.cards, cards);
        expect(session.view.hero!.folded, isFalse);
        expect(session.view.isHeroTurn, isTrue);

        session.act(
          session.view.legal!.canCheck ? PlayerAction.check : PlayerAction.call,
        );
        await settle();
        expect(host.view.seq, greaterThan(session.view.seq - 1));
        await ann.leave();
      },
    );

    test('the seat is given up after the grace period', () async {
      final (_, network, host, session) = await annToAct();
      network
        ..down = true
        ..cut();
      await settle(700);
      expect(session.status, SessionStatus.ended);
      expect(session.endReason, contains('lost'));
      expect(host.view.seats.nonNulls, hasLength(2));
      expect(server.lobby.players, hasLength(2));
    });

    test('a second connection with the same key replaces the first', () async {
      final (_, _, host, session) = await annToAct();
      final cards = session.view.hero!.cards;
      final other = await join(Network(server), 'Ann');
      final second = await other.gameStarted as TableSession;
      await settle();
      expect(session.status, SessionStatus.ended);
      expect(session.endReason, contains('another window'));
      expect(second.view.hero!.cards, cards);
      expect(host.view.seats.nonNulls, hasLength(3), reason: 'no extra seat');
      session.act(PlayerAction.fold);
      await settle();
      expect(second.view.hero!.folded, isFalse);
      await other.leave();
    });

    test('a guessed key takes a new seat, not somebody else\'s', () async {
      final (ann, _, host, session) = await annToAct();
      final cards = session.view.hero!.cards;
      for (final key in [
        keyOf('Ann').toLowerCase(),
        keyOf('Ann').substring(0, 31),
        '${keyOf('Ann')} ',
        ann.playerId.padRight(16),
      ]) {
        final eve = RawGuest.connect(server)..hello('Eve', key: key);
        await settle();
        if (eve.welcomed) {
          expect(eve.id, isNot(ann.playerId));
          expect(eve.view.hero?.cards, isNull);
          eve.send({'k': 'bye'});
          await settle();
        }
      }
      expect(session.status, SessionStatus.connected);
      expect(session.view.hero!.cards, cards);
      expect(host.view.seats[session.view.heroSeat]!.connected, isTrue);
      await ann.leave();
    });

    test('the host leaving ends the game for connected guests', () async {
      final (_, _, host, session) = await annToAct();
      await host.leave();
      await settle(400);
      expect(session.status, SessionStatus.ended);
      expect(session.endReason, 'The host closed the game.');
      session
        ..act(PlayerAction.fold)
        ..rebuy()
        ..sendEmote('gg');
      await session.leave();
    });

    test('the host leaving during a reconnect ends it as well', () async {
      final (_, network, host, session) = await annToAct();
      network.cut();
      await host.leave();
      await settle(700);
      expect(session.status, SessionStatus.ended);
      expect(session.endReason, isNotEmpty);
    });

    test('leaving while reconnecting really leaves', () async {
      final (_, network, host, session) = await annToAct();
      // The new link is slow to open, and Ann gives up meanwhile.
      final gate = Completer<void>();
      network
        ..gate = gate.future
        ..cut();
      await settle(60);
      expect(session.status, SessionStatus.reconnecting);
      await session.leave();
      gate.complete();
      await settle(700);
      expect(session.status, SessionStatus.ended);
      expect(
        server.lobby.players.where((p) => p.info.name == 'Ann'),
        isEmpty,
        reason: 'the seat must not be held by a player who left',
      );
      expect(host.view.seats.nonNulls, hasLength(2));
    });

    test('leaving while the host is answering really leaves', () async {
      final (_, network, host, session) = await annToAct();
      network
        ..lag = const Duration(milliseconds: 100)
        ..cut();
      await settle(60);
      // The host has already let Ann in, but she does not know it yet.
      expect(inLobby('Ann').connected, isTrue);
      expect(session.status, SessionStatus.reconnecting);
      await session.leave();
      await settle(900);
      expect(server.lobby.players.where((p) => p.info.name == 'Ann'), isEmpty);
      expect(host.view.seats.nonNulls, hasLength(2));
    });
  });

  group('a rematch', () {
    test('keeps the guests, their session and their seat', () async {
      const config = GameConfig(
        format: GameFormat.tournament,
        startingStack: 200,
        turnSeconds: 0,
        handsPerLevel: 1,
      );
      open(config: config);
      final ann = await join(Network(server), 'Ann');
      var host = server.startGame() as TableSession;
      autoPlay(host, shove: true);
      final session = await ann.gameStarted as TableSession;
      autoPlay(session, shove: true);
      Future<void> gameOver() async {
        while (!session.view.gameOver) {
          await settle(10);
        }
      }

      await gameOver();
      expect(session.view.standings, hasLength(2));
      for (var game = 0; game < 2; game++) {
        final previous = host;
        host = server.startGame() as TableSession;
        autoPlay(host, shove: true);
        await previous.leave();
        expect(server.isClosed, isFalse);
        await settle();
        expect(session.status, SessionStatus.connected);
        expect(session.view.gameOver && session.view.handNumber == 0, isFalse);
        expect(session.view.heroSeat, greaterThanOrEqualTo(0));
        await gameOver();
      }
      await ann.leave();
    });

    test('is impossible while the game is running', () async {
      open();
      server.addBot(BotProfile.byId('finn')!);
      final host = server.startGame() as TableSession;
      expect(server.startGame, throwsA(isA<RoomException>()));
      expect(host.status, SessionStatus.connected);
    });
  });
}
