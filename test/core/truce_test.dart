import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/core/truce/enemies.dart';
import 'package:war_house/core/truce/seal.dart';
import 'package:war_house/core/truce/truce.dart';
import 'package:war_house/core/truce/truce_config.dart';
import 'package:war_house/core/truce/truce_view.dart';
import 'package:war_house/core/truce/verdict.dart';

const s = TruceChoice.share, b = TruceChoice.betray;

/// A duel from `SB` pairs, the first player's card first.
List<TruceRound> duel(String cards, [Map<int, (String?, String?)>? said]) => [
  for (final (i, pair) in cards.split(' ').indexed)
    TruceRound(
      const Pairing([(0, 1)]),
      [for (final c in pair.split('')) c == 'S' ? s : b],
      [said?[i]?.$1, said?[i]?.$2],
    ),
];

void main() {
  test('what a round pays', () {
    expect(
      [payoff(s, s), payoff(b, s), payoff(s, b), payoff(b, b)],
      [3, 5, 0, 1],
    );
    final rounds = duel('SS SB BS BB');
    expect([chipsOf(0, rounds), chipsOf(1, rounds)], [9, 9]);
  });

  group('pairs', () {
    for (var n = 2; n <= 8; n++) {
      test('$n players all meet before anybody meets again', () {
        final seats = [for (var i = 0; i < n; i++) i];
        final history = <TruceRound>[];
        final cycle = n.isEven ? n - 1 : n;
        for (var lap = 0; lap < 3; lap++) {
          final met = <(int, int)>{};
          final rested = <int>{};
          for (var r = 0; r < cycle; r++) {
            final p = pairUp(seats, history);
            expect(p.seats, seats);
            expect(p.rest == null, n.isEven);
            if (n > 2 && history.isNotEmpty) {
              for (final (a, c) in p.pairs) {
                expect(history.last.pairing.opponentOf(a), isNot(c));
              }
            }
            met.addAll(p.pairs);
            if (p.rest case final rest?) rested.add(rest);
            history.add(TruceRound(p, List.filled(n, s), List.filled(n, null)));
          }
          expect(met, hasLength(n * (n - 1) ~/ 2));
          expect(rested, hasLength(n.isEven ? 0 : n));
        }
        if (n.isOdd) {
          expect(chipsOf(0, history), 3 * (2 + 3 * (n - 1)));
        }
      });
    }

    test('nobody meets the last opponent again after somebody left', () {
      final history = <TruceRound>[];
      for (var r = 0; r < 4; r++) {
        history.add(
          TruceRound(
            pairUp([0, 1, 2, 3, 4, 5], history),
            List.filled(6, s),
            List.filled(6, null),
          ),
        );
      }
      final next = pairUp([0, 1, 3, 4, 5], history);
      for (final (a, c) in next.pairs) {
        expect(history.last.pairing.opponentOf(a), isNot(c));
      }
    });
  });

  group('locks', () {
    test('are SHA-256 of match, round, player, choice and salt', () {
      final open = TruceOpening.fresh(b, random: true);
      final lock = open.lockFor('m', 4, 'g1');
      expect(
        lock.card,
        '${sha256.convert(utf8.encode('m|4|g1|betray|${open.salt}'))}',
      );
      expect(TruceLock.fromJson(jsonDecode(jsonEncode(lock))), lock);
      final again = TruceOpening.fromJson(jsonDecode(jsonEncode(open)));
      expect(again.lockFor('m', 4, 'g1'), lock);
    });

    test('fit nothing else', () {
      final open = TruceOpening.fresh(s, random: true);
      final lock = open.lockFor('m', 1, 'g1');
      final other = TruceOpening(b, open.salt, open.roll, open.rollSalt);
      final roll = TruceOpening(s, open.salt, randomHex(16), open.rollSalt);
      expect(other.lockFor('m', 1, 'g1'), isNot(lock));
      expect(roll.lockFor('m', 1, 'g1'), isNot(lock));
      expect(open.lockFor('m', 2, 'g1'), isNot(lock));
      expect(open.lockFor('m', 1, 'g2'), isNot(lock));
      expect(open.lockFor('n', 1, 'g1'), isNot(lock));
      expect(
        TruceOpening.fresh(s, random: false).lockFor('m', 1, 'g1').card,
        isNot(lock.card),
        reason: 'equal cards must not look equal',
      );
    });

    test('refuse anything of another shape', () {
      for (final bad in [
        null, 'x', [1, null], ['ab', null], ['A' * 64, null], ['a' * 64], //
      ]) {
        expect(() => TruceLock.fromJson(bad), throwsA(anything));
      }
      for (final bad in [
        [0, 'short', null, null],
        [2, 'a' * 32, null, null],
        [0, 'a' * 32, 'a' * 32, null],
        ['share', 'a' * 32, null, null],
      ]) {
        expect(() => TruceOpening.fromJson(bad), throwsA(anything));
      }
    });
  });

  test('random matches last 7 rounds on average, and at least 3', () {
    const matches = 10000;
    final lengths = <int, int>{};
    var sum = 0;
    for (var i = 0; i < matches; i++) {
      final match = randomHex(16);
      var round = 1;
      while (!endsByChance(match, round, [randomHex(16), randomHex(16)])) {
        round++;
      }
      sum += round;
      lengths[round] = (lengths[round] ?? 0) + 1;
    }
    final mean = sum / matches;
    // ignore: avoid_print
    print(
      'Random mode over $matches matches: mean $mean, '
      'shortest ${lengths.keys.reduce(min)}, longest ${lengths.keys.reduce(max)}, '
      'ended right after round 3: ${lengths[3]! / matches}',
    );
    // The mean is 3 + 4. Its standard error is 0.045.
    expect(mean, closeTo(7, 0.23));
    expect(lengths.keys.reduce(min), 3);
    expect(lengths[3]! / matches, closeTo(0.2, 0.021));
  });

  test('one player alone cannot steer the end', () {
    // Whatever number the other one always takes, the chance stays the same.
    var ended = 0;
    for (var i = 0; i < 5000; i++) {
      if (endsByChance('match', 3, ['0' * 32, randomHex(16)])) ended++;
    }
    expect(ended / 5000, closeTo(0.2, 0.03));
  });

  group('enemies', () {
    /// The enemy's cards against [yours].
    String play(Enemy enemy, String yours, {PlayerReads? reads}) {
      final mine = <TruceChoice>[], own = <TruceChoice>[];
      final random = Random(5);
      for (final c in '$yours?'.split('')) {
        own.add(
          enemy.decide(
            yours: List.unmodifiable(mine),
            own: List.unmodifiable(own),
            random: random,
            reads: reads ?? PlayerReads(),
          ),
        );
        mine.add(c == 'B' ? b : s);
      }
      return [for (final c in own) c == s ? 'S' : 'B'].join();
    }

    test('the Mirror copies', () {
      expect(play(Enemy.mirror, 'SBBSB'), 'SSBBSB');
    });
    test('the Widow never forgives', () {
      expect(play(Enemy.widow, 'SSSSS'), 'SSSSSS');
      expect(
        play(Enemy.widow, 'SSBSSS'),
        'SSSBBB'
        'B',
      );
    });
    test('the Snake waits for three in a row', () {
      expect(play(Enemy.snake, 'SSBSSB'), 'SSSSSSS');
      expect(play(Enemy.snake, 'SBSSSSB'), 'SSSSSBBB');
    });
    test('the Gambler has no pattern', () {
      final random = Random(1);
      var shared = 0;
      for (var i = 0; i < 4000; i++) {
        final card = Enemy.gambler.decide(
          yours: [b, b, b],
          own: [b, b, b],
          random: random,
          reads: PlayerReads(),
        );
        if (card == s) shared++;
      }
      expect(shared / 4000, closeTo(0.5, 0.04));
    });

    /// Reads of somebody who always answers as [habit] says.
    PlayerReads student(TruceChoice Function(List<TruceChoice> enemy) habit) {
      final reads = PlayerReads();
      final random = Random(3);
      for (var match = 0; match < 40; match++) {
        final you = <TruceChoice>[], me = <TruceChoice>[];
        for (var r = 0; r < 10; r++) {
          final card = habit(me);
          reads.learn(you, me, card);
          you.add(card);
          me.add(random.nextBool() ? s : b);
        }
      }
      return reads;
    }

    test('the Old General knows whom to fear', () {
      final saint = student((_) => s);
      final traitor = student((_) => b);
      final fair = student((enemy) => enemy.lastOrNull ?? s);
      expect(play(Enemy.general, 'SSSSS', reads: saint), 'BBBBBB');
      expect(play(Enemy.general, 'BBBBB', reads: traitor), 'BBBBBB');
      expect(play(Enemy.general, 'SSSSS', reads: fair), 'SSSSSS');
      expect(saint.shareChance([s], [b]), greaterThan(0.9));
      expect(traitor.shareChance([b], [s]), lessThan(0.1));
    });

    test('what the General knows survives, and damage does not', () {
      final reads = student((enemy) => enemy.lastOrNull ?? s);
      final json = jsonDecode(jsonEncode(reads.toJson()));
      final again = PlayerReads.fromJson((json as Map).cast());
      expect(again.toJson(), reads.toJson());
      final damaged = PlayerReads.fromJson({
        'SS': [-1, 4],
        'SB': 'x',
        'XX': [1, 1],
        'BB': [1 << 50, 2],
      });
      expect(damaged.toJson().keys, ['BB']);
    });
  });

  group('words', () {
    test('what a message promises', () {
      for (final (text, claim) in [
        ('I will share. You have my word.', s),
        ("I won't betray you", s),
        ('Trust me this time.', s),
        ('I WILL BETRAY YOU', b),
        ("I'm not going to share", b),
        ('If you share, I share', null),
        ('Shall we share?', null),
        ('Will you betray me?', null),
        ('You betray everybody', null),
        ('Share or betray', null),
        ('I share. I betray.', null),
        ('Nice weather', null),
        ('', null),
      ]) {
        expect(claimOf(text), claim, reason: text);
      }
      expect(claimOf(null), isNull);
    });

    test('the biggest lie broke the longest truce', () {
      const word = 'I will share';
      final rounds = duel('BS SS SS BS BB SS', {
        0: (word, null),
        3: (word, null),
        4: (word, word),
        5: ('I will betray', word),
      });
      final lie = biggestLie(rounds)!;
      expect([lie.round, lie.seat, lie.victim], [4, 0, 1]);
      expect(liesIn(rounds), hasLength(5));
      expect(biggestLie(duel('SS BB', {0: (word, word)})), isNull);
    });

    test('titles', () {
      const word = 'I will share';
      TruceTitle of(String cards, [Map<int, (String?, String?)>? said]) =>
          titleOf(0, duel(cards, said));
      expect(of('SS SS SS'), TruceTitle.saint);
      expect(of('SB SB SS'), TruceTitle.martyr);
      expect(of('BS BB BB'), TruceTitle.warlord);
      expect(of('BS BB', {0: (word, null)}), TruceTitle.snake);
      expect(of('SB BB SS BS'), TruceTitle.avenger);
      expect(of('SS SS SS SS BS'), TruceTitle.diplomat);
      expect(of('BS BS SS'), TruceTitle.wolf);
      expect(of('BS SS BS SS'), TruceTitle.opportunist);
      expect(titleOf(0, const []), TruceTitle.ghost);
    });
  });

  test('messages are cut to 80 characters and cleaned', () {
    expect(TruceView.cleanMessage('x' * 500), 'x' * 80);
    expect(TruceView.cleanMessage('a\n\u202Eb\u0000  c'), 'a b c');
    expect(TruceView.cleanMessage(' \u200B '), isNull);
    expect(TruceView.cleanMessage(5), isNull);
    expect(TruceView.cleanMessage('\u{1F600}' * 100)!.runes, hasLength(80));
  });

  test('rules survive damaged data', () {
    const rules = TruceConfig(council: true, random: true, rounds: 15);
    expect(TruceConfig.fromJson(rules.toJson()), rules);
    expect(
      TruceConfig.fromJson({'rounds': 7, 'turn': 'x', 'random': 1}),
      const TruceConfig(),
    );
  });
}
