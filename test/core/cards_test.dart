import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/cards.dart';

void main() {
  group('PlayingCard', () {
    test('there are 52 different cards with stable ids', () {
      expect(PlayingCard.all, hasLength(52));
      expect(PlayingCard.all.toSet(), hasLength(52));
      for (var id = 0; id < 52; id++) {
        final card = PlayingCard.fromId(id);
        expect(card.id, id);
        expect(PlayingCard.of(card.rank, card.suit), same(card));
        expect(PlayingCard.parse(card.code), same(card));
        expect(card.code, matches(RegExp(r'^[2-9tjqka][cdhs]$')));
      }
    });

    test('codes are read in any case, with 10 or T', () {
      final ten = PlayingCard.of(10, Suit.hearts);
      for (final code in ['th', 'Th', 'TH', '10h', ' 10H ']) {
        expect(PlayingCard.parse(code), ten, reason: code);
      }
    });

    test('nonsense is not a card', () {
      for (final code in ['', 'a', '1h', 'ax', 'ah5', '10', '110h', 'h10']) {
        expect(
          () => PlayingCard.parse(code),
          throwsFormatException,
          reason: '"$code"',
        );
      }
    });

    test('labels and spoken names', () {
      expect(PlayingCard.parse('as').rankLabel, 'A');
      expect(PlayingCard.parse('td').rankLabel, '10');
      expect(PlayingCard.parse('as').spokenName, 'ace of spades');
      expect(PlayingCard.parse('td').spokenName, '10 of diamonds');
      expect(Suit.values.where((s) => s.isRed), [Suit.diamonds, Suit.hearts]);
    });
  });

  group('Deck', () {
    test('deals every card once', () {
      final deck = Deck.shuffled(Random(1));
      final dealt = [for (var i = 0; i < 52; i++) deck.deal()];
      expect(dealt.toSet(), hasLength(52));
      expect(deck.remaining, 0);
      expect(deck.deal, throwsRangeError);
    });

    test('a stacked deck deals in the order given', () {
      final cards = PlayingCard.parseAll('as kd 7h');
      final deck = Deck.stacked(cards);
      expect([deck.deal(), deck.deal(), deck.deal()], cards);
    });

    test('the shuffle has no bias by position', () {
      // Chi-squared over the first card dealt: 51 degrees of freedom, so a
      // fair shuffle stays below 100 all but once in 20,000 runs.
      const rounds = 52 * 400;
      final random = Random(9);
      final seen = List.filled(52, 0);
      for (var i = 0; i < rounds; i++) {
        seen[Deck.shuffled(random).deal().id]++;
      }
      const expected = rounds / 52;
      final chiSquared = seen.fold(
        0.0,
        (sum, n) => sum + pow(n - expected, 2) / expected,
      );
      expect(chiSquared, lessThan(100));
    });
  });
}
