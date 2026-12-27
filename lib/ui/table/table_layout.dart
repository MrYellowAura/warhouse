import 'dart:math';
import 'dart:ui';

/// Where one player's things go.
class SeatSlot {
  const SeatSlot({
    required this.rect,
    required this.bet,
    required this.dealer,
    required this.cardsOnLeft,
  });

  /// The player's pod, or for the hero the whole zone.
  final Rect rect;

  /// Centre of the chips in front of the player.
  final Offset bet;

  /// Centre of the dealer button when this player has it.
  final Offset dealer;

  /// Which side of the avatar the face-down cards sit on.
  final bool cardsOnLeft;
}

/// Positions of everything on the table, for any size and 2 to 9 players.
///
/// Two arrangements: tall, for portrait screens, stacks the seats in rows down
/// both sides with the board between them; wide puts most seats along the top.
/// All sizes derive from one [scale], the largest that fits, and whatever room
/// is left over makes the board and the hero's cards bigger.
class TableLayout {
  TableLayout._({
    required this.size,
    required this.tall,
    required this.scale,
    required this.heroScale,
    required this.surface,
    required this.slots,
    required this.heroCards,
    required this.heroPlate,
    required this.heroHand,
    required this.heroCardWidth,
    required this.board,
    required this.boardCardWidth,
    required this.pot,
    required this.potWidth,
  });

  factory TableLayout(Size size, int players) {
    assert(players >= 1 && players <= 9);
    final opponents = max(1, players - 1);
    return size.width < size.height * 1.05
        ? _tall(size, opponents)
        : _wide(size, opponents);
  }

  // Sizes at scale 1.
  static const podWidth = 74.0;
  static const podHeight = 90.0;
  static const betWidth = 66.0;
  static const betHeight = 22.0;
  static const _maxScale = 1.6;
  static const _minScale = 0.55;

  /// Corners of a wide table kept free for buttons and blinds.
  static const wideCorner = 100.0;

  /// Width of five cards and the gaps between them, in card widths.
  static const boardCards = 5.32;

  final Size size;
  final bool tall;
  final double scale;
  final double heroScale;

  /// Outer edge of the table.
  final Rect surface;

  /// The hero first, then clockwise.
  final List<SeatSlot> slots;

  final Rect heroCards;
  final Rect heroPlate;

  /// Line for the name of the hero's hand.
  final Rect heroHand;
  final double heroCardWidth;

  final Rect board;
  final double boardCardWidth;

  /// Centre of the pot.
  final Offset pot;

  /// Free width around the pot.
  final double potWidth;

  /// Opponents at the top, in rows above the board, and beside the hero.
  static (int top, int above, int below) _tallRows(int n) => switch (n) {
    1 => (1, 0, 0),
    2 => (2, 0, 0),
    3 => (1, 1, 0),
    4 => (2, 1, 0),
    5 => (1, 1, 1),
    6 => (2, 1, 1),
    7 => (1, 2, 1),
    _ => (2, 2, 1),
  };

  static TableLayout _tall(Size size, int opponents) {
    final w = size.width;
    final h = size.height;
    final (top, above, below) = _tallRows(opponents);

    const heroHeight = 130.0;
    const topStep = podHeight * 0.8;
    const rowStep = podHeight + 6;
    const strip = betHeight + 4;
    const cardUnit = 54.0;
    final need =
        (above > 0 ? topStep + above * rowStep + 4 : podHeight + strip + 32) +
        cardUnit * 1.4 +
        strip +
        heroHeight;

    final s = min(
      (w - 24) / (podWidth * 4),
      (h - 4) / need,
    ).clamp(_minScale, _maxScale);
    var slack = max(0.0, h - 4 - need * s);

    // The rail runs along the screen edge, the board stays on the felt.
    final felt = w - 2 * (podWidth * 0.12 + 15 + 6) * s;
    final card = [
      felt / boardCards,
      70 * s,
      cardUnit * s + slack * 0.35 / 1.4,
    ].reduce(min);
    slack = max(0, slack - (card - cardUnit * s) * 1.4);

    final heroScale = min(s * 1.4, s + slack * 0.4 / heroHeight);
    slack = max(0, slack - (heroScale - s) * heroHeight);

    // Spread what is left evenly, but keep the group together on very tall
    // screens.
    final gap = min(slack / (above + 3), 46 * s);
    final pad = (slack - gap * (above + 3)) / 2;

    final podW = podWidth * s;
    final podH = podHeight * s;
    final topY = 2 + pad;
    var y = topY + (above > 0 ? topStep : podHeight + strip) * s + gap;
    final rows = <double>[];
    for (var i = 0; i < above; i++) {
      rows.add(y);
      y += rowStep * s + gap;
    }
    y += (above > 0 ? 4 : 32) * s;
    final board = Rect.fromCenter(
      center: Offset(w / 2, y + card * 0.7),
      width: card * boardCards,
      height: card * 1.4,
    );
    final pot = Offset(w / 2, board.top - 18 * s);
    final heroTop = min(
      board.bottom + strip * s + gap,
      h - heroHeight * heroScale - 2,
    );
    final betLine = (board.bottom + heroTop) / 2;

    final cardW = 56 * heroScale;
    final heroCards = Rect.fromLTWH(
      w / 2 - cardW * 0.875,
      heroTop,
      cardW * 1.75,
      cardW * 1.4,
    );
    final plateWidth = below > 0
        ? min(158 * heroScale, w - 2 * podW - 24)
        : min(152 * heroScale, w - 24);
    final heroPlate = Rect.fromLTWH(
      (w - plateWidth) / 2,
      heroTop + 66 * heroScale,
      plateWidth,
      44 * heroScale,
    );
    final heroHand = Rect.fromLTWH(
      heroPlate.left,
      heroPlate.bottom + 2 * heroScale,
      plateWidth,
      18 * heroScale,
    );

    SeatSlot side(double y, {required bool left, double? betY}) {
      final rect = Rect.fromLTWH(left ? 3 : w - 3 - podW, y, podW, podH);
      final beside = podW + 7 + betWidth * s / 2;
      final x = betY == null ? beside : podW * 0.5 + 3;
      return SeatSlot(
        rect: rect,
        bet: Offset(left ? x : w - x, betY ?? y + podH * 0.58),
        dealer: Offset(
          left ? rect.right - 5 * s : rect.left + 5 * s,
          y + 11 * s,
        ),
        cardsOnLeft: !left,
      );
    }

    SeatSlot atTop(double x, {required double betX}) => SeatSlot(
      rect: Rect.fromLTWH(x - podW / 2, topY, podW, podH),
      bet: Offset(betX, topY + podH + 12 * s),
      dealer: Offset(x - podW / 2 + 5 * s, topY + 11 * s),
      cardsOnLeft: false,
    );

    final lowTop = max(
      board.bottom + strip * s,
      heroTop + (heroHeight * heroScale - podH) * 0.45,
    );
    final spread = above == 0
        ? w * 0.24
        : min(max(podW / 2 + 6 * s, w * 0.15), w / 2 - podW * 1.5 - 6);

    final slots = [
      SeatSlot(
        rect: Rect.fromLTRB(
          heroPlate.left,
          heroTop,
          heroPlate.right,
          heroHand.bottom,
        ),
        bet: Offset(w / 2, betLine),
        dealer: Offset(
          heroCards.left - 15 * s,
          heroCards.top + heroCards.height * 0.55,
        ),
        cardsOnLeft: false,
      ),
      for (var i = 0; i < below; i++)
        side(lowTop, left: true, betY: lowTop - strip * s / 2),
      for (final y in rows.reversed) side(y, left: true),
      if (top == 1)
        atTop(w / 2, betX: w / 2)
      else ...[
        atTop(w / 2 - spread, betX: w / 2 - max(36 * s, spread * 0.6)),
        atTop(w / 2 + spread, betX: w / 2 + max(36 * s, spread * 0.6)),
      ],
      for (final y in rows) side(y, left: false),
      for (var i = 0; i < below; i++)
        side(lowTop, left: false, betY: lowTop - strip * s / 2),
    ];

    return TableLayout._(
      size: size,
      tall: true,
      scale: s,
      heroScale: heroScale,
      surface: Rect.fromLTRB(
        podW * 0.12,
        topY + podH * 0.44,
        w - podW * 0.12,
        min(heroPlate.center.dy + 4, h - 2),
      ),
      slots: slots,
      heroCards: heroCards,
      heroPlate: heroPlate,
      heroHand: heroHand,
      heroCardWidth: cardW,
      board: board,
      boardCardWidth: card,
      pot: pot,
      potWidth: above > 0 ? w - 2 * podW - 20 : w - 40,
    );
  }

  static (int top, int middle, int bottom) _wideRows(int n) => switch (n) {
    1 => (1, 0, 0),
    2 => (2, 0, 0),
    3 => (1, 1, 0),
    4 => (2, 1, 0),
    5 => (3, 1, 0),
    6 => (2, 1, 1),
    7 => (3, 1, 1),
    _ => (4, 1, 1),
  };

  static TableLayout _wide(Size size, int opponents) {
    final w = size.width;
    final h = size.height;
    final (top, middle, bottom) = _wideRows(opponents);

    const heroHeight = 78.0;
    const strip = betHeight + 4;
    const potLine = 30.0;
    const cardUnit = 46.0;
    const need =
        podHeight + strip + potLine + cardUnit * 1.4 + strip + heroHeight;

    // On very wide windows the seats stay around a table of sensible shape.
    final span = min(w, h * 2.1);
    final left = (w - span) / 2;
    final corner = max(0.0, wideCorner - left);

    final s = [
      w / 600,
      (h - 6) / need,
      (span - 2 * corner) / (top * (podWidth + 8) + (middle > 0 ? 24 : 0)),
    ].reduce(min).clamp(_minScale, _maxScale);
    var slack = max(0.0, h - 6 - need * s);
    final podW = podWidth * s;
    final podH = podHeight * s;

    final card = [
      (span - 2 * (middle > 0 ? podW + betWidth * s + 16 : 20)) / boardCards,
      74 * s,
      cardUnit * s + slack * 0.35 / 1.4,
    ].reduce(min);
    slack = max(0, slack - (card - cardUnit * s) * 1.4);

    const plateUnit = 140.0;
    const cardsUnit = 54 * 1.75;
    const zoneUnit = plateUnit + 8 + cardsUnit;
    final lowX = left + span * 0.2;
    final heroRoom = bottom > 0
        ? (w / 2 - lowX - podW / 2 - 8) * 2 / zoneUnit
        : double.infinity;
    final heroScale = [
      s * 1.35,
      max(s * 0.9, heroRoom),
      s + slack * 0.4 / heroHeight,
    ].reduce(min);
    slack = max(0, slack - (heroScale - s) * heroHeight);

    final gap = min(slack / 4, 40 * s);
    final pad = (slack - gap * 4) / 2;

    final topY = 2 + pad + gap * 0.4;
    final pot = Offset(w / 2, topY + podH + (strip + potLine / 2) * s + gap);
    final board = Rect.fromLTWH(
      w / 2 - card * boardCards / 2,
      pot.dy + potLine / 2 * s + gap * 0.4,
      card * boardCards,
      card * 1.4,
    );
    final heroTop = h - heroHeight * heroScale - 4 - pad;
    final betLine = (board.bottom + heroTop) / 2;

    final zoneLeft = w / 2 - zoneUnit * heroScale / 2;
    final cardW = 54 * heroScale;
    final heroPlate = Rect.fromLTWH(
      zoneLeft,
      heroTop + 26 * heroScale,
      plateUnit * heroScale,
      50 * heroScale,
    );
    final heroCards = Rect.fromLTWH(
      zoneLeft + (plateUnit + 8) * heroScale,
      heroTop,
      cardW * 1.75,
      cardW * 1.4,
    );
    final heroHand = Rect.fromLTWH(
      zoneLeft,
      heroTop + 4 * heroScale,
      plateUnit * heroScale,
      19 * heroScale,
    );

    final midY = bottom > 0 ? h * 0.42 : board.center.dy;
    SeatSlot atSide({required bool onLeft}) {
      final rect = Rect.fromLTWH(
        onLeft ? left + 4 : left + span - 4 - podW,
        midY - podH / 2,
        podW,
        podH,
      );
      final reach = 7 + betWidth * s / 2;
      return SeatSlot(
        rect: rect,
        bet: Offset(
          onLeft ? rect.right + reach : rect.left - reach,
          midY + 6 * s,
        ),
        dealer: Offset(
          onLeft ? rect.right - 5 * s : rect.left + 5 * s,
          rect.top + 11 * s,
        ),
        cardsOnLeft: !onLeft,
      );
    }

    SeatSlot atBottom({required bool onLeft}) {
      final x = onLeft ? lowX : w - lowX;
      final y = h - podH - 4 - pad;
      return SeatSlot(
        rect: Rect.fromLTWH(x - podW / 2, y, podW, podH),
        bet: Offset(x + (onLeft ? 4 : -4) * s, y - strip * s / 2),
        dealer: Offset(
          x + (onLeft ? podW / 2 - 5 * s : 5 * s - podW / 2),
          y + 11 * s,
        ),
        cardsOnLeft: !onLeft,
      );
    }

    // Top seats divide the width between the corners into equal parts.
    final clear = max(corner, middle > 0 ? podW + 6 : 0.0);
    final from = left + clear + (span - 2 * clear) * (top <= 2 ? 0.06 : 0);
    final to = w - from;
    final step = (to - from) / top;
    SeatSlot atTop(int i) {
      final x = from + step * (i + 0.5);
      return SeatSlot(
        rect: Rect.fromLTWH(x - podW / 2, topY, podW, podH),
        bet: Offset(x + (w / 2 - x) * 0.08, topY + podH + strip * s / 2),
        dealer: Offset(x - podW / 2 + 5 * s, topY + 11 * s),
        cardsOnLeft: false,
      );
    }

    return TableLayout._(
      size: size,
      tall: false,
      scale: s,
      heroScale: heroScale,
      surface: Rect.fromLTRB(
        left + 4 + podW * 0.45,
        topY + podH * 0.44,
        left + span - 4 - podW * 0.45,
        min(heroPlate.center.dy + 6, h - 2),
      ),
      slots: [
        SeatSlot(
          rect: Rect.fromLTRB(
            zoneLeft,
            heroTop,
            heroCards.right,
            heroPlate.bottom,
          ),
          bet: Offset(w / 2, betLine),
          dealer: Offset(heroCards.right + 15 * s, heroCards.center.dy),
          cardsOnLeft: false,
        ),
        for (var i = 0; i < bottom; i++) atBottom(onLeft: true),
        for (var i = 0; i < middle; i++) atSide(onLeft: true),
        for (var i = 0; i < top; i++) atTop(i),
        for (var i = 0; i < middle; i++) atSide(onLeft: false),
        for (var i = 0; i < bottom; i++) atBottom(onLeft: false),
      ],
      heroCards: heroCards,
      heroPlate: heroPlate,
      heroHand: heroHand,
      heroCardWidth: cardW,
      board: board,
      boardCardWidth: card,
      pot: pot,
      potWidth: min(span * 0.5, board.width * 1.3),
    );
  }
}
