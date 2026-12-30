import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/room_rules.dart';
import 'package:war_house/core/bots/bot_profile.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/poker_table.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/game/table_session.dart';
import 'package:war_house/net/peer_link.dart';
import 'package:war_house/net/room.dart';
import 'package:war_house/net/room_client.dart';
import 'package:war_house/net/room_server.dart';
import 'package:war_house/ui/screens/home_screen.dart';
import 'package:war_house/ui/screens/lobby_screen.dart';
import 'package:war_house/ui/table/table_screen.dart';

import '../support/app_harness.dart';
import '../support/host_game.dart';
import '../support/raw_guest.dart';

/// A room in any state, to look at.
class _StillRoom implements HostedRoom {
  _StillRoom(this.lobby, this.online, this.onlineProblem, this.lanAddresses);

  @override
  final LobbyState lobby;
  @override
  final OnlineState online;
  @override
  final String onlineProblem;
  @override
  final List<String> lanAddresses;

  @override
  String get playerId => lobby.players.first.info.id;
  @override
  Stream<LobbyState> get changes => const Stream.empty();
  @override
  void setConfig(RoomRules config) {}
  @override
  void addBot(BotProfile bot) {}
  @override
  void remove(String playerId) {}
  @override
  TableSession startGame() => throw UnimplementedError();
  @override
  Future<void> close() async {}
}

/// The waiting room, for the host and for guests, with real rooms connected in
/// memory.
void main() {
  LobbyState lobbyOf(int players) => LobbyState(
    roomName: 'WWWWWWWWWWWWWWWWWWWWWWWWWWWW',
    roomCode: 'WWWWWW',
    config: const GameConfig(maxSeats: 9, ante: 20),
    players: [
      for (var i = 0; i < players; i++)
        LobbyPlayer(
          info: PlayerInfo(id: '$i', name: 'WWWWWWWWWWWWWW', avatar: 'nobody'),
          isHost: i == 0,
          connected: i.isEven,
        ),
    ],
  );

  testWidgets('copying says what really happened', (tester) async {
    var allowed = true;
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method != 'Clipboard.setData') return null;
        if (!allowed) throw PlatformException(code: 'copy_fail');
        copied.add((call.arguments as Map)['text']);
        return null;
      },
    );
    // There is nothing to share with, as in some desktop browsers.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (call) async => throw PlatformException(code: 'no share sheet'),
    );
    final room = _StillRoom(lobbyOf(1), OnlineState.ready, '', const []);
    await pumpApp(tester, screen: LobbyScreen.host(room));

    await tapOn(tester, control('Copy'));
    expect(copied, ['WWWWWW']);
    expect(find.text('Code copied'), findsOneWidget);

    await tapOn(tester, control('Share'));
    expect(copied, hasLength(2));
    expect(copied.last, contains('room code WWWWWW'));
    expect(find.text('Invitation copied'), findsOneWidget);

    allowed = false;
    await tapOn(tester, control('Copy'));
    expect(find.textContaining('Send this: WWWWWW'), findsOneWidget);
    expect(copied, hasLength(2));
    await tester.pump(const Duration(seconds: 10));
    await closeApp(tester);
  });

  testEveryShape('a full room that cannot reach the internet', (tester) async {
    final room = _StillRoom(
      lobbyOf(9),
      OnlineState.failed,
      'The matchmaking server cannot be reached. Check your connection.',
      ['192.168.100.200:45455', '10.100.200.100:45455'],
    );
    await pumpApp(tester, screen: LobbyScreen.host(room));
    await scrollThrough(tester);
  });

  testEveryShape('an empty room that is ready', (tester) async {
    final room = _StillRoom(lobbyOf(1), OnlineState.ready, '', const []);
    await pumpApp(tester, screen: LobbyScreen.host(room));
    await scrollThrough(tester);
  });

  Future<RoomServer> openRoom(WidgetTester tester) async {
    final server = RoomServer(
      me: person('Hana'),
      roomName: 'Friday',
      config: const GameConfig(turnSeconds: 0),
    );
    await pumpApp(tester, screen: LobbyScreen.host(server));
    return server;
  }

  /// A guest that says hello and then only listens.
  Future<RawGuest> visit(
    WidgetTester tester,
    RoomServer server,
    String name,
  ) async {
    final guest = RawGuest.connect(server, name)..hello(name);
    await settleFrames(tester);
    expect(guest.welcomed, isTrue);
    return guest;
  }

  group('the host', () {
    testWidgets('adds and removes bots, and needs one other player', (
      tester,
    ) async {
      useShape(tester, const Size(390, 844));
      final bot = BotProfile.all.first;
      final server = await openRoom(tester);
      await tester.tap(control('Start game'));
      await settleFrames(tester);
      expect(find.byType(TableScreen), findsNothing);

      await tapOn(tester, control('Add a bot'));
      await tapOn(tester, control(RegExp('^${bot.name}')));
      expect(server.lobby.players.map((p) => p.info.avatar), contains(bot.id));

      await tapOn(tester, control(RegExp('^Remove ${bot.name}')));
      expect(server.lobby.players, hasLength(1));
      await closeApp(tester);
    });

    testWidgets('sees guests come, and removes one after asking', (
      tester,
    ) async {
      useShape(tester, const Size(390, 844));
      final server = await openRoom(tester);
      final guest = await visit(tester, server, 'Gus');
      expect(find.text('Gus'), findsOneWidget);
      expect(find.text('Players (2 of 6)'), findsOneWidget);

      await tapOn(tester, control(RegExp('^Remove Gus')));
      expect(find.text('Remove Gus?'), findsOneWidget);
      expect(guest.closed, isFalse);
      await tapOn(tester, control('Remove'));
      expect(guest.closed, isTrue);
      expect(find.text('Gus'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('changes the rules for everybody', (tester) async {
      useShape(tester, const Size(390, 844));
      final server = await openRoom(tester);
      final guest = await visit(tester, server, 'Gus');
      await tapOn(tester, control('Change'));
      await tapOn(tester, control('Pot limit'));
      await tapOn(tester, control('Save'));
      expect((server.lobby.config as GameConfig).limit, BettingLimit.potLimit);
      expect(guest.raw.last, contains('potLimit'));

      await tapOn(tester, control('Change'));
      await tapOn(tester, control('No limit'));
      await tapOn(tester, control('Cancel'));
      expect((server.lobby.config as GameConfig).limit, BettingLimit.potLimit);
      await closeApp(tester);
    });

    testWidgets('starts the game, and ends it for everybody', (tester) async {
      useShape(tester, const Size(390, 844));
      final server = await openRoom(tester);
      final guest = await visit(tester, server, 'Gus');
      await tapOn(tester, control('Start game'));
      expect(find.byType(TableScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(guest.view.handNumber, 1);

      await tapOn(tester, control('Menu'));
      await tapOn(tester, control('Leave the table'));
      expect(find.text('End the game?'), findsOneWidget);
      await tapOn(tester, control('End game'));
      await closeApp(tester);
      expect(guest.closed, isTrue);
    });
  });

  group('a guest', () {
    /// Opens a room elsewhere and joins it with this app.
    Future<(RoomServer, PeerLink Function() link)> join(
      WidgetTester tester, {
      List<Duration> retryDelays = const [Duration(seconds: 2)],
    }) async {
      useShape(tester, const Size(390, 844));
      final server = RoomServer(
        me: person('Hana'),
        roomName: 'Friday',
        config: const GameConfig(turnSeconds: 0),
      );
      late PeerLink link;
      final joining = RoomClient.join(
        dial: () async {
          if (server.lobby.players.length > 1) {
            throw const RoomException('Nobody answers.');
          }
          final (mine, theirs) = MemoryLink.pair();
          server.admit(theirs);
          return link = mine;
        },
        me: person('Gus'),
        key: keyOf('Gus'),
        retryDelays: retryDelays,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await pumpApp(tester, screen: LobbyScreen.guest(await joining));
      expect(find.text('Friday'), findsOneWidget);
      expect(control('Start game'), findsNothing);
      return (server, () => link);
    }

    testWidgets('goes to the table when the host starts', (tester) async {
      final (server, _) = await join(tester);
      final host = server.startGame() as TableSession;
      await settleFrames(tester);
      expect(find.byType(TableScreen), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      expect(host.view.phase, HandPhase.betting);
      host.setPaused(true);
      await settleFrames(tester);
      expect(find.text('The host has paused the game.'), findsOneWidget);
      expect(control('Resume'), findsNothing);
      host.setPaused(false);
      await settleFrames(tester);

      unawaited(host.leave());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await settleFrames(tester);
      expect(find.text('The game has ended'), findsOneWidget);
      expect(find.text('The host closed the game.'), findsOneWidget);
      await tapOn(tester, control('Back to menu'));
      expect(find.byType(HomeScreen), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('is told when the host removes them', (tester) async {
      final (server, _) = await join(tester);
      server.remove(server.lobby.players.last.info.id);
      await settleFrames(tester);
      expect(find.text('You left the room'), findsOneWidget);
      await tapOn(tester, control('OK'));
      expect(find.byType(HomeScreen), findsOneWidget);
      unawaited(server.close());
      await closeApp(tester);
    });

    testWidgets('sees that the connection is being restored', (tester) async {
      final (server, link) = await join(tester);
      server.startGame();
      await tester.pump(const Duration(seconds: 3));
      unawaited(link().close());
      await settleFrames(tester);
      expect(find.text('Connection lost'), findsOneWidget);
      // The only attempt fails.
      await tester.pump(const Duration(seconds: 30));
      await settleFrames(tester);
      expect(find.text('The game has ended'), findsOneWidget);
      unawaited(server.close());
      await closeApp(tester);
    });
  });
}
