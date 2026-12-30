import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/bots/bot_profile.dart';
import 'package:war_house/core/game_config.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/game/table_host.dart';
import 'package:war_house/game/table_session.dart';
import 'package:war_house/net/lan_io.dart';
import 'package:war_house/net/room.dart';
import 'package:war_house/net/room_client.dart';
import 'package:war_house/net/room_server.dart';

import '../../../test/support/table_players.dart';

/// The two halves of `two_devices.sh`, which sets everything up. Each half runs
/// in its own process on its own device.
void main() {
  final environment = Platform.environment;
  final role = environment['VR_ROLE'];
  final method = environment['VR_METHOD'];
  final work = environment['VR_WORK'];
  final guestDone = File('$work/guest-done');

  PlayerInfo person(String name) =>
      PlayerInfo(id: name, name: name, avatar: 'panda');

  test(
    'the host',
    () async {
      final server = RoomServer(
        me: person('Hana'),
        roomName: 'Isolated room',
        config: const GameConfig(maxSeats: 4),
        pacing: Pacing.instant,
      );
      server.addEntrance(await LanEntrance.open(server));
      expect(server.lanAddresses, ['192.168.77.2:45455']);

      if (method == 'all') {
        server.addBot(BotProfile.byId('olive')!);
        await server.changes.firstWhere((l) => l.players.length == 3);
        final session = server.startGame() as TableSession;
        autoPlay(session);
        await session.updates.firstWhere((u) => u.view.handNumber >= 5);
        await session.leave();
      }
      while (!guestDone.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await server.close();
    },
    skip: role != 'host',
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'the guest',
    () async {
      addTearDown(() => guestDone.createSync());
      var games = const <LanGame>[];
      final emptied = <Duration>[];
      final watch = Stopwatch()..start();
      final found = Completer<Duration>();
      final search = discoverLan().listen((list) {
        if (list.isEmpty && games.isNotEmpty) emptied.add(watch.elapsed);
        games = list;
        if (list.isNotEmpty && !found.isCompleted) {
          found.complete(watch.elapsed);
        }
      });
      final after = await found.future.timeout(const Duration(seconds: 60));
      printOnFailure('Found after ${after.inMilliseconds} ms');
      stdout.writeln('   found by $method after ${after.inMilliseconds} ms');
      final game = games.single;
      expect(game.roomName, 'Isolated room');
      expect(game.hostName, 'Hana');
      expect((game.address, game.port), ('192.168.77.2', 45455));
      expect(game.maxSeats, 4);

      if (method != 'all') {
        // A game that is still open must stay in the list.
        await Future<void>.delayed(const Duration(seconds: 25));
        expect(
          emptied,
          isEmpty,
          reason: 'the open game vanished from the list',
        );
        expect(games, hasLength(1));
        await search.cancel();
        return;
      }

      await search.cancel();
      final room = await RoomClient.join(
        dial: () => dialLan('${game.address}:${game.port}'),
        me: person('Gus'),
        key: 'gus'.padRight(32, '-'),
      );
      final session = await room.gameStarted as TableSession;
      autoPlay(session);
      if (session.status != SessionStatus.ended) {
        await session.statusChanges.firstWhere((s) => s == SessionStatus.ended);
      }
      expect(session.view.handNumber, greaterThanOrEqualTo(4));
      expect(session.endReason, 'The host closed the game.');
    },
    skip: role != 'guest',
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
