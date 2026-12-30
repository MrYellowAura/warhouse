import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/truce/truce.dart';
import '../../core/truce/truce_view.dart';
import '../widgets/asset_image.dart';
import 'truce_controller.dart';
import 'truce_parts.dart';

/// Planks under a single lamp. Never moves, so it is painted once.
class BunkerTable extends StatelessWidget {
  const BunkerTable({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
    child: CustomPaint(
      isComplex: true,
      size: Size.infinite,
      painter: _PlankPainter(),
    ),
  );
}

class _PlankPainter extends CustomPainter {
  const _PlankPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()
        ..shader = const RadialGradient(
          radius: 0.95,
          colors: [Color(0xFF5E3D27), Color(0xFF2D1C14), Color(0xFF0D0707)],
          stops: [0, 0.6, 1],
        ).createShader(all),
    );
    final gap = Paint()
      ..color = const Color(0xB0080404)
      ..strokeWidth = 3;
    final edge = Paint()
      ..color = const Color(0x2AC08A5C)
      ..strokeWidth = 1;
    final grain = Paint()
      ..color = const Color(0x40080404)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final random = Random(7);
    final step = max(64.0, size.height / 8);
    for (var y = step; y < size.height; y += step) {
      canvas
        ..drawLine(Offset(0, y), Offset(size.width, y), gap)
        ..drawLine(Offset(0, y + 2.5), Offset(size.width, y + 2.5), edge);
    }
    for (var i = 0; i < 40; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final length = 40 + random.nextDouble() * 160;
      canvas.drawPath(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(
            x + length / 2,
            y + random.nextDouble() * 8 - 4,
            x + length,
            y,
          ),
        grain,
      );
    }
  }

  @override
  bool shouldRepaint(_PlankPainter old) => false;
}

/// The two players, their hands and their cards.
class TruceStage extends StatelessWidget {
  const TruceStage({super.key, required this.game});
  final TruceController game;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        // Phones upright have the players face each other. Otherwise they sit
        // left and right.
        final upright = h > w;
        final plate = min(h, 56.0);
        final room = max(0.0, h - (upright ? 2 * plate : plate) - 12);
        final card = upright
            ? min(min(room * 0.47, w * 0.72), 250.0)
            : min(min(room * 0.92, w * 0.32), 340.0);
        final lamp = (card * 1.1).clamp(70.0, 260.0);
        final middle = upright ? h / 2 : plate + room / 2 + 4;
        final candle = card * (upright ? 0.5 : 0.62);
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: -lamp * 0.3,
              // Out of the way of a hand that comes from above.
              left: upright ? w - lamp * 0.92 : (w - lamp) / 2,
              child: AssetPicture(
                'assets/truce/lamp.webp',
                width: lamp,
                height: lamp * 170 / 260,
              ),
            ),
            if (card > 40) ...[
              Positioned(
                left: upright
                    ? min(w - candle * 0.8, w / 2 + card * 0.42)
                    : (w - candle * 120 / 170) / 2,
                top: middle - candle * (upright ? 0.55 : 0.2),
                child: _Candle(
                  height: candle,
                  still: Motion.of(context).isOff || Brand.lite,
                ),
              ),
              ListenableBuilder(
                listenable: game,
                builder: (context, _) {
                  final view = game.view;
                  final other = view.opponent;
                  Widget side(int seat, {required bool mine}) => _Side(
                    // A new card for every turn.
                    key: ValueKey((view.match, seat, mine)),
                    height: card,
                    turns: upright
                        ? (mine ? 0 : 2)
                        : mine
                        ? 3
                        : 1,
                    glove: mine ? 'glove_you' : 'glove_other',
                    placed:
                        view.phase == TrucePhase.revealed ||
                        view.seats[seat].isLocked,
                    face: game.cardOf(seat),
                    label: mine ? 'Your card' : 'Their card',
                  );
                  final shift = upright
                      ? Offset(0, card * 0.53)
                      : Offset(card * 0.36 + candle * 0.38, 0);
                  Widget at(Offset centre, Widget child) => Positioned.fill(
                    child: Align(
                      alignment: Alignment(
                        centre.dx / (w / 2) - 1,
                        centre.dy / (h / 2) - 1,
                      ),
                      child: SizedBox.shrink(
                        child: OverflowBox(
                          maxWidth: double.infinity,
                          maxHeight: double.infinity,
                          child: child,
                        ),
                      ),
                    ),
                  );
                  final centre = Offset(w / 2, middle);
                  return Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      if (other != null) ...[
                        at(centre - shift, side(other, mine: false)),
                        at(centre + shift, side(view.hero, mine: true)),
                      ],
                    ],
                  );
                },
              ),
            ],
            ListenableBuilder(
              listenable: game,
              builder: (context, _) => _plates(upright, plate, w),
            ),
          ],
        );
      },
    ),
  );

  Widget _plates(bool upright, double height, double width) {
    final view = game.view;
    final other = view.opponent;
    final half = upright ? width : (width - 100) / 2;
    return Stack(
      children: [
        if (other != null)
          Positioned(
            top: 0,
            left: 0,
            width: half,
            height: height,
            child: _Plate(game: game, seat: other),
          ),
        if (view.hero >= 0)
          Positioned(
            top: upright ? null : 0,
            bottom: upright ? 0 : null,
            right: 0,
            width: half,
            height: height,
            child: _Plate(game: game, seat: view.hero, right: !upright),
          ),
      ],
    );
  }
}

/// Name, chips and the message of a player.
class _Plate extends StatelessWidget {
  const _Plate({required this.game, required this.seat, this.right = false});
  final TruceController game;
  final int seat;
  final bool right;

  @override
  Widget build(BuildContext context) {
    final view = game.view;
    final info = view.seats[seat].player;
    final you = seat == view.hero;
    final chips = game.chips(seat);
    final said = view.seats[seat].said;
    final name = you ? 'You' : info.name;
    final who = Semantics(
      label: '$name, $chips chips',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TruceFace(info.avatar, size: 40),
          const SizedBox(width: Gap.s),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 104),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(name, style: Type.number.copyWith(fontSize: 14)),
                  Text(
                    '$chips chips',
                    style: Type.number.copyWith(
                      fontSize: 18,
                      color: Felt.brassHi,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    final bubble = Flexible(
      child: AnimatedSwitcher(
        duration: Motion.of(context).ms(250),
        child: said == null
            ? const SizedBox.shrink()
            : Container(
                key: ValueKey(said),
                margin: const EdgeInsets.symmetric(horizontal: Gap.s),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Felt.ivory,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Semantics(
                  liveRegion: !you,
                  label: '${you ? 'You said' : '$name says'}: $said',
                  excludeSemantics: true,
                  child: Text(
                    said,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.15,
                      color: Color(0xFF1B2226),
                    ),
                  ),
                ),
              ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: 2),
      child: Row(
        mainAxisAlignment: right
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: right ? [bubble, who] : [who, bubble],
      ),
    );
  }
}

/// A gloved hand that pushes a card into the light. The hand comes from its
/// own side of the table, a number of quarter [turns] from below, while the
/// card can always be read.
class _Side extends StatelessWidget {
  const _Side({
    super.key,
    required this.height,
    required this.turns,
    required this.glove,
    required this.placed,
    required this.face,
    required this.label,
  });

  final double height;
  final int turns;
  final String glove;
  final bool placed;
  final TruceChoice? face;
  final String label;

  /// From the middle of the table towards the player.
  Offset get _home => switch (turns) {
    0 => const Offset(0, 1),
    1 => const Offset(-1, 0),
    2 => const Offset(0, -1),
    _ => const Offset(1, 0),
  };

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    final width = height * 240 / 336;
    final hand = height * 0.98;
    final far = turns.isEven ? height : width;
    // The hand holds the edge of a closed card, and lets go of an open one.
    final reach = placed
        ? (face == null ? far * 0.5 + hand * 0.22 : far * 0.5 + hand * 0.52)
        : far * 0.5 + hand * 0.55;
    Widget moved(Offset by, Widget child) => AnimatedContainer(
      duration: motion.ms(520),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(by.dx, by.dy, 0),
      child: child,
    );
    return Semantics(
      label: switch ((placed, face)) {
        (false, _) => '$label is not chosen yet',
        (_, null) => '$label is locked, face down',
        (_, TruceChoice.share) => '$label: Share',
        (_, TruceChoice.betray) => '$label: Betray',
      },
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          moved(
            placed ? Offset.zero : _home * height * 1.3,
            AnimatedOpacity(
              duration: motion.ms(300),
              opacity: placed ? 1 : 0,
              child: _FlipCard(face: face, width: width, height: height),
            ),
          ),
          moved(
            _home * reach,
            RotatedBox(
              quarterTurns: turns,
              child: SizedBox(
                width: hand * 300 / 420,
                height: hand,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // The arm, as far as the edge of any table.
                    Positioned(
                      top: hand * 0.99,
                      left: hand * 54 / 420,
                      width: hand * 192 / 420,
                      height: 1600,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: glove == 'glove_you'
                                ? const [
                                    Color(0xFF4F5B4B),
                                    Color(0xFF3B4A3A),
                                    Color(0xFF202D28),
                                  ]
                                : const [
                                    Color(0xFF5D3F40),
                                    Color(0xFF4B2A2C),
                                    Color(0xFF271C21),
                                  ],
                          ),
                        ),
                      ),
                    ),
                    AssetPicture(
                      'assets/truce/$glove.webp',
                      width: hand * 300 / 420,
                      height: hand,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlipCard extends StatefulWidget {
  const _FlipCard({
    required this.face,
    required this.width,
    required this.height,
  });
  final TruceChoice? face;
  final double width;
  final double height;

  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard> {
  /// Kept while the card turns back and slides away.
  late TruceChoice? _face = widget.face;

  @override
  Widget build(BuildContext context) {
    _face = widget.face ?? _face;
    final open = widget.face != null;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: open ? 1 : 0),
      duration: open ? Motion.of(context).ms(620) : Duration.zero,
      curve: Curves.easeInOutCubic,
      builder: (context, t, _) {
        final front = t > 0.5;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY((front ? t - 1 : t) * pi),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.width * 0.075),
              boxShadow: softShadow(
                const BoxShadow(
                  color: Color(0x99000000),
                  blurRadius: 14,
                  offset: Offset(0, 7),
                ),
              ),
            ),
            child: AssetPicture(
              'assets/truce/${front ? _face!.name : 'back'}.webp',
              width: widget.width,
              height: widget.height,
            ),
          ),
        );
      },
    );
  }
}

/// A candle whose flame and light tremble, about ten times a second.
class _Candle extends StatefulWidget {
  const _Candle({required this.height, required this.still});
  final double height;
  final bool still;

  @override
  State<_Candle> createState() => _CandleState();
}

class _CandleState extends State<_Candle> {
  final _flicker = ValueNotifier(0.5);
  final _random = Random();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _burn();
  }

  @override
  void didUpdateWidget(_Candle old) {
    super.didUpdateWidget(old);
    if (old.still != widget.still) _burn();
  }

  void _burn() {
    _timer?.cancel();
    if (widget.still) return;
    _timer = Timer.periodic(const Duration(milliseconds: 95), (_) {
      _flicker.value += (_random.nextDouble() - _flicker.value) * 0.45;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _flicker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      foregroundPainter: _FlamePainter(_flicker),
      child: AssetPicture(
        'assets/truce/candle.webp',
        height: widget.height,
        width: widget.height * 120 / 170,
      ),
    ),
  );
}

class _FlamePainter extends CustomPainter {
  _FlamePainter(this.flicker) : super(repaint: flicker);
  final ValueNotifier<double> flicker;

  @override
  void paint(Canvas canvas, Size size) {
    final f = flicker.value;
    final wick = Offset(size.width / 2, size.height * 0.2);
    final glow = Rect.fromCircle(center: wick, radius: size.height * 1.7);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.fromRGBO(255, 196, 110, 0.34 + 0.12 * f),
            Color.fromRGBO(255, 160, 70, 0.09 + 0.04 * f),
            const Color(0x00FFA046),
          ],
          stops: const [0, 0.42, 1],
        ).createShader(glow),
    );
    void flame(double scale, Color colour) {
      final height = size.height * (0.24 + 0.06 * f) * scale;
      final half = size.width * 0.085 * scale;
      final lean = (f - 0.5) * size.width * 0.08;
      canvas.drawPath(
        Path()
          ..moveTo(wick.dx + lean, wick.dy - height)
          ..cubicTo(
            wick.dx + half * 1.5,
            wick.dy - height * 0.4,
            wick.dx + half,
            wick.dy + height * 0.12,
            wick.dx,
            wick.dy + height * 0.12,
          )
          ..cubicTo(
            wick.dx - half,
            wick.dy + height * 0.12,
            wick.dx - half * 1.5,
            wick.dy - height * 0.4,
            wick.dx + lean,
            wick.dy - height,
          ),
        Paint()..color = colour,
      );
    }

    flame(1, const Color(0xFFFFB23E));
    flame(0.58, const Color(0xFFFFF3C4));
  }

  @override
  bool shouldRepaint(_FlamePainter old) => old.flicker != flicker;
}
