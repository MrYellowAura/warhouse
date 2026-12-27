import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/game/local_session.dart';
import 'package:velvet_river/game/table_host.dart';
import 'package:velvet_river/game/table_session.dart';

import '../support/host_game.dart';

void main() {
  late TableHost host;

  setUp(() {
    host = TableHost(const GameConfig(), pacing: Pacing.instant);
    for (final id in ['a', 'b', 'c']) {
      host.addPlayer(person(id));
    }
  });
  tearDown(() => host.dispose());

  /// Lets everything that is due without waiting happen.
  Future<void> settle() => Future.delayed(const Duration(milliseconds: 20));

  Future<void> deal() async {
    host.start();
    await settle();
    expect(host.viewFor(null).phase, HandPhase.betting);
  }

  String turn() {
    final view = host.viewFor(null);
    return view.seats[view.toAct]!.player.id;
  }

  test('shows the own cards and nobody else\'s', () async {
    final session = LocalSession(host, 'b');
    expect(session.view.phase, HandPhase.idle);
    await deal();
    expect(session.view.heroSeat, 1);
    expect(session.view.hero!.cards, hasLength(2));
    expect(session.view.seats[0]!.cards, isNull);
    expect(session.view.seats[2]!.cards, isNull);
  });

  test('updates carry the events and the view they led to', () async {
    final session = LocalSession(host, 'a');
    final updates = <TableUpdate>[];
    session.updates.listen(updates.add);
    await deal();
    session.sendEmote('gg');
    await settle();
    expect(updates.first.events.first.type, TableEventType.handStarted);
    expect(updates.first.view.handNumber, 1);
    expect(updates.last.events.single.text, 'gg');
    expect(
      [for (final u in updates) u.view.seq],
      [for (final (i, _) in updates.indexed) updates.first.view.seq + i],
      reason: 'none missing, none twice',
    );
    expect(session.view.seq, updates.last.view.seq);
  });

  test('acts for its own player only', () async {
    final sessions = {
      for (final id in ['a', 'b', 'c']) id: LocalSession(host, id),
    };
    await deal();
    final id = turn();
    for (final other in sessions.keys.where((k) => k != id)) {
      sessions[other]!.act(PlayerAction.fold);
    }
    expect(turn(), id);
    sessions[id]!
      ..act(PlayerAction.call)
      ..act(PlayerAction.call);
    expect(turn(), isNot(id));
    expect(host.viewFor(null).potTotal, 50);
  });

  test('the host can pause, kick and send emotes', () async {
    final session = LocalSession(host, 'a');
    expect(session.isHost, isTrue);
    expect(session.isMultiplayer, isFalse);
    expect(session.roomCode, isEmpty);
    session.setPaused(true);
    expect(session.view.paused, isTrue);
    session.setPaused(false);
    expect(session.view.paused, isFalse);
    session
      ..kick(0)
      ..kick(5)
      ..kick(2);
    expect(host.players.map((p) => p.id), ['a', 'b']);
    session.setSittingOut(true);
    expect(session.view.hero!.sittingOut, isTrue);
  });

  test('leaving ends the game for good', () async {
    final session = LocalSession(host, 'a');
    final statuses = <SessionStatus>[];
    session.statusChanges.listen(statuses.add);
    var updatesClosed = false;
    session.updates.listen(null, onDone: () => updatesClosed = true);
    await deal();
    expect(session.status, SessionStatus.connected);
    await session.leave();
    await session.leave();
    await settle();
    expect(session.status, SessionStatus.ended);
    expect(statuses, [SessionStatus.ended]);
    expect(updatesClosed, isTrue);
    final seq = host.viewFor(null).seq;
    session
      ..act(PlayerAction.fold)
      ..rebuy()
      ..setPaused(true)
      ..setSittingOut(true)
      ..sendEmote('gg')
      ..kick(1);
    await settle();
    expect(host.viewFor(null).seq, seq);
  });
}
