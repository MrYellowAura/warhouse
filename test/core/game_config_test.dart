import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/game_config.dart';

void main() {
  test('the default game is playable', () {
    expect(const GameConfig().problem, isNull);
  });

  test('unplayable settings are explained', () {
    const base = GameConfig();
    for (final (config, word) in [
      (base.copyWith(smallBlind: 0), 'Blinds'),
      (base.copyWith(bigBlind: 0, smallBlind: 0), 'Blinds'),
      (base.copyWith(smallBlind: 30), 'small blind'),
      (base.copyWith(ante: 21), 'ante'),
      (base.copyWith(startingStack: 99), 'starting stack'),
    ]) {
      expect(config.problem, contains(word));
    }
    expect(base.copyWith(startingStack: 100).problem, isNull);
    expect(base.copyWith(smallBlind: 20, ante: 20).problem, isNull);
  });

  test('blinds never go down and the small blind stays the smaller', () {
    for (final (small, big, ante) in [(1, 1, 1), (1, 2, 0), (25, 50, 5)]) {
      final config = GameConfig(
        smallBlind: small,
        bigBlind: big,
        ante: ante,
        handsPerLevel: 1,
      );
      for (var hand = 2; hand < 40; hand++) {
        final level = config.levelForHand(hand);
        final before = config.levelForHand(hand - 1);
        expect(level, inInclusiveRange(before, before + 1));
        expect(
          config.bigBlindAt(level),
          greaterThanOrEqualTo(config.bigBlindAt(before)),
        );
        expect(
          config.smallBlindAt(level),
          inInclusiveRange(
            config.smallBlindAt(before),
            config.bigBlindAt(level),
          ),
        );
        expect(config.anteAt(level), ante == 0 ? 0 : greaterThan(0));
      }
    }
  });

  test('levels follow the hand number, or never change', () {
    const rising = GameConfig(handsPerLevel: 5);
    expect(
      [
        for (final h in [0, 1, 5, 6, 10, 11]) rising.levelForHand(h),
      ],
      [
        0, 0, 0, 1, 1, 2, //
      ],
    );
    expect(const GameConfig().levelForHand(5000), 0);
  });

  test('rebuys are for cash games', () {
    expect(const GameConfig().rebuysEnabled, isTrue);
    expect(const GameConfig(allowRebuy: false).rebuysEnabled, isFalse);
    expect(
      const GameConfig(format: GameFormat.tournament).rebuysEnabled,
      isFalse,
    );
  });

  test('settings from the network are clamped, never trusted', () {
    final nonsense = <Object?>[
      null, -1, 0, 1e300, double.nan, double.infinity, 'x', true, [], {}, //
    ];
    for (final key in const GameConfig().toJson().keys) {
      for (final value in nonsense) {
        final config = GameConfig.fromJson({
          ...const GameConfig().toJson(),
          key: value,
        });
        final reason = '$key: $value';
        expect(config.maxSeats, inInclusiveRange(2, 9), reason: reason);
        expect(config.bigBlind, greaterThan(0), reason: reason);
        expect(config.smallBlind, greaterThan(0), reason: reason);
        expect(config.startingStack, greaterThan(0), reason: reason);
        expect(config.turnSeconds, inInclusiveRange(0, 600), reason: reason);
      }
    }
    expect(GameConfig.fromJson(const {}), const GameConfig());
  });
}
