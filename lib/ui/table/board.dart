import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/cards.dart';
import '../format.dart';
import '../widgets/chips.dart';
import '../widgets/playing_card.dart';
import 'hole_cards.dart';

/// The community cards.
class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.cards,
    required this.hand,
    required this.cardWidth,
    required this.winning,
    required this.factor,
  });

  final List<PlayingCard> cards;

  /// Hand number, so a new hand clears the table.
  final int hand;
  final double cardWidth;
  final Set<PlayingCard>? winning;
  final double factor;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  /// Cards from this index on arrived together and are turned over in turn.
  /// Whatever was there when the screen opened simply lies there.
  late int _freshFrom = widget.cards.length;

  @override
  void didUpdateWidget(BoardView old) {
    super.didUpdateWidget(old);
    if (old.hand != widget.hand) {
      _freshFrom = 0;
    } else if (old.cards.length < widget.cards.length) {
      _freshFrom = old.cards.length;
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.cardWidth;
    final spoken = widget.cards.map((c) => c.spokenName).join(', ');
    return Semantics(
      container: true,
      label: widget.cards.isEmpty
          ? 'No cards on the board yet'
          : 'Board: $spoken',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < 5; i++)
            SizedBox(
              width: w,
              height: w * kCardAspect,
              child: i < widget.cards.length
                  ? _BoardCard(
                      key: ValueKey('${widget.hand}/$i'),
                      card: widget.cards[i],
                      width: w,
                      delay: i >= _freshFrom
                          ? Duration(milliseconds: 130 * (i - _freshFrom))
                          : null,
                      winning: widget.winning?.contains(widget.cards[i]),
                      factor: widget.factor,
                    )
                  : widget.cards.isEmpty
                  ? null
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(w * 0.09),
                        color: Colors.black.withValues(alpha: 0.10),
                        border: Border.all(
                          color: Felt.ivory.withValues(alpha: 0.10),
                        ),
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

class _BoardCard extends StatefulWidget {
  const _BoardCard({
    super.key,
    required this.card,
    required this.width,
    required this.delay,
    required this.winning,
    required this.factor,
  });

  final PlayingCard card;
  final double width;

  /// Null to skip the animation.
  final Duration? delay;
  final bool? winning;
  final double factor;

  @override
  State<_BoardCard> createState() => _BoardCardState();
}

class _BoardCardState extends State<_BoardCard>
    with SingleTickerProviderStateMixin {
  static const _move = Duration(milliseconds: 420);

  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: ((widget.delay ?? Duration.zero) + _move) * widget.factor,
    value: widget.delay == null || widget.factor == 0 ? 1 : 0,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _in,
    curve: Interval(
      (widget.delay ?? Duration.zero).inMilliseconds /
          ((widget.delay ?? Duration.zero) + _move).inMilliseconds,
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
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WinningCard(
    state: widget.winning,
    width: widget.width,
    factor: widget.factor,
    child: AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        final t = _progress.value;
        return Opacity(
          opacity: min(1, t * 4),
          child: Transform.translate(
            offset: Offset(0, -(1 - t) * widget.width * 0.7),
            child: FlippingCard(
              card: widget.card,
              width: widget.width,
              turn: t,
            ),
          ),
        );
      },
    ),
  );
}

/// A number that counts up or down to its new value.
class CountingText extends StatelessWidget {
  const CountingText(
    this.value, {
    super.key,
    required this.style,
    required this.factor,
    this.format = Chips.short,
  });

  final int value;
  final TextStyle style;
  final double factor;
  final String Function(int) format;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.toDouble()),
    duration: const Duration(milliseconds: 500) * factor,
    curve: Curves.easeOutCubic,
    builder: (context, v, _) =>
        Text(format(v.round()), maxLines: 1, softWrap: false, style: style),
  );
}

/// The pot in the middle, with side pots spelled out.
class PotView extends StatelessWidget {
  const PotView({
    super.key,
    required this.total,
    required this.pots,
    required this.scale,
    required this.factor,
  });

  final int total;

  /// Collected pots, main pot first.
  final List<int> pots;
  final double scale;
  final double factor;

  @override
  Widget build(BuildContext context) {
    final side = pots.length > 1 ? pots.skip(1).toList() : const <int>[];
    return Semantics(
      container: true,
      label: [
        'Pot ${Chips.full(total)}',
        for (final p in side) 'side pot ${Chips.full(p)}',
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          5 * scale,
          3 * scale,
          11 * scale,
          3 * scale,
        ),
        decoration: ShapeDecoration(
          color: Colors.black.withValues(alpha: 0.34),
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ChipPile(total, size: 20 * scale, limit: 3),
            SizedBox(width: 6 * scale),
            Text(
              side.isEmpty ? 'Pot ' : 'Pots ',
              style: Type.number.copyWith(
                fontSize: 13 * scale,
                color: Felt.ivory.withValues(alpha: 0.75),
              ),
            ),
            if (side.isEmpty)
              CountingText(
                total,
                factor: factor,
                style: Type.number.copyWith(fontSize: 17 * scale),
              )
            else
              Text(
                pots.map(Chips.short).join(' + '),
                style: Type.number.copyWith(fontSize: 15 * scale),
              ),
          ],
        ),
      ),
    );
  }
}

/// Chips in front of a player.
class BetView extends StatelessWidget {
  const BetView({super.key, required this.amount, required this.scale});

  final int amount;
  final double scale;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      padding: EdgeInsets.fromLTRB(3 * scale, 1 * scale, 7 * scale, 1 * scale),
      decoration: ShapeDecoration(
        color: Colors.black.withValues(alpha: 0.38),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 19 * scale,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ChipPile(amount, size: 19 * scale, limit: 3),
            ),
          ),
          SizedBox(width: 4 * scale),
          Text(
            Chips.compact(amount),
            style: Type.number.copyWith(fontSize: 14 * scale),
          ),
        ],
      ),
    ),
  );
}

/// Names the winner and the winning hand.
class WinBanner extends StatelessWidget {
  const WinBanner({
    super.key,
    required this.title,
    required this.detail,
    required this.scale,
  });

  final String title;
  final String detail;
  final double scale;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 16 * scale, vertical: 5 * scale),
    decoration: BoxDecoration(
      color: Brand.palette.plate,
      borderRadius: BorderRadius.circular(12 * scale),
      border: Border.all(color: Felt.brass, width: 1.2),
      boxShadow: softShadow(
        const BoxShadow(color: Color(0x80000000), blurRadius: 14),
      ),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: Type.number.copyWith(
            fontSize: 16 * scale,
            color: Felt.brassHi,
          ),
        ),
        if (detail.isNotEmpty)
          Text(
            detail,
            textAlign: TextAlign.center,
            style: Type.number.copyWith(
              fontSize: 13 * scale,
              fontWeight: FontWeight.w400,
            ),
          ),
      ],
    ),
  );
}
