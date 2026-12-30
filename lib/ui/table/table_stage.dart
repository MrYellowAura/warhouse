import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/poker_table.dart';
import '../../core/table_view.dart';
import '../../services/settings.dart';
import '../format.dart';
import '../widgets/asset_image.dart';
import '../widgets/chips.dart';
import 'board.dart';
import 'emotes.dart';
import 'hole_cards.dart';
import 'seat_pod.dart';
import 'table_controller.dart';
import 'table_layout.dart';
import 'table_surface.dart';

/// Everything on and around the felt, laid out for the space it gets.
class TableStage extends StatefulWidget {
  const TableStage({super.key, required this.controller, required this.theme});

  final TableController controller;
  final TableTheme theme;

  @override
  State<TableStage> createState() => _TableStageState();
}

class _TableStageState extends State<TableStage> {
  Size? _lastSize;

  TableController get _c => widget.controller;
  TableView get _view => _c.view;

  /// Occupied seats, clockwise from the viewer's own.
  List<int> _seatOrder() {
    final n = _view.seats.length;
    final first = max(0, _view.heroSeat);
    return [
      for (var i = 0; i < n; i++)
        if (_view.seats[(first + i) % n] != null) (first + i) % n,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final order = _seatOrder();
        final layout = TableLayout(size, max(1, order.length));
        final slotOf = {for (final (i, seat) in order.indexed) seat: i};
        // Seats glide when somebody comes or goes, not while resizing.
        final glide = size == _lastSize ? motion.ms(420) : Duration.zero;
        _lastSize = size;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: TableSurface(
                table: layout.surface,
                theme: widget.theme,
                scale: layout.scale,
              ),
            ),
            _emblem(layout, motion),
            Positioned.fromRect(
              rect: layout.board,
              child: RepaintBoundary(
                child: BoardView(
                  cards: _view.board,
                  hand: _view.handNumber,
                  cardWidth: layout.boardCardWidth,
                  winning: _c.winningCards,
                  factor: motion.factor,
                ),
              ),
            ),
            ..._centre(layout, motion),
            for (final seat in order)
              if (_view.seats[seat]!.bet > 0)
                _At(
                  key: ValueKey('bet$seat'),
                  layout.slots[slotOf[seat]!].bet,
                  duration: glide,
                  child: _PopIn(
                    factor: motion.factor,
                    child: BetView(
                      amount: _view.seats[seat]!.bet,
                      scale: layout.scale,
                    ),
                  ),
                ),
            for (final seat in order.reversed)
              AnimatedPositioned.fromRect(
                key: ValueKey('seat${_view.seats[seat]!.player.id}'),
                duration: glide,
                curve: Curves.easeInOutCubic,
                rect: layout.slots[slotOf[seat]!].rect,
                child: RepaintBoundary(
                  child: seat == _view.heroSeat
                      ? _hero(layout, slotOf, motion)
                      : _opponent(seat, layout, slotOf, motion),
                ),
              ),
            if (slotOf[_view.button] case final slot?)
              _At(
                key: const ValueKey('button'),
                layout.slots[slot].dealer,
                duration: motion.ms(420),
                child: DealerButton(
                  size: 19 * (slot == 0 ? layout.heroScale : layout.scale),
                ),
              ),
            for (final flight in _c.flights)
              _Flight(
                key: ValueKey('flight${flight.id}'),
                from: _spot(flight.from, layout, slotOf),
                to: _spot(flight.to, layout, slotOf),
                duration: motion.ms(flight.to is BetSpot ? 240 : 460),
                onDone: () => _c.flightDone(flight),
                child: ChipPile(
                  flight.amount,
                  size: 24 * layout.scale,
                  limit: 4,
                ),
              ),
            for (final MapEntry(key: seat, value: active) in _c.emotes.entries)
              if (slotOf[seat] case final slot?)
                _emote(layout, slot, active, motion),
          ],
        );
      },
    );
  }

  /// The club's emblem on the felt, which gives way to the board.
  Widget _emblem(TableLayout layout, Motion motion) {
    final width = min(layout.surface.width * 0.62, layout.board.height * 2.9);
    return Positioned.fromRect(
      rect: Rect.fromCenter(
        center: layout.board.center,
        width: width,
        height: width / 2,
      ),
      child: AnimatedOpacity(
        duration: motion.ms(300),
        opacity: _view.board.isEmpty ? 0.2 : 0,
        child: const AssetPicture('assets/table/emblem.webp'),
      ),
    );
  }

  Offset _spot(ChipSpot spot, TableLayout layout, Map<int, int> slotOf) {
    Offset seatAt(int seat) {
      final slot = slotOf[seat];
      if (slot == null) return layout.pot;
      if (seat == _view.heroSeat) return layout.heroPlate.center;
      final rect = layout.slots[slot].rect;
      return Offset(rect.center.dx, rect.bottom - 18 * layout.scale);
    }

    return switch (spot) {
      PotSpot() => layout.pot,
      SeatSpot(:final seat) => seatAt(seat),
      BetSpot(:final seat) =>
        slotOf[seat] == null ? layout.pot : layout.slots[slotOf[seat]!].bet,
    };
  }

  /// The pot, or the winner once the hand is decided.
  List<Widget> _centre(TableLayout layout, Motion motion) {
    final view = _view;
    final complete = view.phase == HandPhase.complete;
    final banner =
        complete && _c.payout != Payout.reveal && view.results.isNotEmpty;
    final showPot = view.potTotal > 0 && !banner && view.handNumber > 0;
    final width = layout.potWidth;
    // The banner is taller than the pot and grows upwards from the board.
    final bottom =
        layout.board.top - (banner ? layout.board.height * 0.05 : 0) - 5;
    return [
      Positioned(
        key: const ValueKey('centre'),
        left: layout.pot.dx - width / 2,
        width: width,
        top: 0,
        height: bottom,
        child: IgnorePointer(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.bottomCenter,
            child: banner
                ? _PopIn(
                    key: ValueKey('banner${view.handNumber}'),
                    factor: motion.factor,
                    child: Semantics(liveRegion: true, child: _banner(layout)),
                  )
                : showPot
                ? PotView(
                    total: view.potTotal,
                    pots: view.pots,
                    scale: layout.scale,
                    factor: motion.factor,
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    ];
  }

  Widget _banner(TableLayout layout) {
    final view = _view;
    final won = <int, int>{};
    for (final pot in view.results) {
      for (final w in pot.winners) {
        won[w.seat] = (won[w.seat] ?? 0) + w.amount;
      }
    }
    String name(int seat) => seat == view.heroSeat
        ? 'You'
        : view.seats[seat]?.player.name ?? 'The winner';
    final split = view.results.length == 1 && won.length > 1;
    final String title;
    if (split) {
      final names = won.keys.map(name).toList();
      title =
          '${names.take(names.length - 1).join(', ')} and ${names.last} split '
          '${Chips.full(view.results.first.amount)}';
    } else {
      title = [
        for (final MapEntry(key: seat, value: amount) in won.entries)
          '${name(seat)} ${seat == view.heroSeat ? 'win' : 'wins'} '
              '${Chips.full(amount)}',
      ].take(3).join('\n');
    }
    return WinBanner(
      title: title,
      // With several pots there are several winning hands. The seats name them.
      detail: view.results.length == 1 || won.length == 1
          ? view.results.first.description
          : '',
      scale: layout.scale,
    );
  }

  /// Two delays for the cards of [seat], following the order of the deal.
  List<Duration> _delays(int seat) {
    final order = _c.dealOrder;
    final turn = max(0, order.indexOf(seat));
    return [_c.dealStep * turn, _c.dealStep * (turn + order.length)];
  }

  Offset? _dealFrom(TableLayout layout, Map<int, int> slotOf, Offset origin) {
    if (_c.dealtHand != _view.handNumber) return null;
    final slot = slotOf[_view.button];
    return (slot == null ? layout.pot : layout.slots[slot].dealer) - origin;
  }

  Widget _holeCards(
    SeatView seat, {
    required CardPose hidden,
    required CardPose shown,
    required Offset? dealFrom,
    required double factor,
  }) {
    final hero = seat.index == _view.heroSeat;
    final contested =
        _view.phase == HandPhase.complete && _c.winningCards != null;
    return HoleCards(
      key: ValueKey('cards${_view.handNumber}'),
      cards: seat.cards,
      hidden: hidden,
      shown: shown,
      gone: seat.folded && !hero,
      dimmed: seat.folded && hero,
      dealFrom: dealFrom,
      dealDelays: _delays(seat.index),
      winning: contested && seat.cards != null && !seat.folded
          ? _c.winningCards
          : null,
      factor: factor,
    );
  }

  int _shownStack(SeatView seat) =>
      _view.phase == HandPhase.complete && _c.payout != Payout.paid
      ? seat.stack - seat.won
      : seat.stack;

  bool _wins(SeatView seat) =>
      seat.won > 0 &&
      _view.phase == HandPhase.complete &&
      _c.payout != Payout.reveal;

  TurnClock? _clockOf(SeatView seat) =>
      _view.toAct == seat.index ? _c.clock : null;

  Widget _opponent(
    int index,
    TableLayout layout,
    Map<int, int> slotOf,
    Motion motion,
  ) {
    final seat = _view.seats[index]!;
    final slot = layout.slots[slotOf[index]!];
    final s = slot.rect.width / TableLayout.podWidth;
    // A spectator sees somebody in the hero's place: use the same pod there.
    final left = slotOf[index] == 0
        ? (slot.rect.width - TableLayout.podWidth * layout.scale) / 2
        : 0.0;
    final unit = slotOf[index] == 0 ? layout.scale : s;
    final tag = SeatTag.of(_view, seat, _c.payout);
    final wins = _wins(seat);
    return Semantics(
      container: true,
      label: describeSeat(_view, seat, tag),
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: left + 12 * unit,
            top: 3 * unit,
            child: SeatAvatar(
              seat: seat,
              size: 50 * unit,
              active: _view.toAct == index,
              wins: wins,
              factor: motion.factor,
            ),
          ),
          if (seat.inHand)
            Positioned.fill(
              child: _holeCards(
                seat,
                hidden: CardPose(
                  width: 22 * unit,
                  centre: Offset(
                    left + (slot.cardsOnLeft ? 11 : 63) * unit,
                    38 * unit,
                  ),
                  spread: 9 * unit,
                  tilt: 0.12,
                ),
                shown: CardPose(
                  width: 37 * unit,
                  centre: Offset(left + 37 * unit, 27 * unit),
                  spread: 34 * unit,
                  tilt: 0.03,
                ),
                dealFrom: _dealFrom(layout, slotOf, slot.rect.topLeft),
                factor: motion.factor,
              ),
            ),
          // Above the cards, which overlap the avatar.
          if (_clockOf(seat) case final clock?)
            Positioned(
              left: left + 12 * unit,
              top: 3 * unit,
              child: TurnRing(clock: clock, size: 50 * unit),
            ),
          Positioned(
            left: left,
            top: 54 * unit,
            width: TableLayout.podWidth * unit,
            height: 36 * unit,
            child: SeatPlate(
              seat: seat,
              stack: _shownStack(seat),
              scale: unit,
              active: _view.toAct == index,
              wins: wins,
              factor: motion.factor,
            ),
          ),
          // It would cover the clock, and the last action no longer matters.
          if (tag != null && _view.toAct != index)
            Positioned(
              left: left - 3 * unit,
              width: (TableLayout.podWidth + 6) * unit,
              top: 40.5 * unit,
              height: 14.5 * unit,
              child: Center(child: TagPill(tag, height: 14.5 * unit)),
            ),
        ],
      ),
    );
  }

  Widget _hero(TableLayout layout, Map<int, int> slotOf, Motion motion) {
    final seat = _view.hero!;
    final origin = layout.slots.first.rect.topLeft;
    final s = layout.heroScale;
    final tag = SeatTag.of(_view, seat, _c.payout, namesHand: false);
    final wins = _wins(seat);
    final plate = layout.heroPlate.shift(-origin);
    final cards = layout.heroCards.shift(-origin);
    final pose = CardPose(
      width: layout.heroCardWidth,
      centre: cards.center,
      spread: layout.heroCardWidth * 0.75,
      tilt: 0.045,
    );
    return Semantics(
      container: true,
      label: [
        describeSeat(_view, seat, tag),
        if (_view.heroHand.isNotEmpty) _view.heroHand,
      ].join(', '),
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (seat.inHand)
            Positioned.fill(
              child: _holeCards(
                seat,
                hidden: pose,
                shown: pose,
                dealFrom: _dealFrom(layout, slotOf, origin),
                factor: motion.factor,
              ),
            ),
          Positioned.fromRect(
            rect: plate,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: SeatPlate(
                    seat: seat,
                    stack: _shownStack(seat),
                    scale: s * 1.12,
                    active: _view.toAct == seat.index,
                    wins: wins,
                    factor: motion.factor,
                    align: CrossAxisAlignment.start,
                    padding: EdgeInsets.only(left: 50 * s),
                  ),
                ),
                Positioned(
                  left: 1 * s,
                  top: (plate.height - 47 * s) / 2,
                  child: SeatAvatar(
                    seat: seat,
                    size: 47 * s,
                    active: _view.toAct == seat.index,
                    wins: wins,
                    factor: motion.factor,
                  ),
                ),
                if (_clockOf(seat) case final clock?)
                  Positioned(
                    left: 1 * s,
                    top: (plate.height - 47 * s) / 2,
                    child: TurnRing(clock: clock, size: 47 * s),
                  ),
              ],
            ),
          ),
          if (tag != null)
            // Over the lower part of the cards, clear of name and stack.
            Positioned(
              left: cards.left,
              width: layout.tall
                  ? plate.right - 6 * s - cards.left
                  : cards.width,
              top: layout.tall ? plate.top - 9 * s : cards.bottom - 13 * s,
              child: Align(
                alignment: layout.tall
                    ? Alignment.centerRight
                    : Alignment.center,
                child: TagPill(tag, height: 16 * s),
              ),
            ),
          if (_view.heroHand.isNotEmpty && !_c.dealing)
            Positioned.fromRect(
              rect: layout.heroHand.shift(-origin),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 8 * s),
                    // Pale letters need something dark behind them.
                    decoration: Brand.isDark
                        ? null
                        : BoxDecoration(
                            color: Brand.palette.plate,
                            borderRadius: BorderRadius.circular(9 * s),
                          ),
                    child: Text(
                      _view.heroHand,
                      key: const Key('hero-hand'),
                      style: Type.number.copyWith(
                        fontSize: 14 * s,
                        color: Felt.ivory,
                        shadows: Brand.isDark
                            ? const [
                                Shadow(color: Color(0xCC000000), blurRadius: 4),
                              ]
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _emote(
    TableLayout layout,
    int slot,
    ActiveEmote active,
    Motion motion,
  ) {
    final hero = _view.heroSeat >= 0 && slot == 0;
    final rect = hero ? layout.heroHand : layout.slots[slot].rect;
    // Keep the bubble on the screen for seats at the edges.
    final reach = 70 * layout.scale;
    final x = min(
      max(rect.center.dx, reach),
      max(reach, layout.size.width - reach),
    );
    return _At(
      key: ValueKey('emote${active.id}'),
      Offset(x, hero ? rect.center.dy : rect.top + 16 * layout.scale),
      duration: Duration.zero,
      child: _PopIn(
        factor: motion.factor,
        child: EmoteBubble(active.emote, scale: layout.scale),
      ),
    );
  }
}

/// Centres [child] on a point, gliding when the point moves.
class _At extends StatelessWidget {
  const _At(
    this.point, {
    super.key,
    required this.duration,
    required this.child,
  });

  /// More than half the width of anything placed this way.
  static const _reach = 400.0;

  final Offset point;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedPositioned(
    duration: duration,
    curve: Curves.easeInOutCubic,
    left: point.dx - _reach,
    top: point.dy - _reach,
    width: _reach * 2,
    height: _reach * 2,
    child: IgnorePointer(child: Center(child: child)),
  );
}

/// Grows into place when it first appears.
class _PopIn extends StatelessWidget {
  const _PopIn({super.key, required this.factor, required this.child});
  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: factor == 0 ? 1 : 0.6, end: 1),
    duration: const Duration(milliseconds: 260) * factor,
    curve: Curves.easeOutBack,
    builder: (context, t, child) => Transform.scale(
      scale: t,
      child: Opacity(opacity: ((t - 0.6) * 5).clamp(0.0, 1.0), child: child),
    ),
    child: child,
  );
}

class _Flight extends StatelessWidget {
  const _Flight({
    super.key,
    required this.from,
    required this.to,
    required this.duration,
    required this.onDone,
    required this.child,
  });

  final Offset from;
  final Offset to;
  final Duration duration;
  final VoidCallback onDone;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: duration,
    curve: Curves.easeInOutCubic,
    onEnd: onDone,
    builder: (context, t, child) {
      final p = Offset.lerp(from, to, t)!;
      // A shallow arc reads as a toss rather than a slide.
      final lift = sin(t * pi) * (to - from).distance * 0.06;
      return Positioned(
        left: p.dx - 40,
        top: p.dy - 40 - lift,
        width: 80,
        height: 80,
        child: IgnorePointer(
          child: Center(
            child: Opacity(
              opacity: ((1 - t) * 6).clamp(0.0, 1.0),
              child: child,
            ),
          ),
        ),
      );
    },
    child: child,
  );
}
