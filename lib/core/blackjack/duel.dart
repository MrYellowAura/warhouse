import 'dart:math';

import '../cards.dart';
import 'blackjack.dart';
import 'duel_config.dart';

enum DuelPhase {
  /// Both choose a bet that the other cannot see.
  betting,

  /// Both play their hands, at the same time.
  playing,

  /// The hidden card is open and the dealer draws.
  dealer,

  /// Bets are paid.
  settled,

  /// Somebody has won, or nobody.
  over,
}

enum DuelMove { hit, stand, double, split }

/// Blackjack for two against each other: the rules and the chips.
///
/// Both begin with the same chips and play against the same dealer. After the
/// last round, or once somebody cannot pay the smallest bet, whoever has more
/// chips wins. Bets, splits and doubles work as in [Blackjack]. There is no
/// insurance.
class BlackjackDuel {
  BlackjackDuel(this.config, {Random? random})
    : _shoe = Shoe(random ?? Random.secure()),
      boxes = [
        for (var i = 0; i < players; i++) BlackjackBox(config.startingChips),
      ];

  static const players = 2;

  final DuelConfig config;
  final Shoe _shoe;
  final List<BlackjackBox> boxes;

  /// Bets for the coming deal, null for whoever is still thinking.
  final List<int?> bets = List.filled(players, null);
  final List<PlayingCard> dealer = [];

  /// The bets of the last round, zero before the first.
  final List<int> lastBets = List.filled(players, 0);

  int get round => _round;
  int _round = 1;

  DuelPhase get phase => _phase;
  DuelPhase _phase = DuelPhase.betting;

  /// The winner's seat once the duel is over, or null when it is a draw.
  int? get winner => _winner;
  int? _winner;

  bool get dealerOpen => _phase.index >= DuelPhase.dealer.index;

  /// Whether [seat] has something to decide.
  bool isWaitingFor(int seat) => switch (_phase) {
    DuelPhase.betting => bets[seat] == null,
    DuelPhase.playing => boxes[seat].isPlaying,
    _ => false,
  };

  /// Places a bet, and deals once both have. Returns false, changing nothing,
  /// when that is not possible.
  bool bet(int seat, int amount) {
    if (_phase != DuelPhase.betting || bets[seat] != null) return false;
    if (amount < DuelConfig.minBet || amount > boxes[seat].chips) return false;
    bets[seat] = lastBets[seat] = amount;
    if (!bets.contains(null)) _deal();
    return true;
  }

  void _deal() {
    _shoe.prepare(config.decks);
    final first = [for (final _ in boxes) _shoe.draw()];
    dealer
      ..clear()
      ..add(_shoe.draw());
    for (final (i, box) in boxes.indexed) {
      box.begin([first[i], _shoe.draw()], bets[i]!);
    }
    dealer.add(_shoe.draw());
    // The dealer looks for a blackjack before anybody acts.
    final blackjack = HandValue.of(dealer).total == 21;
    for (final box in boxes) {
      final hand = box.hands.single;
      hand.isDone = blackjack || hand.isBlackjack;
    }
    _phase = DuelPhase.playing;
    _closeIfDone();
  }

  bool act(int seat, DuelMove move) {
    final box = boxes[seat];
    if (_phase != DuelPhase.playing || !box.isPlaying) return false;
    switch (move) {
      case DuelMove.hit:
        box.hit(_shoe.draw);
      case DuelMove.stand:
        box.stand();
      case DuelMove.double:
        if (!box.canDouble) return false;
        box.doubleDown(_shoe.draw);
      case DuelMove.split:
        if (!box.canSplit) return false;
        box.split(_shoe.draw);
    }
    _closeIfDone();
    return true;
  }

  void _closeIfDone() {
    if (!boxes.any((b) => b.isPlaying)) _phase = DuelPhase.dealer;
  }

  /// The dealer's next move: one card, or settling the bets when done.
  void dealerStep() {
    if (_phase != DuelPhase.dealer) return;
    // Against busts and blackjacks alone there is nothing to draw for.
    final contested = boxes.any(
      (b) => b.hands.any((h) => !h.value.isBust && !h.isBlackjack),
    );
    if (contested && dealerDraws(dealer, config.table)) {
      dealer.add(_shoe.draw());
      return;
    }
    for (final box in boxes) {
      box.settle(dealer);
    }
    _phase = DuelPhase.settled;
  }

  /// Goes on after the bets were paid: another round, or the end.
  void next() {
    if (_phase != DuelPhase.settled) return;
    final [a, b] = boxes;
    if (_round >= config.rounds || min(a.chips, b.chips) < DuelConfig.minBet) {
      _phase = DuelPhase.over;
      _winner = a.chips == b.chips ? null : (a.chips > b.chips ? 0 : 1);
      return;
    }
    _round++;
    _phase = DuelPhase.betting;
    bets.fillRange(0, players, null);
    dealer.clear();
    for (final box in boxes) {
      box.clear();
    }
  }

  /// [seat] has left, which wins the duel for the other.
  void forfeit(int seat) {
    if (_phase == DuelPhase.over) return;
    _phase = DuelPhase.over;
    _winner = 1 - seat;
  }

  /// Puts [cards] on top of a fresh shoe, the first one to be drawn first.
  void stackShoe(List<PlayingCard> cards) => _shoe.stack(config.decks, cards);
}
