import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/cards.dart';
import 'package:war_house/core/hand_evaluator.dart';

HandRank rankOf(String cards) =>
    HandEvaluator.evaluate(PlayingCard.parseAll(cards));

void main() {
  group('names the hand and picks its five cards', () {
    // cards, category, description, best five (null where suits are a free
    // choice between equal cards).
    const cases = [
      (
        'as ks qs js ts 9s 8s',
        HandCategory.royalFlush,
        'Royal flush',
        'as ks qs js ts',
      ),
      (
        'ah 2h 3h 4h 5h kd kc',
        HandCategory.straightFlush,
        'Straight flush to the five',
        '5h 4h 3h 2h ah',
      ),
      (
        'ah 2h 3h 4h 5h 6h kd',
        HandCategory.straightFlush,
        'Straight flush to the six',
        '6h 5h 4h 3h 2h',
      ),
      (
        // An ace-high straight and a lower straight flush.
        '6d 7d 8d 9d td jc qc',
        HandCategory.straightFlush,
        'Straight flush to the ten',
        'td 9d 8d 7d 6d',
      ),
      ('9c 9d 9h 9s kd kc ks', HandCategory.fourOfAKind, 'Four nines', null),
      (
        '6c 6d 6h 6s 2d 3c 5s',
        HandCategory.fourOfAKind,
        'Four sixes',
        '6s 6h 6d 6c 5s',
      ),
      (
        'kc kd kh 4s 4d 4c 2h',
        HandCategory.fullHouse,
        'Full house, kings over fours',
        null,
      ),
      (
        // A set and two pairs: the higher pair fills the house.
        '3c 3d 3h qs qd 9c 9h',
        HandCategory.fullHouse,
        'Full house, threes over queens',
        '3h 3d 3c qs qd',
      ),
      (
        'as js 9s 6s 4s 3s 2d',
        HandCategory.flush,
        'Flush, ace high',
        'as js 9s 6s 4s',
      ),
      (
        'kd jd 9d 7d 5d 3d 2d',
        HandCategory.flush,
        'Flush, king high',
        'kd jd 9d 7d 5d',
      ),
      (
        // Trips and a flush: the flush is better.
        '8c 8d 8h kh 5h 4h 2h',
        HandCategory.flush,
        'Flush, king high',
        'kh 8h 5h 4h 2h',
      ),
      (
        'ac 2d 3h 4s 5c kd kh',
        HandCategory.straight,
        'Straight to the five',
        '5c 4s 3h 2d ac',
      ),
      (
        'ac kd qh js tc 3d 2h',
        HandCategory.straight,
        'Straight to the ace',
        'ac kd qh js tc',
      ),
      (
        '3c 4d 5h 6s 7c 8d 9h',
        HandCategory.straight,
        'Straight to the nine',
        '9h 8d 7c 6s 5h',
      ),
      (
        // Three of a kind inside a straight.
        '7c 7d 7h 8s 9c td jh',
        HandCategory.straight,
        'Straight to the jack',
        null,
      ),
      (
        // No wrap-around straights.
        'jc qd kh as 2c 3d 7h',
        HandCategory.highCard,
        'Ace high',
        'as kh qd jc 7h',
      ),
      (
        '5c 5d 5h ks qc 9d 2h',
        HandCategory.threeOfAKind,
        'Three fives',
        '5h 5d 5c ks qc',
      ),
      (
        'jc jd 8h 8s 5c 5d ah',
        HandCategory.twoPair,
        'Two pair, jacks and eights',
        'jd jc 8s 8h ah',
      ),
      (
        // Three pairs where the third pair beats the odd card as a kicker.
        'jc jd 8h 8s 7c 7d 2h',
        HandCategory.twoPair,
        'Two pair, jacks and eights',
        null,
      ),
      (
        '6c 6h ks qc 9d 3h 2c',
        HandCategory.pair,
        'Pair of sixes',
        '6h 6c ks qc 9d',
      ),
      (
        'ks jc 9d 7h 5c 3d 2h',
        HandCategory.highCard,
        'King high',
        'ks jc 9d 7h 5c',
      ),
    ];
    for (final (cards, category, description, best) in cases) {
      test('$cards is ${description.toLowerCase()}', () {
        final rank = rankOf(cards);
        expect(rank.category, category);
        expect(rank.description, description);
        expect(rank.best, hasLength(5));
        expect(rank.best.toSet(), hasLength(5));
        if (best != null) expect(rank.best, PlayingCard.parseAll(best));
      });
    }

    test('a lower straight flush beats a higher straight and flush', () {
      final rank = rankOf('5s 6s 7s 8s 9s as td');
      expect(rank.description, 'Straight flush to the nine');
      expect(rank.best, PlayingCard.parseAll('9s 8s 7s 6s 5s'));
    });

    test(
      'a flush and a straight in different cards are not a straight flush',
      () {
        expect(rankOf('9h 8h 7h 6h 5d kh 2c').category, HandCategory.flush);
        expect(rankOf('9h 8h 7h 6h 5d kc 2c').category, HandCategory.straight);
      },
    );
  });

  group('before the flop', () {
    test('a pocket pair and high cards are named', () {
      expect(rankOf('as ad').description, 'Pair of aces');
      expect(rankOf('7c 2d').description, 'Seven high');
      expect(rankOf('7c 2d').best, PlayingCard.parseAll('7c 2d'));
    });

    test('three and four cards are ranked without inventing kickers', () {
      expect(rankOf('9c 9d 9h').category, HandCategory.threeOfAKind);
      expect(rankOf('9c 9d 4h 4s').category, HandCategory.twoPair);
      expect(rankOf('2h 3h 4h 5h').category, HandCategory.highCard);
      expect(rankOf('2h 3h 4h 5h').best, hasLength(4));
    });
  });

  group('kickers', () {
    void beats(String better, String worse) => expect(
      rankOf(better).compareTo(rankOf(worse)),
      greaterThan(0),
      reason: '$better should beat $worse',
    );
    void ties(String a, String b) =>
        expect(rankOf(a).compareTo(rankOf(b)), 0, reason: '$a should tie $b');

    test('only the best five cards count', () {
      const board = 'as ah kd qc jh';
      ties('9c 8d $board', '3c 2d $board');
      ties('2c 3d ts js qs ks as', '9c 9d ts js qs ks as');
      // The sixth flush card does not break a tie.
      ties('2h ad kh jh 9h 7h 5h', '3h ac kh jh 9h 7h 5h');
    });

    test('decide between equal pairs, two pairs, trips and quads', () {
      const board = 'as ah 9d 6c 3h';
      beats('kc 2d $board', 'qc jd $board');
      beats('kc 9c 8s 8h 7d 3d 2c', 'qc 9h 8s 8h 7d 3d 2c');
      beats('ac 7d 7h 7s 4d 3c 2s', 'kc 7d 7h 7s 4d 3c 2s');
      beats('ac 7c 7d 7h 7s 3c 2s', 'kc 7c 7d 7h 7s 3c 2s');
      ties('kc 2d 7c 7d 7h 7s ad', 'qc jd 7c 7d 7h 7s ad');
    });

    test('the wheel is the lowest straight', () {
      beats('2c 3d 4h 5s 6c', 'ac 2d 3h 4s 5c');
      beats('ac 2d 3h 4s 5c', 'ac ad ah ks qc');
      beats('2c 3c 4c 5c 6c', 'ad 2d 3d 4d 5d');
    });

    test('full houses compare the three before the two', () {
      beats('3c 3d 3h 2s 2d', '2c 2h 2s ac ad');
      beats('9c 9d 9h ks kd', '9c 9d 9h qs qd');
    });

    test('suits never break a tie', () {
      ties('ac kc qc jc 9c', 'as ks qs js 9s');
    });

    test('the order of the cards does not matter', () {
      ties('ac 2d 3h 4s 5c 9d 9h', '9h 5c 3h ac 4s 9d 2d');
    });
  });

  group('the cards that make the hand, without kickers', () {
    for (final (cards, made) in [
      ('Ah Qd 9s 6c 3h 2d 4s', 'Ah'),
      ('Th Td As 8c 4h 2d 6s', 'Td Th'),
      ('Jh Jc 6d 6s Ac 2d 3s', 'Jh Jc 6d 6s'),
      ('Jh Jc 6d 6s 2c 2d As', 'Jh Jc 6d 6s'),
      ('9s 9d 9c Kh 3d 2s 5h', '9s 9d 9c'),
      ('Qc Qd Qh Qs 4d Ah 2s', 'Qc Qd Qh Qs'),
      ('8c 7d 6s 5h 4c Ad Kd', '8c 7d 6s 5h 4c'),
      ('Ad Jd 8d 5d 2d Ks Kc', 'Ad Jd 8d 5d 2d'),
      ('Kh Ks Kd 7c 7h As Qd', 'Kh Ks Kd 7c 7h'),
    ]) {
      test(cards, () {
        final rank = HandEvaluator.evaluate(PlayingCard.parseAll(cards));
        expect(rank.made.toSet(), PlayingCard.parseAll(made).toSet());
      });
    }
  });
}
