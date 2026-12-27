import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/ui/table/table_layout.dart';

/// Geometry of the table over every sensible size of the space it can get,
/// which is the screen without the action bar and the title row. The smallest
/// phones leave it 320x404 upright and 568x262 on their side.
void main() {
  Iterable<Size> sizes() sync* {
    for (var width = 300.0; width <= 1920; width += 30) {
      for (var height = 260.0; height <= 1100; height += 30) {
        if (max(width, height) >= 380) yield Size(width, height);
      }
    }
  }

  void check(
    String description,
    String? Function(TableLayout layout) problemOf,
  ) {
    test(description, () {
      final problems = <String>[];
      var layouts = 0;
      for (final size in sizes()) {
        for (var players = 2; players <= 9; players++) {
          layouts++;
          final problem = problemOf(TableLayout(size, players));
          if (problem != null) {
            problems.add('$size, $players players: $problem');
          }
        }
      }
      expect(
        problems,
        isEmpty,
        reason:
            '${problems.length} of $layouts:\n${problems.take(8).join('\n')}',
      );
    });
  }

  /// Rounding, and edges that only touch.
  const slack = 0.5;
  bool apart(Rect a, Rect b) => !a.deflate(slack).overlaps(b.deflate(slack));

  Rect betOf(TableLayout l, SeatSlot slot) => Rect.fromCenter(
    center: slot.bet,
    width: TableLayout.betHeight * l.scale,
    height: TableLayout.betHeight * l.scale,
  );

  check('every seat is on the screen', (l) {
    final screen = (Offset.zero & l.size).inflate(slack);
    for (final (i, slot) in l.slots.indexed) {
      if (!screen.contains(slot.rect.topLeft) ||
          !screen.contains(slot.rect.bottomRight)) {
        return 'seat $i at ${slot.rect}';
      }
    }
    return null;
  });

  check('no two seats overlap', (l) {
    for (var i = 0; i < l.slots.length; i++) {
      for (var j = i + 1; j < l.slots.length; j++) {
        if (!apart(l.slots[i].rect, l.slots[j].rect)) {
          return 'seats $i and $j: ${l.slots[i].rect} ${l.slots[j].rect}';
        }
      }
    }
    return null;
  });

  check('the board covers no seat and stays on the screen', (l) {
    if (l.board.left < 0 || l.board.right > l.size.width) return '${l.board}';
    for (final (i, slot) in l.slots.indexed) {
      if (!apart(l.board, slot.rect)) return 'seat $i: ${l.board} ${slot.rect}';
    }
    return null;
  });

  check('chips in front of a player cover neither the board nor a seat', (l) {
    for (final (i, slot) in l.slots.indexed) {
      final bet = betOf(l, slot);
      if (!apart(bet, l.board)) return 'bet $i on the board';
      for (final (j, other) in l.slots.indexed) {
        if (!apart(bet, other.rect)) return 'bet $i on seat $j';
      }
    }
    return null;
  });
}
