import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/bots/bot_profile.dart';
import 'package:velvet_river/core/game_config.dart';

import '../support/bot_arena.dart';

/// The arena throws as soon as the table refuses a bot's decision.
void main() {
  final everyone = [for (final b in BotProfile.all) b.id];
  for (final limit in BettingLimit.values) {
    for (final (name, stack) in [('short', 130), ('deep', 20000)]) {
      test('${limit.name} with $name stacks and rising blinds', () async {
        final arena = BotArena(
          everyone,
          seed: limit.index,
          config: GameConfig(
            limit: limit,
            startingStack: stack,
            ante: 3,
            handsPerLevel: 5,
            turnSeconds: 0,
            maxSeats: 9,
          ),
        );
        for (final players in [2, 5, 9]) {
          await arena.play(sessions: 12, players: players);
        }
        final net = arena.records.values.fold(0, (sum, r) => sum + r.net);
        expect(net, 0, reason: 'what one wins another loses');
      });
    }
  }
}
