import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/blackjack/blackjack.dart';
import '../../core/blackjack/duel.dart';
import '../../core/blackjack/duel_view.dart';
import '../../core/cards.dart';
import '../../services/settings.dart';
import '../format.dart';
import '../table/board.dart';
import '../table/emotes.dart';
import '../table/seat_pod.dart';
import '../table/table_surface.dart';
import '../widgets/asset_image.dart';
import '../widgets/playing_card.dart';
import 'duel_controller.dart';
import 'hand_view.dart';

/// The felt of a duel: the dealer, and both players below. On tall screens the
/// opponent sits between the two, on wide ones next to the player.
class DuelStage extends StatelessWidget {
  const DuelStage({super.key, required this.game, required this.theme});

  final DuelController game;
  final TableTheme theme;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final wide = size.width > size.height * 1.05;
      final scale =
          (wide
                  ? min(size.width / 640, size.height / 330)
                  : min(size.width / 380, size.height / 520))
              .clamp(0.55, 1.7);
      final table = Rect.fromLTWH(8, 4, size.width - 16, size.height - 12);
      // On wide tables the lower corners are round, and the players sit there.
      final width = wide
          ? min(table.width * 0.84, table.height * 2.2)
          : table.width - 48 * scale;
      final rows = wide ? 2 : 3;
      final card = min(
        (size.height - (wide ? 150 : 215) * scale) / rows / kCardAspect,
        size.width * (wide ? 0.12 : 0.2),
      ).clamp(28.0, 124.0);
      return Stack(
        children: [
          Positioned.fill(
            child: TableSurface(table: table, theme: theme, scale: scale),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 8 + 24 * scale,
                vertical: 4 + 14 * scale,
              ),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.12,
                child: ListenableBuilder(
                  listenable: game,
                  builder: (context, _) => FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: width,
                      child: _layout(wide, width, card, scale),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _layout(bool wide, double width, double card, double scale) {
    final view = game.view;
    final near = view.hero < 0 ? 0 : view.hero;
    Widget side(int seat, double room) => _Side(
      game: game,
      index: seat,
      cardWidth: card,
      room: room,
      scale: scale,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _dealer(card, width * 0.8, scale),
        SizedBox(height: 8 * scale),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: side(near, width * 0.48)),
              SizedBox(width: width * 0.04),
              Expanded(child: side(1 - near, width * 0.48)),
            ],
          )
        else ...[
          side(1 - near, width),
          SizedBox(height: 10 * scale),
          side(near, width),
        ],
      ],
    );
  }

  Widget _dealer(double card, double room, double scale) {
    final view = game.view;
    final open = view.phase.index >= DuelPhase.dealer.index && !game.dealing;
    final cards = view.dealer.nonNulls.toList();
    final shown = open ? cards : cards.take(1).toList();
    final value = HandValue.of(shown);
    final label = describeHand(
      value,
      natural: open && cards.length == 2 && value.total == 21,
    );
    final quiet = cards.isEmpty || game.dealing;
    return Semantics(
      container: true,
      label: cards.isEmpty
          ? 'The dealer has no cards'
          : 'Dealer: ${shown.map((c) => c.spokenName).join(', ')}'
                '${game.dealing ? '' : '. $label'}',
      excludeSemantics: true,
      child: Column(
        children: [
          FeltPill(quiet ? 'Dealer' : 'Dealer  $label', scale: scale),
          SizedBox(height: 5 * scale),
          CardFan(
            // Nobody knows the hidden card yet. Its back looks like any other.
            cards: [for (final c in view.dealer) c ?? PlayingCard.fromId(0)],
            hidden: open ? -1 : 1,
            width: card,
            room: room,
            slot: 'd${view.round}',
            delays: _delays(2),
            factor: game.dealMotion,
          ),
        ],
      ),
    );
  }

  /// The first cards go around the table twice.
  List<int> _delays(int place) => dealDelays(game, place);
}

List<int> dealDelays(DuelController game, int place) => game.dealing
    ? [DuelController.dealStep * place, DuelController.dealStep * (place + 3)]
    : const [0, 0];

/// One player: face, name and chips, with the hands beside them.
class _Side extends StatelessWidget {
  const _Side({
    required this.game,
    required this.index,
    required this.cardWidth,
    required this.room,
    required this.scale,
  });

  final DuelController game;
  final int index;
  final double cardWidth;
  final double room;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final view = game.view;
    final seat = view.seats[index];
    final mine = index == view.hero;
    final plate = 82 * scale;
    final gap = 10 * scale;
    final cards = room - plate - gap;
    return SizedBox(
      width: room,
      child: Row(
        children: [
          SizedBox(width: plate, child: _plate(seat, mine)),
          SizedBox(width: gap),
          SizedBox(
            width: cards,
            height: cardWidth * kCardAspect + 54 * scale,
            child: Center(child: _hands(view, seat, mine, cards)),
          ),
        ],
      ),
    );
  }

  Widget _plate(DuelSeat seat, bool mine) {
    final clock = game.clocks[index];
    final size = 50 * scale;
    final emote = game.emotes[index];
    final view = game.view;
    final leads =
        view.seats[index].chips > view.seats[1 - index].chips &&
        view.phase == DuelPhase.settled;
    return Semantics(
      container: true,
      label: [
        mine ? 'You' : seat.player.name,
        '${Chips.full(seat.chips)} chips',
        if (!seat.connected) 'Offline',
        if (seat.isReady) 'ready',
        if (seat.isDeciding) 'deciding',
        ?emote?.text,
      ].join(', '),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: seat.connected ? 1 : 0.45,
                child: Avatar(
                  seat.player.avatar,
                  size: size,
                  ring: leads ? Felt.brass : const Color(0xFF5A464C),
                  ringWidth: 2 * scale,
                ),
              ),
              if (clock != null && !game.dealing)
                RepaintBoundary(
                  child: TurnRing(clock: clock, size: size),
                ),
              if (!seat.connected)
                Icon(
                  Icons.wifi_off_rounded,
                  size: size * 0.45,
                  color: Felt.ivory,
                ),
              if (seat.isReady)
                Positioned(
                  right: -3 * scale,
                  bottom: -2 * scale,
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 20 * scale,
                    color: Felt.brassHi,
                  ),
                ),
              if (emote != null)
                Positioned(
                  left: 0,
                  top: -14 * scale,
                  child: EmoteBubble(emote, scale: scale),
                ),
            ],
          ),
          SizedBox(height: 3 * scale),
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: 5 * scale,
              vertical: 2 * scale,
            ),
            decoration: BoxDecoration(
              color: Brand.palette.plate,
              borderRadius: BorderRadius.circular(9 * scale),
              border: Border.all(
                color: mine ? Felt.brass : Brand.palette.plateLine,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(
                    mine ? 'You' : seat.player.name,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontWeight: FontWeight.w500,
                      fontSize: 11.5 * scale,
                      height: 1.2,
                      color: Felt.ivory,
                    ),
                  ),
                  CountingText(
                    seat.chips,
                    factor: game.motion,
                    style: Type.number.copyWith(
                      fontSize: 16 * scale,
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
  }

  Widget _hands(DuelView view, DuelSeat seat, bool mine, double width) {
    final hands = seat.hands;
    if (hands.isEmpty) {
      final bet = seat.bet ?? (mine && game.canBet ? game.bet : 0);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CardSlot(width: cardWidth),
          SizedBox(height: 5 * scale),
          _bet(bet),
        ],
      );
    }
    final playing = view.phase == DuelPhase.playing && !game.dealing;
    final several = hands.length > 1;
    final gap = 6 * scale;
    final each = min(
      (width - gap * (hands.length - 1)) / hands.length,
      cardWidth * (several ? 2.6 : 6),
    );
    final owner = mine ? 'Your hand' : "${seat.player.name}'s hand";
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, hand) in hands.indexed) ...[
          if (i > 0) SizedBox(width: gap),
          SizedBox(
            width: each,
            child: HandView(
              hand: hand,
              owner: several ? '$owner ${i + 1}' : owner,
              slot: '$index/${view.round}/${hands.length}/$i',
              active: playing && seat.isDeciding && seat.active == i,
              dimmed: several && playing && seat.isDeciding && seat.active != i,
              dealing: game.dealing,
              showsResult: view.phase == DuelPhase.settled,
              factor: game.dealMotion,
              cardWidth: min(cardWidth, each * (several ? 0.62 : 1)),
              room: each,
              scale: scale,
              delays: dealDelays(game, index),
              bet: _bet(hand.bet),
            ),
          ),
        ],
      ],
    );
  }

  Widget _bet(int amount) => SizedBox(
    height: 22 * scale,
    child: amount == 0
        ? null
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: BetView(amount: amount, scale: scale),
          ),
  );
}
