import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/blackjack/blackjack.dart';
import '../../core/cards.dart';
import '../format.dart';
import '../table/seat_pod.dart';
import '../widgets/playing_card.dart';

const _plain = Color(0xCC1A1013);
const _won = Color(0xFF1F7A43);

/// `Soft 17`, `Bust 24`, `Blackjack`.
String describeHand(HandValue v, {bool natural = false}) => natural
    ? 'Blackjack'
    : v.isBust
    ? 'Bust ${v.total}'
    : v.isSoft && v.total < 21
    ? 'Soft ${v.total}'
    : '${v.total}';

/// One hand of a player with its value and its bet.
class HandView extends StatelessWidget {
  const HandView({
    super.key,
    required this.hand,
    required this.owner,
    required this.slot,
    required this.active,
    required this.dimmed,
    required this.dealing,
    required this.showsResult,
    required this.factor,
    required this.cardWidth,
    required this.room,
    required this.scale,
    required this.delays,
    required this.bet,
  });

  final PlayerHand hand;

  /// What a screen reader calls it, such as `Your hand`.
  final String owner;

  /// Differs for every hand of every round.
  final String slot;

  /// This hand is being played now.
  final bool active;

  /// Another hand is being played now.
  final bool dimmed;

  /// The first cards are still on their way.
  final bool dealing;
  final bool showsResult;
  final double factor;
  final double cardWidth;
  final double room;
  final double scale;
  final List<int> delays;
  final Widget bet;

  @override
  Widget build(BuildContext context) {
    final value = describeHand(hand.value, natural: hand.isBlackjack);
    final outcome = showsResult ? hand.outcome : null;
    final (result, colour, ink) = switch (outcome) {
      Outcome.blackjack || Outcome.win => (
        '$value  +${Chips.compact(hand.paid - hand.bet)}',
        _won,
        Felt.ivory,
      ),
      Outcome.push => ('$value  Push', _plain, Felt.ivory),
      Outcome.lose => ('$value  Lost', Felt.garnet, Felt.ivory),
      Outcome.bust => (value, Felt.garnet, Felt.ivory),
      null when active => (value, Felt.brass, Felt.onBrass),
      null => (value, _plain, Felt.ivory),
    };
    return Semantics(
      container: true,
      label: [
        owner,
        hand.cards.map((c) => c.spokenName).join(', '),
        if (!dealing) result,
        'bet ${Chips.full(hand.bet)}',
        if (active) 'playing now',
      ].join('. '),
      excludeSemantics: true,
      child: Column(
        children: [
          AnimatedOpacity(
            duration: const Duration(milliseconds: 160) * factor,
            opacity: dimmed ? 0.62 : 1,
            child: CardFan(
              cards: hand.cards,
              hidden: -1,
              width: cardWidth,
              room: room,
              slot: slot,
              delays: delays,
              factor: factor,
              // Splitting moves cards that were already there.
              settled: hand.isSplit ? 1 : 0,
            ),
          ),
          SizedBox(height: 6 * scale),
          SizedBox(
            height: 20 * scale,
            child: dealing
                ? null
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: TagPill(
                      SeatTag(result, colour, ink),
                      height: 20 * scale,
                    ),
                  ),
          ),
          SizedBox(height: 4 * scale),
          bet,
        ],
      ),
    );
  }
}

/// Where cards will lie.
class CardSlot extends StatelessWidget {
  const CardSlot({super.key, required this.width});
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: width * kCardAspect,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(width * 0.09),
      color: const Color(0x1A000000),
      border: Border.all(color: Felt.ivory.withValues(alpha: 0.16)),
    ),
  );
}

/// Overlapping cards, as wide as [room] at most.
class CardFan extends StatelessWidget {
  const CardFan({
    super.key,
    required this.cards,
    required this.hidden,
    required this.width,
    required this.room,
    required this.slot,
    required this.delays,
    required this.factor,
    this.settled = 0,
  });

  final List<PlayingCard> cards;

  /// Index of the card that lies face down, or -1.
  final int hidden;
  final double width;
  final double room;

  /// Differs for every hand of every round.
  final String slot;

  /// How long the first two cards wait for their turn, in milliseconds.
  final List<int> delays;
  final double factor;

  /// How many cards simply lie there from the start.
  final int settled;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return CardSlot(width: width);
    final n = cards.length;
    // Two cards lie side by side if there is room, more overlap.
    final wanted = n == 2 ? width * 1.06 : width * 0.56;
    final step = n == 1 ? 0.0 : min(wanted, (room - width) / (n - 1));
    return SizedBox(
      width: width + step * (n - 1),
      height: width * kCardAspect,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, card) in cards.indexed)
            AnimatedPositioned(
              key: ValueKey('$slot/$i'),
              duration: const Duration(milliseconds: 180) * factor,
              curve: Curves.easeOut,
              left: step * i,
              top: 0,
              child: _DealtCard(
                card: card,
                width: width,
                open: i != hidden,
                delay: i < delays.length ? delays[i] : 0,
                factor: i < settled ? 0 : factor,
              ),
            ),
        ],
      ),
    );
  }
}

/// A card that slides in from the shoe and is turned over once [open].
class _DealtCard extends StatefulWidget {
  const _DealtCard({
    required this.card,
    required this.width,
    required this.open,
    required this.delay,
    required this.factor,
  });

  final PlayingCard card;
  final double width;
  final bool open;
  final int delay;
  final double factor;

  @override
  State<_DealtCard> createState() => _DealtCardState();
}

class _DealtCardState extends State<_DealtCard>
    with SingleTickerProviderStateMixin {
  static const _length = 380;

  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.delay + _length) * widget.factor,
    value: widget.factor == 0 ? 1 : 0,
  );
  late final CurvedAnimation _at = CurvedAnimation(
    parent: _in,
    curve: Interval(
      widget.delay / (widget.delay + _length),
      1,
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  void initState() {
    super.initState();
    if (_in.value < 1) _in.forward();
  }

  @override
  void dispose() {
    _at.dispose();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: widget.open ? 1 : 0),
    duration: const Duration(milliseconds: 360) * widget.factor,
    curve: Curves.easeInOut,
    builder: (context, open, _) => AnimatedBuilder(
      animation: _at,
      builder: (context, _) {
        final t = _at.value;
        if (t == 0) return SizedBox(width: widget.width);
        return Transform.translate(
          offset: Offset(
            (1 - t) * widget.width * 2.4,
            (t - 1) * widget.width * 1.6,
          ),
          child: FlippingCard(
            card: widget.card,
            width: widget.width,
            turn: min(open, t),
          ),
        );
      },
    ),
  );
}

class FeltPill extends StatelessWidget {
  const FeltPill(this.text, {super.key, required this.scale});
  final String text;
  final double scale;

  @override
  Widget build(BuildContext context) =>
      TagPill(SeatTag(text, _plain), height: 20 * scale);
}
