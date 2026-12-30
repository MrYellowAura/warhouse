import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/blackjack/blackjack.dart';
import 'package:war_house/core/cards.dart';

/// A table where the cards come in the order of [cards]: player, dealer,
/// player, dealer (hidden), and then as they are drawn.
Blackjack table(
  String cards, {
  int bet = 100,
  int chips = 1000,
  bool soft17 = false,
}) {
  final game = Blackjack(
    chips: chips,
    rules: BlackjackRules(hitsSoft17: soft17),
    random: Random(1),
  )..stackShoe(PlayingCard.parseAll(cards));
  expect(game.deal(bet), isTrue);
  return game;
}

void finish(Blackjack g) {
  while (g.phase == BlackjackPhase.dealer) {
    g.dealerStep();
  }
  expect(g.phase, BlackjackPhase.settled);
}

void main() {
  group('the value of a hand', () {
    for (final (cards, total, soft) in [
      ('As Kd', 21, true),
      ('As Ad', 12, true),
      ('As 6d', 17, true),
      ('As 6d Kc', 17, false),
      ('As Ad Ac 8s', 21, true),
      ('Ks Qd 2c', 22, false),
      ('5s 5d', 10, false),
    ]) {
      test(cards, () {
        final v = HandValue.of(PlayingCard.parseAll(cards));
        expect((v.total, v.isSoft), (total, soft));
      });
    }
  });

  group('payment', () {
    test('a blackjack pays 3 to 2 at once', () {
      final g = table('As 9d Ks 7c');
      expect(g.phase, BlackjackPhase.settled);
      expect(g.hands.single.outcome, Outcome.blackjack);
      expect((g.chips, g.net), (1150, 150));
    });
    test('half a chip is rounded in favour of the player', () {
      expect(table('As 9d Ks 7c', bet: 25).net, 38);
    });
    test('two blackjacks push', () {
      final g = table('As Kd Ks Ac');
      expect(g.hands.single.outcome, Outcome.push);
      expect((g.chips, g.net), (1000, 0));
    });
    test('a dealer blackjack under a ten ends the round before any choice', () {
      final g = table('9s Kd 9c Ac');
      expect(g.phase, BlackjackPhase.settled);
      expect(g.hands.single.outcome, Outcome.lose);
      expect(g.chips, 900);
    });
    test('a win pays the bet', () {
      final g = table('Ts 9d Tc 9c')..stand();
      finish(g);
      expect(g.hands.single.outcome, Outcome.win);
      expect(g.chips, 1100);
    });
    test('equal totals push', () {
      final g = table('Ts 9d 9s Tc')..stand();
      finish(g);
      expect(g.hands.single.outcome, Outcome.push);
      expect(g.chips, 1000);
    });
    test('a bust loses without the dealer drawing', () {
      final g = table('Ts 6d 6s 9c Kd')..hit();
      expect(g.phase, BlackjackPhase.settled);
      expect(g.hands.single.outcome, Outcome.bust);
      expect(g.dealer, hasLength(2));
      expect(g.chips, 900);
    });
    test('the dealer busts', () {
      final g = table('Ts 6d 2s Tc Kd')..stand();
      finish(g);
      expect(g.dealer, hasLength(3));
      expect(g.net, 100);
    });
  });

  group('insurance', () {
    test('pays 2 to 1 when the dealer has it', () {
      final g = table('9s Ad 9c Kc');
      expect(g.phase, BlackjackPhase.insurance);
      expect(g.dealerOpen, isFalse);
      g.insure(true);
      expect(g.phase, BlackjackPhase.settled);
      expect((g.chips, g.net), (1000, 0));
    });
    test('is lost otherwise, and the hand goes on', () {
      final g = table('Ts Ad Tc 7c')..insure(true);
      expect(g.phase, BlackjackPhase.playing);
      expect(g.chips, 850);
      g.stand();
      finish(g);
      expect((g.chips, g.net), (1050, 50));
    });
    test('can be refused', () {
      final g = table('9s Ad 9c Kc')..insure(false);
      expect(g.net, -100);
    });
    test('is not sold on credit', () {
      final g = table('9s Ad 9c 5c', chips: 100);
      expect(g.canInsure, isFalse);
      g.insure(true);
      expect((g.insurance, g.chips), (0, 0));
    });
  });

  group('the dealer', () {
    test('stands on a soft seventeen', () {
      final g = table('Ts 6d 8s Ac 5d')..stand();
      finish(g);
      expect(g.dealer, hasLength(2));
      expect(g.net, 100);
    });
    test('or draws, if the house says so', () {
      final g = table('Ts 6d 8s Ac 4d', soft17: true)..stand();
      finish(g);
      expect(g.dealer, hasLength(3));
      expect(g.net, -100);
    });
    test('hides the second card until the player is done', () {
      final g = table('Ts 6d 8s Tc');
      expect(g.dealerValue.total, 6);
      g.stand();
      expect(g.dealerValue.total, 16);
    });
  });

  group('doubling', () {
    test('gives one card for twice the bet', () {
      final g = table('6s 6d 5s Tc Td Kh')..doubleDown();
      finish(g);
      expect(g.hands.single.cards, hasLength(3));
      expect((g.hands.single.bet, g.net), (200, 200));
    });
    test('needs the chips, and only two cards', () {
      expect(table('6s 6d 5s Tc', chips: 150).canDouble, isFalse);
      expect((table('6s 6d 2s Tc 2c')..hit()).canDouble, isFalse);
    });
  });

  group('splitting', () {
    test('plays both hands, each with its own bet', () {
      final g = table('8s 6d 8c Tc 3s Kh Td 2s Ks')..split();
      expect(g.hands, hasLength(2));
      expect(g.active, 0);
      g.hit(); // 8 3 T
      expect(g.active, 1, reason: 'twenty-one needs no more cards');
      g.stand(); // 8 K
      finish(g); // 6 T 2 = 18
      expect(g.hands.map((h) => h.outcome), [Outcome.win, Outcome.push]);
      expect(g.chips, 1100);
    });
    test('aces get one card, and 21 is no blackjack', () {
      final g = table('As 6d Ac Tc Ks 5h Td')..split();
      expect(g.phase, BlackjackPhase.dealer);
      finish(g);
      expect(g.hands.first.outcome, Outcome.win);
      expect(g.net, 200);
    });
    test('tens of different ranks may be split, others not', () {
      expect(table('Ks 6d Tc 9c').canSplit, isTrue);
      expect(table('Ks 6d 9c 9c').canSplit, isFalse);
    });
    test('stops at four hands', () {
      final g = table('8s 6d 8c Tc 8d 8h 8s 8c 8d 8h 8s');
      for (var i = 0; i < 6; i++) {
        g.split();
      }
      expect(g.hands, hasLength(4));
      expect(g.chips, 600);
    });
  });

  test('bets that cannot be made are refused', () {
    final g = Blackjack(chips: 50);
    expect(g.deal(51), isFalse);
    expect(g.deal(0), isFalse);
    expect(g.deal(-5), isFalse);
    expect(g.deal(50), isTrue);
    expect(g.phase == BlackjackPhase.settled || !g.deal(5), isTrue);
  });

  test('a broke player gets a new stake, others do not', () {
    expect((Blackjack(chips: 4)..rebuy()).chips, Blackjack.buyIn);
    expect((Blackjack(chips: 5)..rebuy()).chips, 5);
  });

  test('random play: chips add up, storage loses nothing, rounds end', () {
    for (var seed = 0; seed < 60; seed++) {
      final random = Random(seed);
      var g = Blackjack(
        chips: 5000,
        random: random,
        rules: BlackjackRules(
          decks: BlackjackRules.deckChoices[seed % 5],
          hitsSoft17: seed.isEven,
        ),
      );
      for (var round = 0; round < 60 && !g.isBroke; round++) {
        final before = g.chips;
        final bet = min(g.chips, 5 + random.nextInt(200));
        expect(g.deal(bet), isTrue);
        for (var step = 0; g.phase != BlackjackPhase.settled; step++) {
          expect(step, lessThan(100));
          final staked = g.hands.fold(g.insurance, (s, h) => s + h.bet);
          expect(g.chips + staked, before);
          expect(g.chips, greaterThanOrEqualTo(0));
          if (random.nextInt(3) == 0) {
            final json = jsonEncode(g.toJson());
            g = Blackjack.fromJson(
              (jsonDecode(json) as Map).cast(),
              random: random,
            );
            expect(jsonEncode(g.toJson()), json);
          }
          switch (g.phase) {
            case BlackjackPhase.insurance:
              g.insure(random.nextBool());
            case BlackjackPhase.dealer:
              g.dealerStep();
            case _:
              expect(g.hands[g.active].isDone, isFalse);
              expect(g.hands[g.active].value.total, lessThan(21));
              switch (random.nextInt(5)) {
                case 0 when g.canSplit:
                  g.split();
                case 1 when g.canDouble:
                  g.doubleDown();
                case 2:
                  g.stand();
                case _:
                  g.hit();
              }
          }
        }
        expect(g.chips, before + g.net);
        final house = HandValue.of(g.dealer);
        if (g.hands.any((h) => h.outcome == Outcome.win)) {
          expect(house.total, greaterThanOrEqualTo(17));
        }
      }
    }
  });

  test('damaged tables are refused', () {
    final good = table('Ts 6d 8s Tc').toJson();
    for (final (key, bad) in [
      ('phase', 'nonsense'),
      ('active', 7),
      ('decks', 3),
      ('chips', -1),
      ('shoe', [99]),
      ('dealer', <int>[]),
      ('hands', null),
    ]) {
      expect(
        () => Blackjack.fromJson({...good, key: bad}),
        throwsA(anything),
        reason: key,
      );
    }
  });
}
