import 'dart:math';

import '../cards.dart';

/// House rules that the player may change.
class BlackjackRules {
  const BlackjackRules({this.decks = 6, this.hitsSoft17 = false});

  static const deckChoices = [1, 2, 4, 6, 8];

  final int decks;

  /// The dealer draws on an ace and a six, which is a little worse for the
  /// player.
  final bool hitsSoft17;

  BlackjackRules copyWith({int? decks, bool? hitsSoft17}) => BlackjackRules(
    decks: decks ?? this.decks,
    hitsSoft17: hitsSoft17 ?? this.hitsSoft17,
  );
}

/// What a set of cards is worth.
class HandValue {
  const HandValue._(this.total, this.isSoft);

  factory HandValue.of(Iterable<PlayingCard> cards) {
    var total = 0;
    var ace = false;
    for (final c in cards) {
      total += c.rank == 14 ? 1 : min(c.rank, 10);
      ace |= c.rank == 14;
    }
    return ace && total <= 11
        ? HandValue._(total + 10, true)
        : HandValue._(total, false);
  }

  final int total;

  /// An ace counts eleven, so one more card cannot bust the hand.
  final bool isSoft;

  bool get isBust => total > 21;
}

enum Outcome { blackjack, win, push, lose, bust }

/// One hand of the player. Splitting makes more of them.
class PlayerHand {
  PlayerHand(this.cards, this.bet, {this.isSplit = false});

  final List<PlayingCard> cards;

  /// Chips on this hand, including those added by doubling.
  int bet;

  /// Came out of a pair. Twenty-one in two cards is no blackjack then.
  final bool isSplit;
  bool isDoubled = false;

  /// No more cards for this hand.
  bool isDone = false;

  /// Known once the round is settled.
  Outcome? outcome;

  /// Chips handed back, the bet included.
  int paid = 0;

  HandValue get value => HandValue.of(cards);

  bool get isBlackjack => !isSplit && cards.length == 2 && value.total == 21;

  Map<String, Object?> toJson() => {
    'cards': [for (final c in cards) c.id],
    'bet': bet,
    'split': isSplit,
    'doubled': isDoubled,
    'done': isDone,
    'outcome': outcome?.name,
    'paid': paid,
  };

  /// Throws when [j] is no such hand.
  factory PlayerHand.fromJson(Map<String, Object?> j) {
    final outcome = j['outcome'] as String?;
    return PlayerHand(
        _cardIds(j['cards']).map(PlayingCard.fromId).toList(),
        _amount(j['bet']),
        isSplit: j['split']! as bool,
      )
      ..isDoubled = j['doubled']! as bool
      ..isDone = j['done']! as bool
      ..outcome = outcome == null ? null : Outcome.values.byName(outcome)
      ..paid = _amount(j['paid']);
  }
}

List<int> _cardIds(Object? v) {
  final list = (v! as List).cast<int>().toList();
  if (list.any((id) => id < 0 || id > 51)) throw const FormatException();
  return list;
}

int _amount(Object? v) =>
    v is int && v >= 0 ? v : throw const FormatException();

/// One player's side of a table: their chips and their hands. The dealer and
/// the shoe belong to the table.
class BlackjackBox {
  BlackjackBox(this.chips);

  static const maxHands = 4;

  int chips;
  final List<PlayerHand> hands = [];

  /// Index of the hand being played.
  int active = 0;

  /// Some hand still wants a decision.
  bool get isPlaying => active < hands.length && !hands[active].isDone;

  PlayerHand get _hand => hands[active];
  bool get _firstTwo => isPlaying && _hand.cards.length == 2;

  bool get canDouble => _firstTwo && chips >= _hand.bet;
  bool get canSplit =>
      _firstTwo &&
      hands.length < maxHands &&
      chips >= _hand.bet &&
      _worth(_hand.cards[0]) == _worth(_hand.cards[1]);

  static int _worth(PlayingCard c) => c.rank == 14 ? 11 : min(c.rank, 10);

  /// Chips won or lost by the settled hands.
  int get net => hands.fold(0, (sum, h) => sum + h.paid - h.bet);

  /// Chips that came back when the hands were settled.
  int get returned => hands.fold(0, (sum, h) => sum + h.paid);

  void clear() {
    hands.clear();
    active = 0;
  }

  /// Puts [bet] on a new hand of [cards].
  void begin(List<PlayingCard> cards, int bet) {
    clear();
    chips -= bet;
    hands.add(PlayerHand(cards, bet));
  }

  void hit(PlayingCard Function() draw) {
    if (!isPlaying) return;
    _hand.cards.add(draw());
    // Nobody wants a card on twenty-one.
    if (_hand.value.total >= 21) _hand.isDone = true;
    _next();
  }

  void stand() {
    if (!isPlaying) return;
    _hand.isDone = true;
    _next();
  }

  /// Twice the bet for exactly one more card.
  void doubleDown(PlayingCard Function() draw) {
    if (!canDouble) return;
    chips -= _hand.bet;
    _hand
      ..bet *= 2
      ..isDoubled = true
      ..isDone = true
      ..cards.add(draw());
    _next();
  }

  /// Makes two hands out of a pair, the second with a bet of its own.
  void split(PlayingCard Function() draw) {
    if (!canSplit) return;
    final [a, b] = _hand.cards;
    final bet = _hand.bet;
    chips -= bet;
    final pair = [
      PlayerHand([a, draw()], bet, isSplit: true),
      PlayerHand([b, draw()], bet, isSplit: true),
    ];
    for (final h in pair) {
      if (a.rank == 14 || h.value.total == 21) h.isDone = true;
    }
    hands.replaceRange(active, active + 1, pair);
    _next();
  }

  void _next() {
    while (active < hands.length && hands[active].isDone) {
      active++;
    }
    if (active == hands.length) active--;
  }

  /// Compares every hand with the [dealer]'s cards and pays the bets.
  void settle(List<PlayingCard> dealer) {
    final house = HandValue.of(dealer);
    final houseBlackjack = dealer.length == 2 && house.total == 21;
    for (final h in hands) {
      final own = h.value;
      h
        ..isDone = true
        ..outcome = own.isBust
            ? Outcome.bust
            : houseBlackjack
            ? (h.isBlackjack ? Outcome.push : Outcome.lose)
            : h.isBlackjack
            ? Outcome.blackjack
            : house.isBust || own.total > house.total
            ? Outcome.win
            : own.total == house.total
            ? Outcome.push
            : Outcome.lose
        ..paid = switch (h.outcome!) {
          // Half a chip goes to the player.
          Outcome.blackjack => h.bet + (h.bet * 3 + 1) ~/ 2,
          Outcome.win => h.bet * 2,
          Outcome.push => h.bet,
          Outcome.lose || Outcome.bust => 0,
        };
    }
    chips += returned;
  }
}

/// The cards still to come, one to eight decks mixed together.
class Shoe {
  Shoe(this._random);

  final Random _random;
  int decks = 0;
  List<int> cards = [];

  /// Before a deal. A quarter of the shoe stays unplayed, as behind a cut card.
  void prepare(int wanted) {
    if (decks != wanted || cards.length < decks * 13) shuffle(wanted);
  }

  void shuffle(int wanted) {
    decks = wanted;
    cards = [
      for (var d = 0; d < decks; d++)
        for (var id = 0; id < 52; id++) id,
    ]..shuffle(_random);
  }

  PlayingCard draw() {
    // Many hands from a single deck can use it up.
    if (cards.isEmpty) shuffle(decks);
    return PlayingCard.fromId(cards.removeLast());
  }

  /// Puts [first] on top of a fresh shoe, its first card to be drawn first.
  void stack(int wanted, List<PlayingCard> first) {
    shuffle(wanted);
    cards.addAll([for (final c in first.reversed) c.id]);
  }
}

/// Whether the dealer has to take another card.
bool dealerDraws(List<PlayingCard> dealer, BlackjackRules rules) {
  final v = HandValue.of(dealer);
  return v.total < 17 || (v.total == 17 && v.isSoft && rules.hitsSoft17);
}

enum BlackjackPhase {
  /// Waiting for a bet.
  betting,

  /// The dealer shows an ace and offers insurance.
  insurance,

  /// The player decides about [Blackjack.active].
  playing,

  /// The hidden card is open and the dealer draws. See [Blackjack.dealerStep].
  dealer,

  /// Bets are paid. The cards stay until the next deal.
  settled,
}

/// A table for one against the house: the rules and the chips.
///
/// Blackjack pays 3 to 2 and insurance 2 to 1. The dealer looks for a blackjack
/// before the player acts. Any two cards may be doubled, also after a split.
/// Pairs may be split up to four hands, and split aces get one card each.
class Blackjack {
  Blackjack({
    this.rules = const BlackjackRules(),
    int chips = buyIn,
    Random? random,
  }) : _box = BlackjackBox(chips),
       _shoe = Shoe(random ?? Random.secure());

  static const buyIn = 1000;
  static const minBet = 5;
  static const maxBet = 100000;

  final BlackjackBox _box;
  final Shoe _shoe;

  /// Takes effect with the next deal.
  BlackjackRules rules;

  int get chips => _box.chips;

  BlackjackPhase get phase => _phase;
  BlackjackPhase _phase = BlackjackPhase.betting;

  /// Counts the deals, so that a screen can tell them apart.
  int get round => _round;
  int _round = 0;

  List<PlayerHand> get hands => _box.hands;
  final List<PlayingCard> dealer = [];

  /// Index of the hand being played.
  int get active => _box.active;

  /// Chips on insurance.
  int get insurance => _insurance;
  int _insurance = 0;

  /// The last bet, offered again for the next round.
  int get lastBet => _lastBet;
  int _lastBet = 0;

  /// Whether everybody can see the dealer's second card.
  bool get dealerOpen =>
      _phase == BlackjackPhase.dealer || _phase == BlackjackPhase.settled;

  HandValue get dealerValue =>
      HandValue.of(dealerOpen ? dealer : dealer.take(1));

  bool get dealerHasBlackjack =>
      dealer.length == 2 && HandValue.of(dealer).total == 21;

  bool get canBet =>
      _phase == BlackjackPhase.betting || _phase == BlackjackPhase.settled;

  /// Too poor for the smallest bet.
  bool get isBroke => canBet && chips < minBet;

  bool get _playing => _phase == BlackjackPhase.playing;

  bool get canHit => _playing;
  bool get canStand => _playing;
  bool get canDouble => _playing && _box.canDouble;
  bool get canSplit => _playing && _box.canSplit;

  int get insuranceCost => hands.isEmpty ? 0 : hands.first.bet ~/ 2;
  bool get canInsure =>
      _phase == BlackjackPhase.insurance &&
      insuranceCost > 0 &&
      chips >= insuranceCost;

  /// Chips won or lost in the settled round.
  int get net => _phase == BlackjackPhase.settled
      ? _box.net + (dealerHasBlackjack ? _insurance * 2 : -_insurance)
      : 0;

  /// Chips that came back to the player when the round was settled.
  int get returned => _phase == BlackjackPhase.settled
      ? _box.returned + (dealerHasBlackjack ? _insurance * 3 : 0)
      : 0;

  /// A new stake after losing everything.
  void rebuy() {
    if (isBroke) _box.chips = buyIn;
  }

  /// Takes the cards of the last round away.
  void clear() {
    if (_phase != BlackjackPhase.settled) return;
    _phase = BlackjackPhase.betting;
    _box.clear();
    dealer.clear();
    _insurance = 0;
  }

  /// Places [bet] and deals. Returns false when that is not possible.
  bool deal(int bet) {
    if (!canBet || bet < minBet || bet > maxBet || bet > chips) return false;
    _shoe.prepare(rules.decks);
    _round++;
    _lastBet = bet;
    _insurance = 0;
    dealer.clear();
    final first = _shoe.draw();
    dealer.add(_shoe.draw());
    _box.begin([first, _shoe.draw()], bet);
    dealer.add(_shoe.draw());
    if (dealer.first.rank == 14) {
      _phase = BlackjackPhase.insurance;
    } else {
      _peek();
    }
    return true;
  }

  /// Answers the offer of insurance.
  void insure(bool wanted) {
    if (_phase != BlackjackPhase.insurance) return;
    if (wanted && canInsure) {
      _insurance = insuranceCost;
      _box.chips -= _insurance;
    }
    _peek();
  }

  void _peek() {
    if (dealerHasBlackjack || hands.first.isBlackjack) {
      _settle();
    } else {
      _phase = BlackjackPhase.playing;
    }
  }

  void hit() => _act(canHit, () => _box.hit(_shoe.draw));

  void stand() => _act(canStand, _box.stand);

  /// Twice the bet for exactly one more card.
  void doubleDown() => _act(canDouble, () => _box.doubleDown(_shoe.draw));

  /// Makes two hands out of a pair, the second with a bet of its own.
  void split() => _act(canSplit, () => _box.split(_shoe.draw));

  void _act(bool allowed, void Function() move) {
    if (!allowed) return;
    move();
    if (_box.isPlaying) return;
    if (hands.every((h) => h.value.isBust)) {
      _settle();
    } else {
      _phase = BlackjackPhase.dealer;
    }
  }

  /// The dealer's next move: one card, or settling the bets when done.
  void dealerStep() {
    if (_phase != BlackjackPhase.dealer) return;
    if (dealerDraws(dealer, rules)) {
      dealer.add(_shoe.draw());
    } else {
      _settle();
    }
  }

  void _settle() {
    _phase = BlackjackPhase.settled;
    _box.settle(dealer);
    if (dealerHasBlackjack) _box.chips += _insurance * 3;
  }

  /// Puts [cards] on top of a fresh shoe, the first one to be drawn first.
  void stackShoe(List<PlayingCard> cards) => _shoe.stack(rules.decks, cards);

  // Storage -----------------------------------------------------------------

  Map<String, Object?> toJson() => {
    'decks': rules.decks,
    'soft17': rules.hitsSoft17,
    'chips': chips,
    'phase': _phase.name,
    'round': _round,
    'active': active,
    'insurance': _insurance,
    'lastBet': _lastBet,
    'shoeDecks': _shoe.decks,
    'shoe': _shoe.cards,
    'dealer': [for (final c in dealer) c.id],
    'hands': [for (final h in hands) h.toJson()],
  };

  /// The table as [toJson] left it. Throws when [j] is no such table.
  factory Blackjack.fromJson(Map<String, Object?> j, {Random? random}) {
    final decks = j['decks']! as int;
    if (!BlackjackRules.deckChoices.contains(decks)) {
      throw const FormatException();
    }
    final game = Blackjack(
      rules: BlackjackRules(decks: decks, hitsSoft17: j['soft17']! as bool),
      chips: _amount(j['chips']),
      random: random,
    );
    game
      .._phase = BlackjackPhase.values.byName(j['phase']! as String)
      .._round = _amount(j['round'])
      .._insurance = _amount(j['insurance'])
      .._lastBet = _amount(j['lastBet'])
      ..dealer.addAll(_cardIds(j['dealer']).map(PlayingCard.fromId));
    game._box.active = _amount(j['active']);
    game._shoe
      ..decks = _amount(j['shoeDecks'])
      ..cards = _cardIds(j['shoe']);
    for (final h in j['hands']! as List) {
      game.hands.add(PlayerHand.fromJson((h as Map).cast()));
    }
    final underway = game._phase != BlackjackPhase.betting;
    if (underway &&
        (game.dealer.length < 2 ||
            game.active >= game.hands.length ||
            game.hands.any((h) => h.cards.length < 2))) {
      throw const FormatException();
    }
    return game;
  }
}
