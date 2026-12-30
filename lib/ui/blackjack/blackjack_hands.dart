import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/blackjack/blackjack.dart';
import '../format.dart';
import '../table/board.dart';
import 'blackjack_controller.dart';
import 'hand_view.dart';

/// The dealer's cards, the house rules, and the player's hands.
class BlackjackHands extends StatelessWidget {
  const BlackjackHands({
    super.key,
    required this.game,
    required this.cardWidth,
    required this.width,
    required this.scale,
  });

  final BlackjackController game;
  final double cardWidth;

  /// Room for everything side by side.
  final double width;
  final double scale;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dealer(),
          SizedBox(height: 10 * scale),
          _middle(),
          SizedBox(height: 10 * scale),
          _player(),
        ],
      ),
    ),
  );

  Widget _dealer() {
    final table = game.table;
    final open = game.dealerOpen;
    final value = HandValue.of(open ? table.dealer : table.dealer.take(1));
    final shown = open ? table.dealer : table.dealer.take(1);
    final label = describeHand(
      value,
      natural: open && table.dealerHasBlackjack,
    );
    return Semantics(
      container: true,
      label: table.dealer.isEmpty
          ? 'The dealer has no cards'
          : 'Dealer: ${shown.map((c) => c.spokenName).join(', ')}'
                '${game.dealing ? '' : '. $label'}',
      excludeSemantics: true,
      child: Column(
        children: [
          FeltPill(
            table.dealer.isEmpty || game.dealing ? 'Dealer' : 'Dealer  $label',
            scale: scale,
          ),
          SizedBox(height: 6 * scale),
          CardFan(
            cards: table.dealer,
            hidden: open ? -1 : 1,
            width: cardWidth,
            room: width * 0.8,
            slot: 'd${table.round}',
            delays: _delays(1),
            factor: game.motion,
          ),
        ],
      ),
    );
  }

  /// The first cards go to the player and the dealer in turn.
  List<int> _delays(int offset) =>
      game.dealing ? [260 * offset, 260 * (offset + 2)] : const [0, 0];

  /// What is printed on the felt, or how the round went.
  Widget _middle() {
    final table = game.table;
    if (!game.showsResult) {
      return Text(
        'Blackjack pays 3 to 2\n'
        '${table.rules.hitsSoft17 ? 'Dealer hits soft 17' : 'Dealer stands on 17'}'
        '${table.insurance > 0 ? '  ·  Insured' : ''}',
        textAlign: TextAlign.center,
        style: Type.number.copyWith(
          fontSize: 13 * scale,
          height: 1.35,
          letterSpacing: 0.6,
          color: Felt.ivory.withValues(alpha: 0.55),
        ),
      );
    }
    final net = table.net;
    final natural = table.hands.any((h) => h.outcome == Outcome.blackjack);
    return Semantics(
      liveRegion: true,
      child: WinBanner(
        title: net > 0
            ? '${natural ? 'Blackjack! ' : ''}You win ${Chips.full(net)}'
            : net < 0
            ? 'The house wins ${Chips.full(-net)}'
            : 'Nobody wins',
        detail: '',
        scale: scale,
      ),
    );
  }

  Widget _player() {
    final table = game.table;
    final hands = table.hands;
    if (hands.isEmpty) {
      return Column(
        children: [
          CardSlot(width: cardWidth),
          SizedBox(height: 6 * scale),
          _bet(game.bet),
        ],
      );
    }
    final several = hands.length > 1;
    final playing = !game.busy && table.phase == BlackjackPhase.playing;
    final gap = 10 * scale;
    // On a wide table the hands stay close enough to be seen together.
    final room = min(
      (width - gap * (hands.length - 1)) / hands.length,
      cardWidth * (hands.length == 1 ? 6 : 2.6),
    );
    final cardsWide = min(cardWidth, room * (hands.length == 1 ? 1 : 0.62));
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, hand) in hands.indexed) ...[
          if (i > 0) SizedBox(width: gap),
          SizedBox(
            width: room,
            child: HandView(
              hand: hand,
              owner: several ? 'Your hand ${i + 1}' : 'Your hand',
              slot: 'p${table.round}/${hands.length}/$i',
              active: playing && table.active == i,
              dimmed: several && playing && table.active != i,
              dealing: game.dealing,
              showsResult: game.showsResult,
              factor: game.motion,
              cardWidth: cardsWide,
              room: room,
              scale: scale,
              delays: _delays(0),
              bet: _bet(hand.bet),
            ),
          ),
        ],
      ],
    );
  }

  Widget _bet(int amount) => SizedBox(
    height: 24 * scale,
    child: amount == 0
        ? null
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: BetView(amount: amount, scale: scale),
          ),
  );
}
