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
  const SeatTag(this.text, this.background, [this.foreground = Brand.ivory]);
  final String text;
  final Color background;
  final Color foreground;

  static const _neutral = Color(0xFF2D434C);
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
      return SeatTag('+${Chips.short(seat.won)}', Brand.brass, Brand.onBrass);
    }
    if (!seat.connected) return const SeatTag('Offline', Brand.garnet);
    if (complete && seat.handLabel.isNotEmpty) {
      if (!namesHand) return null;
      return SeatTag(seat.handLabel.split(',').first, _neutral);
    }
    if (seat.allIn) return const SeatTag('All-in', Brand.garnet);
    if (seat.holdsCards && !complete) {
      switch (seat.lastAction) {
        case ActionType.check:
          return const SeatTag('Check', _neutral);
        case ActionType.call:
          return const SeatTag('Call', _call);
        case ActionType.raise:
          return SeatTag(
            seat.lastActionWasBet ? 'Bet' : 'Raise',
            Brand.brassDeep,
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
      return const SeatTag('Fold', Color(0xFF26343A), Brand.mist);
    }
    if (seat.busted) {
      return const SeatTag('Out', Color(0xFF26343A), Brand.mist);
    }
    if (seat.sittingOut) {
      return const SeatTag('Away', Color(0xFF26343A), Brand.mist);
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

/// An avatar inside the ring that shows whose turn it is and the time left.
class SeatAvatar extends StatelessWidget {
  const SeatAvatar({
    super.key,
    required this.seat,
    required this.size,
    required this.clock,
    required this.wins,
    required this.paused,
    required this.factor,
  });

  final SeatView seat;

  /// Diameter without the ring.
  final double size;

  /// Set while it is this player's turn.
  final TurnClock? clock;
  final bool wins;
  final bool paused;
  final double factor;

  @override
  Widget build(BuildContext context) {
    final out = !seat.holdsCards || !seat.connected;
    final ring = size * 0.075;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220) * factor,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: wins || clock != null
                      ? Brand.brass.withValues(alpha: 0.75)
                      : const Color(0x80000000),
                  blurRadius: size * (wins || clock != null ? 0.34 : 0.16),
                ),
              ],
            ),
            child: _Faded(
              faded: out && !wins,
              factor: factor,
              child: Avatar(
                seat.player.avatar,
                size: size,
                ring: wins ? Brand.brass : const Color(0xFF3B5058),
                ringWidth: size * 0.04,
              ),
            ),
          ),
          if (clock != null)
            Positioned.fill(
              child: TurnRing(clock: clock!, width: ring, paused: paused),
            ),
          if (!seat.connected)
            Positioned.fill(
              child: Icon(
                Icons.wifi_off_rounded,
                size: size * 0.45,
                color: Brand.ivory,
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

/// Shrinks as time runs out and turns red near the end. Without a time limit
/// it stays full.
class TurnRing extends StatefulWidget {
  const TurnRing({
    super.key,
    required this.clock,
    required this.width,
    required this.paused,
  });

  final TurnClock clock;
  final double width;
  final bool paused;

  @override
  State<TurnRing> createState() => _TurnRingState();
}

class _TurnRingState extends State<TurnRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void didUpdateWidget(TurnRing old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock || old.paused != widget.paused) _run();
  }

  void _run() {
    final clock = widget.clock;
    _time.value = 1 - clock.fraction;
    if (clock.totalMs == 0 || widget.paused) {
      _time.stop();
    } else {
      _time.animateTo(1, duration: Duration(milliseconds: clock.leftMs));
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _RingPainter(
        elapsed: _time,
        width: widget.width,
        timed: widget.clock.totalMs > 0,
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.elapsed,
    required this.width,
    required this.timed,
  }) : super(repaint: elapsed);

  final Animation<double> elapsed;
  final double width;
  final bool timed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).inflate(width * 0.6);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, paint..color = const Color(0xB3101B20));
    final left = timed ? 1 - elapsed.value : 1.0;
    final color = left > 0.25
        ? Brand.brassHi
        : Color.lerp(const Color(0xFFE5586F), Brand.brassHi, left * 4)!;
    canvas.drawArc(rect, -pi / 2, -2 * pi * left, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.width != width || old.timed != timed || old.elapsed != elapsed;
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
      shadows: const [
        BoxShadow(
          color: Color(0x80000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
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
        color: active || wins
            ? const Color(0xFF24363C)
            : const Color(0xF2142127),
        borderRadius: BorderRadius.circular(10 * scale),
        border: Border.all(
          color: active || wins ? Brand.brass : const Color(0xFF33474F),
          width: active || wins ? 1.6 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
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
                color: seat.holdsCards ? Brand.ivory : Brand.mist,
              ),
            ),
            CountingText(
              stack,
              factor: factor,
              style: Type.number.copyWith(
                fontSize: 15 * scale,
                color: seat.holdsCards ? Brand.brassHi : Brand.mist,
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
        color: Brand.ivory,
      ),
      child: Center(
        child: Text(
          'D',
          textScaler: TextScaler.noScaling,
          style: Type.number.copyWith(
            fontSize: size * 0.6,
            color: Brand.onBrass,
          ),
        ),
      ),
    ),
  );
}
