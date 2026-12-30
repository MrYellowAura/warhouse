import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/blackjack/blackjack.dart';
import 'package:war_house/core/blackjack/duel.dart';
import 'package:war_house/core/blackjack/duel_config.dart';
import 'package:war_house/core/cards.dart';
import 'package:war_house/core/room_rules.dart';

/// Cards go: first player, second player, dealer, then around once more.
BlackjackDuel dealt(
  String cards, {
  int a = 100,
  int b = 100,
  DuelConfig config = const DuelConfig(),
}) {
  final duel = BlackjackDuel(config, random: Random(1));
  duel.stackShoe(PlayingCard.parseAll(cards));
  expect(duel.bet(0, a), isTrue);
  expect(duel.bet(1, b), isTrue);
  return duel;
}

void playDealer(BlackjackDuel duel) {
  while (duel.phase == DuelPhase.dealer) {
    duel.dealerStep();
  }
}

void main() {
  test('nothing is dealt before both have bet', () {
    final duel = BlackjackDuel(const DuelConfig());
    expect(duel.bet(0, 100), isTrue);
    expect(duel.phase, DuelPhase.betting);
    expect(duel.bet(0, 200), isFalse, reason: 'a bet stands');
    expect(duel.act(0, DuelMove.hit), isFalse);
    expect(duel.bet(1, 24), isFalse, reason: 'below the minimum');
    expect(duel.bet(1, 1001), isFalse, reason: 'more than there is');
    expect(duel.bet(1, 1000), isTrue);
    expect(duel.phase, isNot(DuelPhase.betting));
    expect([for (final b in duel.boxes) b.chips], [900, 0]);
  });

  test('both play at once against one dealer', () {
    // 19 against 15, the dealer has 17.
    final duel = dealt('Td 8c Th 9d 7c 7h 6s');
    expect(duel.phase, DuelPhase.playing);
    expect(duel.act(1, DuelMove.hit), isTrue);
    expect(duel.boxes[1].isPlaying, isFalse, reason: 'twenty-one');
    expect(duel.act(1, DuelMove.stand), isFalse);
    expect(duel.phase, DuelPhase.playing, reason: 'the first still thinks');
    expect(duel.act(0, DuelMove.stand), isTrue);
    playDealer(duel);
    expect([for (final b in duel.boxes) b.net], [100, 100]);
    expect(duel.phase, DuelPhase.settled);
  });

  test('a dealer with a blackjack ends the round at once', () {
    final duel = dealt('Ah Tc As Kh 9c Kd');
    expect(duel.phase, DuelPhase.dealer);
    playDealer(duel);
    expect(duel.dealer, hasLength(2));
    expect(
      [for (final b in duel.boxes) b.hands.single.outcome],
      [Outcome.push, Outcome.lose],
    );
  });

  test('a blackjack is paid while the other plays on', () {
    final duel = dealt('Ah Tc 9s Kh 6c 8d Td');
    expect(duel.boxes[0].isPlaying, isFalse);
    expect(duel.act(1, DuelMove.hit), isTrue);
    expect(duel.boxes[1].hands.single.value.isBust, isTrue);
    playDealer(duel);
    expect(duel.dealer, hasLength(2), reason: 'nothing to draw for');
    expect([for (final b in duel.boxes) b.chips], [1150, 900]);
  });

  test('doubling and splitting use the player\'s own chips', () {
    final duel = dealt('8d 6c Th 8c 5c 7h 3s Td 9s', a: 400, b: 600);
    expect(duel.act(1, DuelMove.double), isFalse, reason: 'cannot pay');
    expect(duel.act(0, DuelMove.split), isTrue);
    expect(duel.boxes[0].hands, hasLength(2));
    expect(duel.boxes[0].chips, 200);
    expect(duel.boxes[1].chips, 400);
  });

  test('the last round decides', () {
    final duel = BlackjackDuel(const DuelConfig(rounds: 5), random: Random(3));
    for (var round = 1; round <= 5; round++) {
      expect(duel.round, round);
      duel.stackShoe(PlayingCard.parseAll('Td Tc 9h Kd 6c 9s'));
      duel
        ..bet(0, 100)
        ..bet(1, 100)
        ..act(0, DuelMove.stand)
        ..act(1, DuelMove.stand);
      playDealer(duel);
      duel.next();
    }
    expect(duel.phase, DuelPhase.over);
    expect(duel.winner, 0);
    expect([for (final b in duel.boxes) b.chips], [1500, 500]);
  });

  test('losing everything ends it early', () {
    final duel = dealt('Td Tc 9h Kd 6c 9s', b: 990);
    duel
      ..act(0, DuelMove.stand)
      ..act(1, DuelMove.stand);
    playDealer(duel);
    duel.next();
    expect(duel.phase, DuelPhase.over);
    expect(duel.winner, 0);
  });

  test('equal chips are a draw', () {
    final duel = dealt(
      'Td Tc 9h Kd Kc 9s',
      config: const DuelConfig(rounds: 5),
    );
    duel
      ..act(0, DuelMove.stand)
      ..act(1, DuelMove.stand);
    playDealer(duel);
    duel.next();
    while (duel.phase != DuelPhase.over) {
      duel.stackShoe(PlayingCard.parseAll('Td Tc 9h Kd Kc 9s'));
      duel
        ..bet(0, 25)
        ..bet(1, 25)
        ..act(0, DuelMove.stand)
        ..act(1, DuelMove.stand);
      playDealer(duel);
      duel.next();
    }
    expect(duel.winner, isNull);
  });

  test('whoever leaves loses', () {
    final duel = dealt('Td Tc 9h Kd Kc 9s')..forfeit(0);
    expect(duel.winner, 1);
    expect(duel.act(1, DuelMove.hit), isFalse);
  });

  test('random duels end, and chips only move through bets', () {
    for (var seed = 0; seed < 300; seed++) {
      final random = Random(seed);
      final config = DuelConfig(
        rounds: DuelConfig.roundChoices[random.nextInt(5)],
        decks: BlackjackRules.deckChoices[random.nextInt(5)],
        hitsSoft17: random.nextBool(),
      );
      final duel = BlackjackDuel(config, random: random);
      for (var steps = 0; duel.phase != DuelPhase.over; steps++) {
        expect(steps, lessThan(3000));
        switch (duel.phase) {
          case DuelPhase.betting:
            final seat = random.nextInt(2);
            duel.bet(seat, random.nextInt(duel.boxes[seat].chips + 50));
          case DuelPhase.playing:
            duel.act(
              random.nextInt(2),
              DuelMove.values[random.nextInt(DuelMove.values.length)],
            );
          case DuelPhase.dealer:
            duel.dealerStep();
          case DuelPhase.settled:
            for (final box in duel.boxes) {
              expect(box.hands.every((h) => h.outcome != null), isTrue);
            }
            duel.next();
          case DuelPhase.over:
        }
        for (final box in duel.boxes) {
          expect(box.chips, greaterThanOrEqualTo(0));
        }
      }
      final [a, b] = [for (final box in duel.boxes) box.chips];
      expect(duel.winner, a == b ? isNull : (a > b ? 0 : 1));
    }
  });

  test('rules survive the network, nonsense becomes the usual rules', () {
    const config = DuelConfig(rounds: 20, decks: 1, hitsSoft17: true);
    final json = jsonDecode(jsonEncode(config.toJson())) as Map;
    expect(RoomRules.fromJson('blackjack', json.cast()), config);
    expect(
      DuelConfig.fromJson({'rounds': -1, 'chips': 'x', 'decks': 99}),
      const DuelConfig(),
    );
    expect(() => RoomRules.fromJson('chess', {}), throwsArgumentError);
  });
}
