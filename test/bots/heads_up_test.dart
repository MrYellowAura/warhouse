import 'package:flutter_test/flutter_test.dart';

import '../support/bot_arena.dart';

/// One against one, five stars against one star.
void main() {
  for (final strong in ['silas', 'duchess']) {
    for (final (weak, sessions) in [('finn', 40), ('tilly', 250)]) {
      test('$strong beats $weak', () async {
        final arena = BotArena([strong, weak], seed: 7);
        await arena.play(sessions: sessions);
        expect(
          arena[strong].net,
          greaterThan(0),
          reason: '${arena[strong]}\n${arena[weak]}',
        );
      });
    }
  }
}
