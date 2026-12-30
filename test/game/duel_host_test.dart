import 'dart:convert';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/blackjack/duel.dart';
import 'package:war_house/core/blackjack/duel_config.dart';
import 'package:war_house/core/blackjack/duel_view.dart';
import 'package:war_house/core/cards.dart';
import 'package:war_house/core/table_view.dart';
import 'package:war_house/game/duel_host.dart';

void main() {
  const ann = PlayerInfo(id: 'ann', name: 'Ann', avatar: 'frog');
  const bob = PlayerInfo(id: 'bob', name: 'Bob', avatar: 'lion');

  void run(
    void Function(FakeAsync time, DuelHost host) body, {
    DuelConfig config = const DuelConfig(),
  }) => fakeAsync((time) {
    final host =
        DuelHost(
            config,
            random: Random(5),
            clock: () => time.elapsed.inMilliseconds,
          )
          ..addPlayer(ann)
          ..addPlayer(bob)
          ..start();
    body(time, host);
    host.dispose();
    time.flushMicrotasks();
    expect(time.pendingTimers, isEmpty);
  });

  int turn(DuelHost host, String id) => host.viewFor(id).me!.turn;
  void bothBet(DuelHost host, [String cards = 'Td 8c Th 9d 7c 7h 5s']) {
    host.duel.stackShoe(PlayingCard.parseAll(cards));
    host
      ..bet('ann', 100, turn: turn(host, 'ann'))
      ..bet('bob', 200, turn: turn(host, 'bob'));
  }

  test('there is room for two', () {
    final host = DuelHost(const DuelConfig());
    expect(host.addPlayer(ann), 0);
    expect(host.addPlayer(ann), -1);
    expect(host.start, throwsStateError);
    expect(host.addPlayer(bob), 1);
    expect(host.hasRoom, isFalse);
    host.dispose();
  });

  test('a bet stays secret until the deal', () {
    run((time, host) {
      host.bet('ann', 300, turn: 0);
      final seen = host.viewFor('bob');
      expect(seen.far.isReady, isTrue);
      expect(seen.far.bet, isNull);
      expect(seen.far.chips, 1000);
      expect(jsonEncode(seen.toJson()), isNot(contains('300')));
      final own = host.viewFor('ann').me!;
      expect((own.bet, own.chips), (300, 700));
      expect(host.viewFor('stranger').seats.map((s) => s.bet), [null, null]);
    });
  });

  test('the hidden card is sent only once it is open', () {
    run((time, host) {
      bothBet(host);
      expect(host.viewFor('ann').dealer.last, isNull);
      expect(host.viewFor('ann').toJson()['dl'], [
        PlayingCard.parse('Th').id,
        -1,
      ]);
      host
        ..act('ann', DuelMove.stand, turn: 1)
        ..act('bob', DuelMove.stand, turn: 1);
      expect(host.duel.phase, DuelPhase.dealer);
      expect(host.viewFor('ann').dealer.last, PlayingCard.parse('7h'));
    });
  });

  test('a decision that was already made is not made again', () {
    run((time, host) {
      bothBet(host, 'Td 2c Th 9d 2h 7h 2s 2d');
      expect(host.act('bob', DuelMove.hit, turn: 1), isTrue);
      expect(host.act('bob', DuelMove.hit, turn: 1), isFalse);
      expect(host.duel.boxes[1].hands.single.cards, hasLength(3));
      // What the other does is no reason to lose a move.
      expect(host.act('ann', DuelMove.stand, turn: 1), isTrue);
    });
  });

  test('the clock bets and stands for whoever does not', () {
    run((time, host) {
      expect(host.viewFor('ann').me!.leftMs, 20000);
      host.bet('ann', 100, turn: 0);
      time.elapse(const Duration(seconds: 20));
      expect(host.duel.lastBets, [100, DuelConfig.minBet]);
      expect(host.duel.phase, isNot(DuelPhase.betting));
      time.elapse(const Duration(seconds: 23));
      expect(
        host.duel.phase,
        anyOf(DuelPhase.dealer, DuelPhase.settled, DuelPhase.betting),
      );
    });
  });

  test('left alone, a whole duel plays itself', () {
    run((time, host) {
      time.elapse(const Duration(minutes: 20));
      expect(host.gameOver, isTrue);
    });
  });

  test('without a clock only the disconnected are hurried', () {
    run((time, host) {
      time.elapse(const Duration(hours: 1));
      expect(host.duel.phase, DuelPhase.betting);
      host.bet('ann', 100, turn: 0);
      host.setConnected('bob', false);
      expect(host.viewFor('ann').far.connected, isFalse);
      time.elapse(DuelHost.disconnectGrace);
      expect(host.duel.phase, isNot(DuelPhase.betting));
      host.setConnected('bob', true);
    }, config: const DuelConfig(turnSeconds: 0));
  });

  test('leaving gives the duel away', () {
    run((time, host) {
      bothBet(host);
      host.removePlayer('ann');
      final view = host.viewFor('bob');
      expect(view.isOver && view.isForfeit, isTrue);
      expect(view.winner, view.hero);
    });
  });

  test('views survive the network', () {
    run((time, host) {
      final seen = <DuelPhase>{};
      host.changes.listen((_) {
        for (final id in ['ann', 'bob']) {
          final json = jsonEncode(host.viewJsonFor(id));
          final back = DuelView.fromJson(
            jsonDecode(json) as Map<String, Object?>,
          );
          expect(jsonEncode(back.toJson()), json);
          seen.add(back.phase);
        }
      });
      time.elapse(const Duration(minutes: 20));
      expect(seen, DuelPhase.values.toSet());
    });
  });
}
