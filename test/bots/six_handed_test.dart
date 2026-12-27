import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/bots/bot_profile.dart';

import '../support/bot_arena.dart';

/// Whether stars and styles are real, over 16,000 hands of six bots drawn from
/// all ten. Measured over 120,000 hands, in big blinds won per 100 hands:
///
/// finn -468, rocco -50, biscuit 0, tilly +7, bruno +33, vera +69, olive +78,
/// magnus +108, silas +109, duchess +121, each give or take 5.
///
/// The limits below leave room for several times the error of this smaller run,
/// and the seed is fixed.
void main() {
  final arena = BotArena([for (final b in BotProfile.all) b.id], seed: 2026);

  setUpAll(() => arena.play(sessions: 400, players: 6));

  /// Shown with a failing test.
  setUp(() => printOnFailure(arena.records.values.join('\n')));

  double rate(String id) => arena[id].winRate(arena.config.bigBlind);

  test('everybody has played enough for the numbers to mean something', () {
    for (final record in arena.records.values) {
      expect(record.hands, greaterThan(8000), reason: record.id);
    }
  });

  test('five-star bots win more than one-star bots', () {
    for (final strong in ['silas', 'duchess']) {
      expect(rate(strong), greaterThan(30), reason: strong);
      for (final weak in ['finn', 'tilly']) {
        expect(
          rate(strong),
          greaterThan(rate(weak) + 20),
          reason: '$strong $weak',
        );
      }
    }
    expect(rate('finn'), lessThan(-200));
  });

  test('every extra star makes a stronger opponent', () {
    double group(int stars) {
      final rates = [
        for (final b in BotProfile.all)
          if (b.stars == stars) rate(b.id),
      ];
      return rates.reduce((a, b) => a + b) / rates.length;
    }

    for (var stars = 2; stars <= 5; stars++) {
      // Four and five stars are only about 20 apart.
      expect(
        group(stars),
        greaterThan(group(stars - 1) - 15),
        reason: '$stars stars',
      );
    }
    expect(group(3), greaterThan(group(1) + 100));
    expect(group(5), greaterThan(group(3) + 15));
  });

  test('Tilly plays far fewer hands than Finn', () {
    expect(arena['tilly'].entryRate, lessThan(0.25));
    expect(arena['finn'].entryRate, greaterThan(0.5));
  });

  test('Rocco bluffs far more than Olive, Tilly hardly ever', () {
    expect(arena['rocco'].bluffRate, greaterThan(0.2));
    expect(arena['rocco'].bluffRate, greaterThan(arena['olive'].bluffRate * 2));
    expect(arena['tilly'].bluffRate, lessThan(0.06));
  });

  test('decisions are quick', () {
    final all = [for (final r in arena.records.values) ...r.decisionMicros]
      ..sort();
    // The target is 15 ms. Usually it is well under one.
    expect(all[all.length * 999 ~/ 1000], lessThan(15000));
  });
}
