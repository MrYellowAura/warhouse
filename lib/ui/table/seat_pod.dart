import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/actions.dart';
import '../../core/poker_table.dart';
import '../../core/table_view.dart';
import '../format.dart';
import '../widgets/asset_image.dart';
import 'board.dart';
import 'table_controller.dart';

/// The short text on a seat: last action, result or absence.
class SeatTag {
  const SeatTag(this.text, this.background, [this.foreground = Felt.ivory]);
  final String text;
  final Color background;
  final Color foreground;

  static const _neutral = Color(0xFF4B3A40);
  static const _call = Color(0xFF1F6B60);

  /// [namesHand] is false where the hand is named elsewhere.
  static SeatTag? of(
    TableView view,
    SeatView seat,
    Payout payout, {
    bool namesHand = true,
  }) {
    final complete = view.phase == HandPhase.complete;
    if (complete && payout == Payout.paid && seat.won > 0) {
      return SeatTag('+${Chips.short(seat.won)}', Felt.brass, Felt.onBrass);
    }
    if (!seat.connected) return const SeatTag('Offline', Felt.garnet);
    if (complete && seat.handLabel.isNotEmpty) {
      if (!namesHand) return null;
      return SeatTag(seat.handLabel.split(',').first, _neutral);
    }
    if (seat.allIn) return const SeatTag('All-in', Felt.garnet);
    if (seat.holdsCards && !complete) {
      switch (seat.lastAction) {
        case ActionType.check:
          return const SeatTag('Check', _neutral);
        case ActionType.call:
          return const SeatTag('Call', _call);
        case ActionType.raise:
          return SeatTag(
            seat.lastActionWasBet ? 'Bet' : 'Raise',
            Felt.brassDeep,
          );
        case ActionType.fold || null:
          break;
      }
      if (view.street == Street.preflop) {
        if (seat.index == view.bigBlindSeat) {
          return const SeatTag('Big blind', _neutral);
        }
        if (seat.index == view.smallBlindSeat) {
          return const SeatTag('Small blind', _neutral);
        }
      }
      return null;
    }
    if (seat.inHand && seat.folded) {
      return const SeatTag('Fold', Color(0xFF33272B), Felt.mist);
    }
    if (seat.busted) {
      return const SeatTag('Out', Color(0xFF33272B), Felt.mist);
    }
    if (seat.sittingOut) {
      return const SeatTag('Away', Color(0xFF33272B), Felt.mist);
    }
    return null;
  }
}

/// Everything about a seat for a screen reader.
String describeSeat(TableView view, SeatView seat, SeatTag? tag) {
  final hero = seat.index == view.heroSeat;
  return [
    hero ? 'You' : seat.player.name,
    '${Chips.full(seat.stack)} chips',
    if (view.button == seat.index) 'dealer',
    if (tag != null) tag.text,
    if (seat.bet > 0) '${Chips.full(seat.bet)} in front',
    if (view.toAct == seat.index) hero ? 'your turn' : 'to act',
    if (seat.cards != null && seat.holdsCards)
      seat.cards!.map((c) => c.spokenName).join(' and '),
  ].join(', ');
}

/// A player's face, which lights up on their turn and when they win.
class SeatAvatar extends StatelessWidget {
  const SeatAvatar({
    super.key,
    required this.seat,
    required this.size,
    required this.active,
    required this.wins,
    required this.factor,
  });

  final SeatView seat;
  final double size;

  /// It is this player's turn.
  final bool active;
  final bool wins;
  final double factor;

  @override
  Widget build(BuildContext context) {
    final out = !seat.holdsCards || !seat.connected;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220) * factor,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: softShadow(
                BoxShadow(
                  color: wins || active
                      ? Felt.brass.withValues(alpha: 0.75)
                      : const Color(0x80000000),
                  blurRadius: size * (wins || active ? 0.34 : 0.16),
                ),
              ),
            ),
            child: _Faded(
              faded: out && !wins,
              factor: factor,
              child: Avatar(
                seat.player.avatar,
                size: size,
                ring: wins ? Felt.brass : const Color(0xFF5A464C),
                ringWidth: size * 0.04,
              ),
            ),
          ),
          if (!seat.connected)
            Positioned.fill(
              child: Icon(
                Icons.wifi_off_rounded,
                size: size * 0.45,
                color: Felt.ivory,
              ),
            ),
        ],
      ),
    );
  }
}

/// Grey and dark for players who are not in the hand.
class _Faded extends StatelessWidget {
  const _Faded({
    required this.faded,
    required this.factor,
    required this.child,
  });
  final bool faded;
  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: faded ? 1 : 0),
    duration: const Duration(milliseconds: 260) * factor,
    builder: (context, t, child) {
      if (t == 0) return child!;
      // Blend from full colour to 45 % bright grey.
      final keep = 1 - t * 0.75;
      final grey = (1 - keep) / 3;
      final light = 1 - t * 0.5;
      final a = (keep + grey) * light;
      final b = grey * light;
      return ColorFiltered(
        colorFilter: ColorFilter.matrix([
          a, b, b, 0, 0, //
          b, a, b, 0, 0, //
          b, b, a, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
        child: child,
      );
    },
    child: child,
  );
}

/// The time left to act, as a ring on the edge of an avatar. It starts full,
/// empties clockwise from the top, and turns red near the end. Without a time
/// limit it stays full.
///
/// Repaints only when the end of the arc has moved by about a pixel, a few
/// times a second, rather than on every frame of a turn.
class TurnRing extends StatefulWidget {
  const TurnRing({super.key, required this.clock, required this.size});

  final TurnClock clock;

  /// Diameter of the avatar it goes around.
  final double size;

  @override
  State<TurnRing> createState() => _TurnRingState();
}

class _TurnRingState extends State<TurnRing> {
  final _moved = _Pulse();
  Timer? _timer;
  double _pixelRatio = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    _run();
  }

  @override
  void didUpdateWidget(TurnRing old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock || old.size != widget.size) _run();
  }

  void _run() {
    _timer?.cancel();
    _timer = null;
    final clock = widget.clock;
    if (!clock.running || clock.leftMs == 0) return;
    final pixels = max(1, pi * widget.size * _pixelRatio);
    final step = (clock.totalMs / pixels).round().clamp(33, 250);
    _timer = Timer.periodic(Duration(milliseconds: step), (timer) {
      if (clock.leftMs == 0) timer.cancel();
      _moved.fire();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _moved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.square(widget.size),
      painter: TurnRingPainter(widget.clock, repaint: _moved),
    ),
  );
}

class _Pulse extends ChangeNotifier {
  void fire() => notifyListeners();
}

class TurnRingPainter extends CustomPainter {
  const TurnRingPainter(this.clock, {super.repaint});

  final TurnClock clock;

  /// Share of the circle that is still lit.
  double get left => clock.fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.shortestSide * 0.085;
    // Entirely inside the avatar's edge, so that nothing next to it covers it.
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.drawOval(rect, paint..color = const Color(0xE6120A0D));
    final left = this.left;
    if (left <= 0) return;
    final color = left > 0.25
        ? Felt.brassHi
        : Color.lerp(const Color(0xFFFF4D5E), Felt.brassHi, left * 4)!;
    paint
      ..color = color
      ..strokeWidth = width * 0.78;
    if (left >= 1) {
      canvas.drawOval(rect, paint);
    } else {
      canvas.drawArc(rect, -pi / 2, -2 * pi * left, false, paint);
    }
  }

  @override
  bool shouldRepaint(TurnRingPainter old) => old.clock != clock;
}

/// The small label with the last action or result.
class TagPill extends StatelessWidget {
  const TagPill(this.tag, {super.key, required this.height});
  final SeatTag tag;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: EdgeInsets.symmetric(horizontal: height * 0.5),
    decoration: ShapeDecoration(
      color: tag.background,
      shape: const StadiumBorder(side: BorderSide(color: Color(0x33FFFFFF))),
      shadows: softShadow(
        const BoxShadow(
          color: Color(0x80000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        tag.text,
        style: Type.number.copyWith(
          fontSize: height * 0.72,
          color: tag.foreground,
        ),
      ),
    ),
  );
}

/// Name and stack under an avatar.
class SeatPlate extends StatelessWidget {
  const SeatPlate({
    super.key,
    required this.seat,
    required this.stack,
    required this.scale,
    required this.active,
    required this.wins,
    required this.factor,
    this.align = CrossAxisAlignment.center,
    this.padding = EdgeInsets.zero,
  });

  final SeatView seat;

  /// Chips to show, which lag behind the real stack until a win is paid out.
  final int stack;
  final double scale;
  final bool active;
  final bool wins;
  final double factor;
  final CrossAxisAlignment align;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final centred = align == CrossAxisAlignment.center;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220) * factor,
      padding: padding + EdgeInsets.symmetric(horizontal: 5 * scale),
      decoration: BoxDecoration(
        color: active || wins ? Brand.palette.plateHi : Brand.palette.plate,
        borderRadius: BorderRadius.circular(10 * scale),
        border: Border.all(
          color: active || wins ? Felt.brass : Brand.palette.plateLine,
          width: active || wins ? 1.6 : 1,
        ),
        boxShadow: softShadow(
          const BoxShadow(
            color: Color(0x66000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: centred ? Alignment.center : Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: align,
          children: [
            Text(
              seat.player.name,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Roboto',
                fontWeight: FontWeight.w500,
                fontSize: 11.5 * scale,
                height: 1.2,
                color: seat.holdsCards ? Felt.ivory : Felt.mist,
              ),
            ),
            CountingText(
              stack,
              factor: factor,
              style: Type.number.copyWith(
                fontSize: 15 * scale,
                color: seat.holdsCards ? Felt.brassHi : Felt.mist,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The dealer button.
class DealerButton extends StatelessWidget {
  const DealerButton({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => AssetPicture(
    'assets/table/dealer.webp',
    width: size,
    height: size,
    fallback: DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Felt.ivory,
      ),
      child: Center(
        child: Text(
          'D',
          textScaler: TextScaler.noScaling,
          style: Type.number.copyWith(
            fontSize: size * 0.6,
            color: Felt.onBrass,
          ),
        ),
      ),
    ),
  );
}
