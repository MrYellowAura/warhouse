import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/cards.dart';
import '../widgets/playing_card.dart';

/// Position and size of a pair of cards inside a box.
class CardPose {
  const CardPose({
    required this.width,
    required this.centre,
    required this.spread,
    this.tilt = 0,
  });

  /// Width of one card.
  final double width;

  /// Middle of the pair.
  final Offset centre;

  /// Distance between the centres of the two cards.
  final double spread;

  /// Rotation of each card away from the middle, in radians.
  final double tilt;

  static CardPose lerp(CardPose a, CardPose b, double t) => CardPose(
    width: lerpDouble(a.width, b.width, t)!,
    centre: Offset.lerp(a.centre, b.centre, t)!,
    spread: lerpDouble(a.spread, b.spread, t)!,
    tilt: lerpDouble(a.tilt, b.tilt, t)!,
  );
}

/// A player's two cards: dealt in from [dealFrom], turned over when [cards]
/// become known, and pushed away on folding.
///
/// Give it a key that contains the hand number, so every hand starts afresh.
class HoleCards extends StatefulWidget {
  const HoleCards({
    super.key,
    required this.cards,
    required this.hidden,
    required this.shown,
    required this.gone,
    required this.dealFrom,
    required this.dealDelays,
    required this.winning,
    required this.factor,
    this.dimmed = false,
  });

  /// Null while they are face down.
  final List<PlayingCard>? cards;

  /// Pose while face down and once turned over.
  final CardPose hidden;
  final CardPose shown;

  /// Thrown in: the cards slide off and fade.
  final bool gone;

  /// The dealer's position in this box, or null to appear without animation.
  final Offset? dealFrom;
  final List<Duration> dealDelays;

  /// See `TableController.winningCards`.
  final Set<PlayingCard>? winning;
  final bool dimmed;

  /// Multiplies animation lengths.
  final double factor;

  /// From a card leaving the dealer to lying on the table face up.
  static final Duration arrival =
      _HoleCardsState._flight + _HoleCardsState._turn;

  @override
  State<HoleCards> createState() => _HoleCardsState();
}

class _HoleCardsState extends State<HoleCards>
    with SingleTickerProviderStateMixin {
  static const _flight = Duration(milliseconds: 300);
  static const _turn = Duration(milliseconds: 320);

  late final Duration _total =
      widget.dealDelays.reduce((a, b) => a > b ? a : b) +
      HoleCards.arrival * widget.factor;
  late final AnimationController _deal = AnimationController(
    vsync: this,
    duration: _total,
    value: widget.dealFrom == null || widget.factor == 0 ? 1 : 0,
  );

  @override
  void initState() {
    super.initState();
    if (_deal.value < 1) _deal.forward();
  }

  @override
  void dispose() {
    _deal.dispose();
    super.dispose();
  }

  /// Progress of the flight and the turn of card [i], each from 0 to 1.
  (double, double) _progress(int i) {
    if (_deal.isCompleted) return (1, 1);
    final at = _total * _deal.value - widget.dealDelays[i];
    double part(Duration from, Duration length) =>
        ((at - from).inMicroseconds / max(1, length.inMicroseconds)).clamp(
          0.0,
          1.0,
        );
    final flight = _flight * widget.factor;
    return (part(Duration.zero, flight), part(flight, _turn * widget.factor));
  }

  @override
  Widget build(BuildContext context) {
    final up = widget.cards != null;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 280) * widget.factor,
      opacity: widget.gone ? 0 : 1,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 280) * widget.factor,
        curve: Curves.easeIn,
        offset: widget.gone ? const Offset(0, 0.25) : Offset.zero,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: up ? 1 : 0),
          duration: const Duration(milliseconds: 420) * widget.factor,
          curve: Curves.easeInOut,
          builder: (context, reveal, _) => AnimatedBuilder(
            animation: _deal,
            builder: (context, _) => Stack(
              clipBehavior: Clip.none,
              children: [for (var i = 0; i < 2; i++) _card(i, reveal)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(int i, double reveal) {
    final (flight, turn) = _progress(i);
    if (flight == 0) return const SizedBox.shrink();
    final pose = CardPose.lerp(widget.hidden, widget.shown, reveal);
    final side = i == 0 ? -1 : 1;
    final rest = pose.centre + Offset(side * pose.spread / 2, 0);
    final eased = Curves.easeOutCubic.transform(flight);
    final at = widget.dealFrom == null
        ? rest
        : Offset.lerp(widget.dealFrom, rest, eased)!;
    final card = widget.cards?[i];
    final wins = card != null && (widget.winning?.contains(card) ?? false);
    return Positioned(
      left: at.dx - pose.width / 2,
      top: at.dy - pose.width * kCardAspect / 2,
      child: Transform.rotate(
        angle: side * pose.tilt + (1 - eased) * 2.2,
        child: WinningCard(
          state: widget.winning == null ? null : wins,
          dimmed: widget.dimmed,
          width: pose.width,
          factor: widget.factor,
          child: FlippingCard(
            card: card,
            width: pose.width,
            turn: min(reveal, turn),
          ),
        ),
      ),
    );
  }
}

/// Lifts and outlines a card that is part of the winning hand, and dims one
/// that is not. Neither when [state] is null.
class WinningCard extends StatelessWidget {
  const WinningCard({
    super.key,
    required this.state,
    required this.width,
    required this.factor,
    required this.child,
    this.dimmed = false,
  });

  final bool? state;
  final bool dimmed;
  final double width;
  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = const Duration(milliseconds: 260) * factor;
    final wins = state ?? false;
    return AnimatedSlide(
      duration: duration,
      curve: Curves.easeOutBack,
      offset: wins ? const Offset(0, -0.07) : Offset.zero,
      child: AnimatedContainer(
        duration: duration,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * 0.085),
          color: (state == false || dimmed)
              ? const Color(0x80081012)
              : const Color(0x00081012),
          border: Border.all(
            color: wins ? Felt.brass : Felt.brass.withValues(alpha: 0),
            width: max(2, width * 0.045),
          ),
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * 0.085),
          boxShadow: softShadow(
            BoxShadow(
              color: Felt.brass.withValues(alpha: wins ? 0.7 : 0),
              blurRadius: width * 0.28,
            ),
          ),
        ),
        child: child,
      ),
    );
  }
}
