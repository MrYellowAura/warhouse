import 'dart:convert';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/core/truce/enemies.dart';
import 'package:war_house/core/truce/seal.dart';
import 'package:war_house/core/truce/truce.dart';
import 'package:war_house/core/truce/truce_config.dart';
import 'package:war_house/core/truce/truce_view.dart';
import 'package:war_house/game/truce_host.dart';
import 'package:war_house/game/truce_session.dart';

const s = TruceChoice.share, b = TruceChoice.betray;

PlayerInfo player(int i) => PlayerInfo(id: 'p$i', name: 'P$i', avatar: 'frog');

/// A session that hears only what [tamper] lets through, as if the host lied.
class Watched extends LocalTruceSession {
  Watched(super.host, super.id, this.tamper);
  final TruceView Function(TruceView view) tamper;

  @override
  void take(TruceView now) => super.take(tamper(now));
}

void main() {
  late TruceHost host;
  late List<LocalTruceSession> players;

  /// Runs [body] on a virtual clock with [n] people at the table.
  void match(
    TruceConfig config,
    int n,
    void Function(FakeAsync async) body, {
    double pace = 1,
  }) => fakeAsync((async) {
    host = TruceHost(
      config,
      pace: pace,
      clock: () => async.elapsed.inMilliseconds,
    );
    for (var i = 0; i < n; i++) {
      host.addPlayer(player(i));
    }
    players = [for (var i = 0; i < n; i++) LocalTruceSession(host, 'p$i')];
    host.start();
    async.flushMicrotasks();
    body(async);
    for (final p in players) {
      expect(p.foulPlay, isNull);
    }
    host.dispose();
  });

  void choose(FakeAsync async, TruceChoice Function(int seat) card) {
    for (final (i, p) in players.indexed) {
      p.choose(card(i));
    }
    async.flushMicrotasks();
  }

  void nextRound(FakeAsync async) =>
      async.elapse(const Duration(milliseconds: TruceHost.revealTime));

  test('a duel of five rounds', () {
    match(const TruceConfig(rounds: 5), 2, (async) {
      for (var round = 1; round <= 5; round++) {
        expect(host.viewFor('p0').round, round);
        choose(async, (i) => i == 0 && round.isEven ? b : s);
        expect(players[1].view.phase, TrucePhase.revealed);
        nextRound(async);
      }
      final end = players[1].view;
      expect(end.isOver, isTrue);
      expect([end.chips(0), end.chips(1)], [19, 9]);
      expect(end.winners, [0]);
      expect(
        fingerprint(end.match, end.history),
        fingerprint(end.match, players[0].view.history),
      );
    });
  });

  test('nobody can see a card, or the end, before all are locked', () {
    match(const TruceConfig(random: true), 2, (async) {
      players[0]
        ..say('I will share')
        ..choose(b);
      async.flushMicrotasks();
      final seen = jsonEncode(host.viewJsonFor('p1'));
      expect(seen, isNot(contains('betray')));
      expect(seen, isNot(contains('"o"')));
      expect(seen, isNot(contains('"l"')));
      expect(players[1].view.seats[0].isLocked, isTrue);
      expect(players[1].view.seats[0].said, 'I will share');
      // The rule is part of the view, the end is not.
      expect(players[1].view.isOver, isFalse);
      players[1].choose(s);
      async.flushMicrotasks();
      final after = jsonEncode(host.viewJsonFor('p1'));
      expect(after, isNot(contains('end')));
    });
  });

  test('one message a round, and none after the card', () {
    match(const TruceConfig(), 2, (async) {
      players[0]
        ..say('One')
        ..say('Two');
      async.flushMicrotasks();
      expect(players[1].view.seats[0].said, 'One');
      players[1].choose(s);
      expect(host.say('p1', 'Late', turn: 1), isFalse);
      players[0].choose(s);
      async.flushMicrotasks();
      expect(host.say('p0', 'Later', turn: 1), isFalse);
      nextRound(async);
      expect(players[1].view.seats[0].said, isNull);
      expect(players[1].view.history.single.said, ['One', null]);
    });
  });

  test('a card that does not fit its lock loses', () {
    match(const TruceConfig(), 2, (async) {
      final secret = TruceOpening.fresh(s, random: false);
      final view = host.viewFor('p0');
      host.lock('p0', secret.lockFor(view.match, 1, 'p0'), turn: 1);
      players[1].choose(s);
      expect(host.viewFor('p0').phase, TrucePhase.opening);
      expect(
        host.lock('p0', secret.lockFor(view.match, 1, 'p0'), turn: 1),
        isFalse,
        reason: 'too late for another lock',
      );
      host.open('p0', TruceOpening(b, secret.salt, null, null), turn: 1);
      expect(host.gameOver, isTrue);
      expect(host.viewFor('p1').winners, [1]);
      expect(host.viewFor('p1').endedEarly, isTrue);
    });
  });

  test('players notice when the host lies', () {
    TruceView copy(
      TruceView v, {
      List<TruceRound>? history,
      List<TruceLock?>? locks,
      List<TruceOpening?>? openings,
      TrucePhase? phase,
    }) => TruceView(
      match: v.match,
      config: v.config,
      phase: phase ?? v.phase,
      turn: v.turn,
      seats: v.seats,
      hero: v.hero,
      history: history ?? v.history,
      locks: locks ?? v.locks,
      openings: openings ?? v.openings,
    );

    String? foul(TruceView Function(TruceView v) lie) => fakeAsync((async) {
      host = TruceHost(const TruceConfig(rounds: 5))
        ..addPlayer(player(0))
        ..addPlayer(player(1));
      final a = LocalTruceSession(host, 'p0');
      final c = Watched(host, 'p1', lie);
      host.start();
      async.flushMicrotasks();
      for (var i = 0; i < 5; i++) {
        a.choose(s);
        c.choose(s);
        async.elapse(const Duration(seconds: 8));
      }
      host.dispose();
      return c.foulPlay;
    });

    expect(foul((v) => v), isNull);
    TruceRound flipped(TruceRound r) =>
        TruceRound(r.pairing, [b, r.choices[1]], r.said);
    expect(
      foul(
        (v) => v.phase == TrucePhase.revealed
            ? copy(
                v,
                history: [
                  ...v.history.take(v.round - 1),
                  flipped(v.history.last),
                ],
              )
            : v,
      ),
      contains('does not fit'),
      reason: 'another card than the one behind the lock',
    );
    expect(
      foul((v) {
        if (v.phase != TrucePhase.revealed) return v;
        final new_ = TruceOpening.fresh(b, random: false);
        return copy(
          v,
          history: [...v.history.take(v.round - 1), flipped(v.history.last)],
          openings: [new_, v.openings[1]],
          locks: [new_.lockFor(v.match, v.round, 'p0'), null],
        );
      }),
      contains('does not fit'),
      reason: 'a card with a lock made afterwards',
    );
    expect(
      foul(
        (v) => v.phase == TrucePhase.choosing && v.history.length == 2
            ? copy(v, history: [flipped(v.history[0]), v.history[1]])
            : v,
      ),
      contains('past round'),
    );
    expect(
      foul(
        (v) => v.phase == TrucePhase.choosing && v.history.length == 2
            ? copy(v, phase: TrucePhase.over)
            : v,
      ),
      contains('did not end'),
    );
  });

  group('somebody is gone', () {
    test('the match waits, and goes on where it was', () {
      match(const TruceConfig(turnSeconds: 30), 2, (async) {
        async.elapse(const Duration(seconds: 10));
        host.setConnected('p1', false);
        async.elapse(const Duration(seconds: 50));
        expect(players[0].view.isPaused, isTrue);
        expect(host.viewFor('p0').pausedMs, 10000);
        players[0].choose(s);
        expect(players[0].chosen, isNull);
        host.setConnected('p1', true);
        expect(players[0].view.isPaused, isFalse);
        expect(players[0].view.leftMs, 20000);
        choose(async, (_) => s);
        expect(players[0].view.phase, TrucePhase.revealed);
      });
    });

    test('whoever stays away loses a duel', () {
      match(const TruceConfig(), 2, (async) {
        host.setConnected('p1', false);
        host.removePlayer('p1');
        expect(players[0].view.winners, [0]);
        expect(players[0].view.endedEarly, isTrue);
      });
    });

    test('running away from the last cards does not help', () {
      match(const TruceConfig(rounds: 5), 2, (async) {
        for (var r = 0; r < 5; r++) {
          choose(async, (i) => i == 1 ? b : s);
          if (r < 4) nextRound(async);
        }
        host.removePlayer('p0');
        expect(players[1].view.isOver, isTrue);
        expect(players[1].view.endedEarly, isFalse);
        expect(players[1].view.winners, [1]);
      });
    });

    test('an app that lost its secrets can lock again', () {
      match(const TruceConfig(), 2, (async) {
        players[0].choose(b);
        async.flushMicrotasks();
        // The page was closed and opened again.
        final again = LocalTruceSession(host, 'p0');
        expect(again.view.me!.isLocked, isTrue);
        expect(again.canChoose, isTrue);
        again.choose(s);
        players[1].choose(s);
        async.flushMicrotasks();
        expect(again.view.history.single.choices, [s, s]);
        expect(again.foulPlay, isNull);
      });
    });

    test('without a card in time a player is out', () {
      match(const TruceConfig(turnSeconds: 30), 2, (async) {
        players[0].choose(s);
        async.elapse(const Duration(seconds: 35));
        expect(host.gameOver, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(host.viewFor('p0').winners, [0]);
      });
    });
  });

  group('War Council', () {
    for (var n = 4; n <= 8; n++) {
      test('$n players', () {
        match(const TruceConfig(council: true, rounds: 15), n, (async) {
          final met = <int>{};
          for (var r = 0; r < 15; r++) {
            final p = players[0].view.pairing;
            if (r < (n.isEven ? n - 1 : n)) {
              expect(met.add(p.opponentOf(0) ?? -1), isTrue);
            }
            choose(async, (i) => (i + r).isEven ? s : b);
            expect(players[n - 1].view.phase, TrucePhase.revealed);
            // Everybody knows everybody's past.
            expect(
              players[1].view.history.last.choices.whereType<TruceChoice>(),
              hasLength(n.isEven ? n : n - 1),
            );
            nextRound(async);
          }
          expect(players[2].view.isOver, isTrue);
          final rests = players[0].view.history
              .where((h) => h.pairing.rest != null)
              .length;
          expect(rests, n.isOdd ? 15 : 0);
        });
      });
    }

    test('messages stay between two until the end', () {
      match(const TruceConfig(council: true, rounds: 5), 4, (async) {
        final other = players[0].view.opponent!;
        final third = [1, 2, 3].firstWhere((i) => i != other);
        players[0].say('Only for you');
        async.flushMicrotasks();
        expect(players[other].view.seats[0].said, 'Only for you');
        expect(players[third].view.seats[0].said, isNull);
        choose(async, (_) => s);
        expect(players[third].view.history.single.said[0], isNull);
        for (var i = 0; i < 5; i++) {
          nextRound(async);
          choose(async, (_) => s);
        }
        nextRound(async);
        expect(players[third].view.history.first.said[0], 'Only for you');
      });
    });

    test('goes on without players until two are left', () {
      match(const TruceConfig(council: true, rounds: 5), 5, (async) {
        choose(async, (_) => s);
        nextRound(async);
        for (final p in players.take(3)) {
          p.choose(b);
        }
        host.removePlayer('p4');
        async.flushMicrotasks();
        expect(players[0].view.round, 2);
        expect(players[0].view.active, [0, 1, 2, 3]);
        expect(players[0].chosen, isNull, reason: 'dealt again');
        host.removePlayer('p3');
        async.flushMicrotasks();
        choose(async, (_) => s);
        expect(players[0].view.phase, TrucePhase.revealed);
        host.removePlayer('p2');
        expect(host.gameOver, isTrue);
        expect(host.viewFor('p0').endedEarly, isTrue);
      });
    });
  });

  test('2,000 whole matches of random length, with everything checked', () {
    var rounds = 0;
    const matches = 2000;
    for (var i = 0; i < matches; i++) {
      match(const TruceConfig(random: true, turnSeconds: 0), 2, (async) {
        while (!host.gameOver) {
          choose(async, (_) => b);
          async.elapse(Duration.zero);
        }
        rounds += players[0].view.history.length;
        expect(players[0].view.history.length, greaterThanOrEqualTo(3));
      }, pace: 0);
    }
    expect(rounds / matches, closeTo(7, 0.5));
  });

  group('alone', () {
    for (final enemy in Enemy.values) {
      test('${enemy.label} locks first and plays by its rule', () {
        fakeAsync((async) {
          final host = TruceHost(const TruceConfig(rounds: 15, turnSeconds: 0))
            ..addPlayer(player(0));
          host.addPlayer(player(1));
          final me = LocalTruceSession(host, 'p0');
          final reads = PlayerReads();
          TruceBot(host, 'p1', enemy, reads: reads, random: Random(4));
          host.start();
          async.flushMicrotasks();
          final mine = <TruceChoice>[], own = <TruceChoice>[];
          for (var r = 0; r < 15; r++) {
            expect(me.view.seats[1].isLocked, isTrue);
            expect(me.view.history, hasLength(r));
            final expected = enemy == Enemy.gambler
                ? null
                : enemy.decide(
                    yours: mine,
                    own: own,
                    random: Random(),
                    reads: reads,
                  );
            final card = r % 5 == 4 ? b : s;
            me.choose(card);
            async.flushMicrotasks();
            final got = me.view.history.last.choices[1]!;
            if (expected != null) expect(got, expected);
            mine.add(card);
            own.add(got);
            me.goOn();
            async.flushMicrotasks();
          }
          expect(me.view.isOver, isTrue);
          expect(me.foulPlay, isNull);
          host.dispose();
        });
      });
    }
  });

  test('a view survives the network', () {
    match(const TruceConfig(random: true), 2, (async) {
      players[0].say('Hello');
      choose(async, (_) => s);
      final json = jsonEncode(host.viewJsonFor('p1'));
      TruceView read(Object? j) => TruceView.fromJson(
        (j! as Map).cast(),
        cleanName: (n) => '$n',
        cleanAvatar: (a) => '$a',
      );
      expect(jsonEncode(read(jsonDecode(json))), json);
      for (final (key, value) in <(String, Object?)>[
        ('me', 7),
        ('h', []),
        ('s', []),
        ('ph', 'x'),
        ('o', [null]),
        ('id', 4),
      ]) {
        final broken = jsonDecode(json) as Map<String, Object?>;
        broken[key] = value;
        expect(() => read(broken), throwsA(anything), reason: key);
      }
    });
  });
}
