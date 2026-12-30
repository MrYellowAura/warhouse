import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../core/cards.dart';
import '../../services/settings.dart';
import 'asset_image.dart';

/// Height of a card divided by its width.
const kCardAspect = 504 / 360;

const _red = Color(0xFFB3324A);
const _black = Color(0xFF1B2226);
const _blue = Color(0xFF2B63A8);
const _green = Color(0xFF2E7A47);

Color suitColor(Suit suit, {required bool fourColour, bool onDark = false}) {
  final base = switch (suit) {
    Suit.hearts => _red,
    Suit.diamonds => fourColour ? _blue : _red,
    Suit.clubs => fourColour ? _green : _black,
    Suit.spades => _black,
  };
  if (!onDark) return base;
  return switch (base) {
    _red => Felt.garnetHi,
    _blue => const Color(0xFF7FB2EE),
    _green => const Color(0xFF7CC795),
    _ => Felt.ivory,
  };
}

String cardAsset(PlayingCard card, {required bool fourColour}) {
  final recoloured =
      fourColour && (card.suit == Suit.diamonds || card.suit == Suit.clubs);
  final folder = recoloured ? 'four_color' : 'standard';
  return 'assets/cards/$folder/${card.code}.webp';
}

/// How many pixels wide cards are kept in memory: as many as the largest one
/// on this screen shows. On a small phone that takes a quarter of the memory
/// of the full pictures.
int cardPixels(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final pixels =
      size.shortestSide * 0.27 * MediaQuery.devicePixelRatioOf(context);
  return ((pixels / 60).ceil() * 60).clamp(120, 360);
}

/// Loads every picture a table needs, so no card appears late.
Future<void> precacheCards(BuildContext context, Settings settings) async {
  final paths = [
    settings.cardBack.asset,
    for (final card in PlayingCard.all)
      cardAsset(card, fourColour: settings.fourColour),
  ];
  final width = cardPixels(context);
  await Future.wait([
    for (final path in paths)
      precacheImage(
        ResizeImage(AssetImage(path), width: width),
        context,
        onError: (_, _) {},
      ),
  ]);
}

/// The front of a card.
class CardFace extends StatelessWidget {
  const CardFace(this.card, {super.key, required this.width});

  final PlayingCard card;
  final double width;

  @override
  Widget build(BuildContext context) {
    final fourColour = context.select((Settings s) => s.fourColour);
    return Semantics(
      label: card.spokenName,
      child: _CardShadow(
        width: width,
        child: AssetPicture(
          cardAsset(card, fourColour: fourColour),
          width: width,
          height: width * kCardAspect,
          whileLoading: true,
          decodeWidth: cardPixels(context),
          fallback: _DrawnFace(card, width: width, fourColour: fourColour),
        ),
      ),
    );
  }
}

class CardBackView extends StatelessWidget {
  const CardBackView({super.key, required this.width, this.style});

  final double width;

  /// Defaults to the one chosen in the settings.
  final CardBack? style;

  @override
  Widget build(BuildContext context) {
    final back = style ?? context.select<Settings, CardBack>((s) => s.cardBack);
    return _CardShadow(
      width: width,
      child: AssetPicture(
        back.asset,
        width: width,
        height: width * kCardAspect,
        whileLoading: true,
        decodeWidth: cardPixels(context),
        fallback: DecoratedBox(
          decoration: BoxDecoration(
            color: Felt.cloth,
            borderRadius: BorderRadius.circular(width * 0.08),
            border: Border.all(color: Felt.ivory, width: width * 0.05),
          ),
        ),
      ),
    );
  }
}

class _CardShadow extends StatelessWidget {
  const _CardShadow({required this.width, required this.child});
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(width * 0.08),
      boxShadow: softShadow(
        BoxShadow(
          color: const Color(0x66000000),
          blurRadius: width * 0.12,
          offset: Offset(0, width * 0.04),
        ),
      ),
    ),
    child: child,
  );
}

/// Plain face, so that nobody has to bet on a card they cannot see: used until
/// the artwork is there.
class _DrawnFace extends StatelessWidget {
  const _DrawnFace(this.card, {required this.width, required this.fourColour});

  final PlayingCard card;
  final double width;
  final bool fourColour;

  @override
  Widget build(BuildContext context) {
    final color = suitColor(card.suit, fourColour: fourColour);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Felt.ivory,
        borderRadius: BorderRadius.circular(width * 0.08),
      ),
      child: Padding(
        padding: EdgeInsets.all(width * 0.08),
        child: Stack(
          children: [
            Text(
              card.rankLabel,
              textScaler: TextScaler.noScaling,
              style: Type.number.copyWith(
                fontSize: width * 0.42,
                height: 1,
                color: color,
              ),
            ),
            Align(
              alignment: Alignment.bottomRight,
              child: SuitIcon(card.suit, size: width * 0.5, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Turns a card over around its vertical axis. [turn] runs from 0, the back,
/// to 1, the face.
class FlippingCard extends StatelessWidget {
  const FlippingCard({
    super.key,
    required this.card,
    required this.width,
    required this.turn,
  });

  final PlayingCard? card;
  final double width;
  final double turn;

  @override
  Widget build(BuildContext context) {
    final showFace = card != null && turn >= 0.5;
    final side = showFace
        ? CardFace(card!, width: width)
        : CardBackView(width: width);
    if (turn <= 0 || turn >= 1) return side;
    final angle = (showFace ? turn - 1 : turn) * 3.14159265;
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.6 / (width * 6))
        ..rotateY(angle),
      child: side,
    );
  }
}

/// A suit symbol, drawn so that it never depends on a font.
class SuitIcon extends StatelessWidget {
  const SuitIcon(this.suit, {super.key, required this.size, this.color});

  final Suit suit;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _SuitPainter(
      suit,
      color ??
          suitColor(
            suit,
            fourColour: context.select((Settings s) => s.fourColour),
            onDark: true,
          ),
    ),
  );
}

class _SuitPainter extends CustomPainter {
  const _SuitPainter(this.suit, this.color);
  final Suit suit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    canvas.scale(size.width / 100, size.height / 100);
    switch (suit) {
      case Suit.diamonds:
        canvas.drawPath(
          Path()
            ..moveTo(50, 4)
            ..quadraticBezierTo(66, 30, 86, 50)
            ..quadraticBezierTo(66, 70, 50, 96)
            ..quadraticBezierTo(34, 70, 14, 50)
            ..quadraticBezierTo(34, 30, 50, 4)
            ..close(),
          paint,
        );
      case Suit.hearts:
        canvas.drawPath(_heart(), paint);
      case Suit.spades:
        canvas
          ..save()
          ..translate(0, 90)
          ..scale(1, -0.88)
          ..drawPath(_heart(), paint)
          ..restore()
          ..drawPath(_stem(), paint);
      case Suit.clubs:
        for (final c in const [
          Offset(50, 27),
          Offset(27, 57),
          Offset(73, 57),
        ]) {
          canvas.drawCircle(c, 22, paint);
        }
        canvas
          ..drawRect(const Rect.fromLTRB(40, 36, 60, 64), paint)
          ..drawPath(_stem(), paint);
    }
  }

  static Path _heart() => Path()
    ..moveTo(50, 94)
    ..cubicTo(20, 68, 6, 50, 6, 32)
    ..cubicTo(6, 14, 20, 6, 31, 6)
    ..cubicTo(40, 6, 47, 12, 50, 21)
    ..cubicTo(53, 12, 60, 6, 69, 6)
    ..cubicTo(80, 6, 94, 14, 94, 32)
    ..cubicTo(94, 50, 80, 68, 50, 94)
    ..close();

  static Path _stem() => Path()
    ..moveTo(50, 50)
    ..quadraticBezierTo(50, 84, 68, 95)
    ..lineTo(32, 95)
    ..quadraticBezierTo(50, 84, 50, 50)
    ..close();

  @override
  bool shouldRepaint(_SuitPainter old) =>
      old.suit != suit || old.color != color;
}

/// Rank and suit in running text, such as in the hand log.
class InlineCard extends StatelessWidget {
  const InlineCard(this.card, {super.key, this.size = 15});

  final PlayingCard card;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = suitColor(
      card.suit,
      fourColour: context.select((Settings s) => s.fourColour),
      onDark: true,
    );
    return Semantics(
      label: card.spokenName,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              card.rankLabel,
              style: Type.number.copyWith(fontSize: size, color: color),
            ),
            const SizedBox(width: 1),
            SuitIcon(card.suit, size: size * 0.8, color: color),
          ],
        ),
      ),
    );
  }
}
