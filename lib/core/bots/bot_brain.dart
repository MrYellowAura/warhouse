import 'dart:math';

import '../actions.dart';
import '../cards.dart';
import '../game_config.dart';
import '../hand_evaluator.dart';
import '../poker_table.dart';
import '../table_event.dart';
import '../table_view.dart';
import 'bot_profile.dart';
import 'opponent_reads.dart';
import 'preflop_strength.dart';

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Decides for one bot. It is given the same [TableView] a person in that seat
/// would get, so it cannot see anybody else's cards.
///
/// Before the flop it plays by hand ranking, position and price. After the flop
/// it estimates its winning chances by dealing out random endings, compares
/// them with the pot odds, and lets the [BotProfile] bend the decision. The most
/// skilled bots also adapt to how each opponent has been playing.
class BotBrain {
  BotBrain(this.profile, this._random)
    : _adapts = ((profile.skill - 0.7) / 0.3).clamp(0.0, 1.0);

  final BotProfile profile;
  final Random _random;

  /// How much it acts on its [_reads], from 0 to 1.
  final double _adapts;
  final OpponentReads _reads = OpponentReads();

  /// Lets the bot watch the game. [playerAt] maps a seat to a player id.
  void observe(List<TableEvent> events, String? Function(int seat) playerAt) {
    if (_adapts == 0) return;
    for (final e in events) {
      _reads.observe(e, playerAt);
    }
  }

  /// [view] must be the bot's own and it must be its turn.
  PlayerAction decide(TableView view) {
    final legal = view.legal!;
    final cards = view.hero!.cards!;
    final choice = view.board.isEmpty
        ? _preflop(view, legal, cards)
        : _postflop(view, legal, cards);
    // Never pay with a fold for what is free.
    if (choice.type == ActionType.fold && legal.canCheck) {
      return PlayerAction.check;
    }
    return choice;
  }

  bool _chance(double p) => _random.nextDouble() < p;

  /// A misjudgement in the range -1 to 1, scaled down by skill.
  double get _error =>
      (_random.nextDouble() - _random.nextDouble()) * (1 - profile.skill);

  // Before the flop -----------------------------------------------------------

  PlayerAction _preflop(
    TableView view,
    LegalActions legal,
    List<PlayingCard> cards,
  ) {
    final hero = view.hero!;
    final bb = view.bigBlind;
    final dealtIn = view.seats.nonNulls.where((s) => s.inHand).length;
    final strength =
        (PreflopStrength.percentile(cards[0], cards[1]) + _error * 0.25).clamp(
          0.0,
          1.0,
        );

    // Fewer opponents and a later seat both justify weaker hands.
    var cut = 0.24 + 0.76 * pow(profile.tightness, 0.7);
    cut = min(0.94, cut * _lerp(0.6, 1.1, (dealtIn - 2) / 7));
    cut -= (_position(view) - 0.5) * 0.16 * profile.skill;

    final raises = legal.currentBet / bb;
    final stackInBlinds = (hero.stack + hero.bet) / bb;

    // With few chips left, good players either commit or get out of the way.
    if (profile.skill > 0.5 && stackInBlinds <= 10 && legal.canRaise) {
      final shoveCut = (raises > 1 ? 0.78 : 0.62) * _lerp(0.6, 1, dealtIn / 9);
      if (strength > shoveCut) return _raise(view, legal, legal.maxRaiseTo);
      if (!legal.canCheck && legal.callAmount > bb) return PlayerAction.fold;
    }

    if (raises <= 1) {
      // Nobody has raised yet.
      final raiseCut = max(cut, _lerp(0.96, 0.62, profile.aggression));
      final steal = _position(view) > 0.7 && _chance(profile.bluff * 0.4);
      if (strength > raiseCut || (steal && strength > cut * 0.6)) {
        if (!_slowPlay(strength > 0.97)) {
          final limpers = view.seats.nonNulls
              .where((s) => s.holdsCards && s.lastAction == ActionType.call)
              .length;
          final size = _lerp(2.2, 3.2, _random.nextDouble()) + limpers;
          return _raise(view, legal, (bb * size).round());
        }
      }
      if (legal.canCheck) return PlayerAction.check;
      // Completing the small blind is cheap.
      final discount = legal.callAmount < bb ? 0.08 : 0.0;
      return strength > cut - discount ? _call(legal) : PlayerAction.fold;
    }

    // Facing a raise: the dearer it is, the better the hand has to be.
    final price = legal.callAmount / bb;
    final share = legal.callAmount / (hero.stack + hero.bet);
    final respect = _lerp(1, 0.35, profile.stickiness);
    var need = cut + (1 - cut) * respect * (0.30 + min(price, 20) / 40);
    need += (1 - need) * respect * share * 0.75;
    // Give less credit to somebody who plays everything, more to a rock.
    final raiser = view.seats.nonNulls.reduce((a, b) => b.bet > a.bet ? b : a);
    final loose =
        _reads[raiser.player.id].looseness - OpponentRead.typicalLooseness;
    need = (need - loose * 0.45 * _adapts).clamp(cut * 0.8, 0.99);
    if (hero.bet >= bb && price <= 2.5) need -= 0.12;

    final reraiseCut = max(
      need,
      _lerp(0.985, 0.90, profile.aggression) + min(raises, 24) / 24 * 0.05,
    );
    final bluffRaise =
        raises < 5 && strength > 0.45 && _chance(profile.bluff * 0.12);
    if ((strength > reraiseCut || bluffRaise) && legal.canRaise) {
      if (!_slowPlay(strength > 0.97)) {
        final to = legal.currentBet * _lerp(2.6, 3.4, _random.nextDouble());
        return _raise(view, legal, to.round());
      }
    }
    return strength > need ? _call(legal) : PlayerAction.fold;
  }

  /// 0 for the first to act on later streets, 1 for the button.
  double _position(TableView view) {
    final n = view.seats.length;
    final order = [
      for (var i = 1; i <= n; i++)
        if (view.seats[(view.button + i) % n]?.holdsCards ?? false)
          (view.button + i) % n,
    ];
    return order.length < 2
        ? 1
        : order.indexOf(view.heroSeat) / (order.length - 1);
  }

  // After the flop ------------------------------------------------------------

  PlayerAction _postflop(
    TableView view,
    LegalActions legal,
    List<PlayingCard> cards,
  ) {
    final hero = view.hero!;
    final rivals = [
      for (final s in view.seats.nonNulls)
        if (s.index != view.heroSeat && s.holdsCards) s,
    ];
    final opponents = rivals.length;
    final pot = view.potTotal;
    final river = view.street == Street.river;
    final betFraction = legal.callAmount / max(1, pot - legal.callAmount);

    final equity = (_equity(view, cards, rivals, betFraction) + _error * 0.22)
        .clamp(0.0, 1.0);
    // The same chances expressed as if there were a single opponent, so one
    // set of thresholds works for any number of players.
    final edge = pow(equity, 1 / opponents).toDouble();

    // Above zero against people who fold too much, below against callers.
    final folding =
        rivals.map((s) => _reads[s.player.id].folding).reduce(min) -
        OpponentRead.typicalFolding;
    final timid = folding * _adapts;

    if (legal.canCheck) {
      if (!legal.canRaise) return PlayerAction.check;
      final valueCut = _lerp(0.74, 0.57, profile.aggression);
      if (edge > valueCut + min(0, timid) * 0.15) {
        if (!river && _slowPlay(edge > 0.85)) return PlayerAction.check;
        // The better the hand, the bigger the bet, with some disguise. Callers
        // are charged more.
        final size =
            _lerp(0.4, 0.95, (edge - 0.5) * 2) +
            _jitter(0.18) -
            min(0, timid) * 0.8;
        return _betPot(view, legal, size);
      }
      final draw = !river && edge > 0.36 && edge < 0.55;
      final nerve = switch (opponents) {
        1 => 1.0,
        2 => 0.5,
        _ => 0.15,
      };
      final bluff =
          profile.bluff *
          nerve *
          (draw ? 1.3 : (river ? 0.7 : 0.9)) *
          (1 + timid * 3).clamp(0.0, 2.2);
      if (edge < 0.55 && _chance(bluff)) {
        return _betPot(view, legal, 0.55 + _jitter(0.2));
      }
      return PlayerAction.check;
    }

    final odds = legal.callAmount / (pot + legal.callAmount);
    if (legal.canRaise) {
      final wantsRaise = edge > _lerp(0.92, 0.76, profile.aggression);
      final bluffs =
          opponents == 1 &&
          edge < 0.4 &&
          legal.callAmount < hero.stack * 0.2 &&
          _chance(profile.bluff * 0.14);
      if ((wantsRaise && (river || !_slowPlay(edge > 0.9))) || bluffs) {
        return _betPot(view, legal, 0.75 + _jitter(0.25));
      }
    }

    // Draws can still win more later, a made hand on the river cannot.
    final implied = river ? 0.0 : 0.05 * profile.skill;
    final stubborn = _lerp(0.05, -0.16, profile.stickiness);
    final need = odds + stubborn * (1 - odds) - implied;
    // Weak players barely look at the price.
    final naive = _lerp(0.42, 0.14, profile.stickiness);
    if (equity < _lerp(naive, need, max(0.35, profile.skill))) {
      return PlayerAction.fold;
    }
    final commits = legal.callAmount > hero.stack * 0.45;
    if (commits && edge > 0.62 && legal.canRaise) {
      return _raise(view, legal, legal.maxRaiseTo);
    }
    return _call(legal);
  }

  /// Chance of winning at showdown, ties counted in part.
  ///
  /// Someone who bets usually holds something, so against a bet each opponent
  /// is dealt the better of several random hands.
  double _equity(
    TableView view,
    List<PlayingCard> cards,
    List<SeatView> rivals,
    double betFraction,
  ) {
    final opponents = rivals.length;
    final known = {...cards, ...view.board};
    final deck = [
      for (final c in PlayingCard.all)
        if (!known.contains(c)) c.id,
    ];
    final rounds = (120 + 360 * profile.skill) ~/ sqrt(opponents);
    // Extra hands to choose from, as a probability. Beginners ignore it.
    final caution = betFraction <= 0
        ? 0.25 * profile.skill
        : min(1.0, 0.45 + betFraction * 0.7) * profile.skill;
    final cautions = [
      for (final s in rivals) caution * _credit(_reads[s.player.id]),
    ];

    final mine = List<int>.filled(7, 0);
    final theirs = List<int>.filled(7, 0);
    for (var i = 0; i < view.board.length; i++) {
      mine[i] = theirs[i] = view.board[i].id;
    }
    mine[5] = cards[0].id;
    mine[6] = cards[1].id;

    final missing = 5 - view.board.length;
    var total = 0.0;
    for (var round = 0; round < rounds; round++) {
      var used = 0;
      int draw() {
        // Partial Fisher-Yates shuffle: only the cards needed are drawn.
        final j = used + _random.nextInt(deck.length - used);
        final id = deck[j];
        deck[j] = deck[used];
        deck[used] = id;
        used++;
        return id;
      }

      for (var i = 0; i < missing; i++) {
        mine[view.board.length + i] = theirs[view.board.length + i] = draw();
      }
      final own = HandEvaluator.scoreIds(mine);
      var ties = 0;
      var beaten = false;
      for (var o = 0; o < opponents && !beaten; o++) {
        theirs[5] = draw();
        theirs[6] = draw();
        var best = HandEvaluator.scoreIds(theirs);
        if (_random.nextDouble() < cautions[o]) {
          theirs[5] = draw();
          theirs[6] = draw();
          best = max(best, HandEvaluator.scoreIds(theirs));
        }
        if (best > own) beaten = true;
        if (best == own) ties++;
      }
      if (!beaten) total += 1 / (ties + 1);
    }
    return total / rounds;
  }

  /// How much an opponent's bets mean, 1 being typical: more from players who
  /// are tight and passive, less from loose and aggressive ones.
  double _credit(OpponentRead read) {
    final tight = OpponentRead.typicalLooseness - read.looseness;
    final passive = OpponentRead.typicalAggression - read.aggression;
    return max(0.2, 1 + (tight * 1.3 + passive * 1.1) * _adapts);
  }

  // Turning intentions into legal actions -------------------------------------

  double _jitter(double spread) => (_random.nextDouble() * 2 - 1) * spread;

  bool _slowPlay(bool strongEnough) =>
      strongEnough && _chance(profile.trickiness * 0.6);

  PlayerAction _call(LegalActions legal) =>
      legal.canCheck ? PlayerAction.check : PlayerAction.call;

  /// Timid players bet too little, which costs them on their good hands.
  PlayerAction _betPot(TableView view, LegalActions legal, double fraction) {
    final size = fraction * _lerp(0.45, 1.1, profile.aggression);
    return _raise(view, legal, legal.raiseToForPot(max(0.25, size)));
  }

  PlayerAction _raise(TableView view, LegalActions legal, int to) {
    if (!legal.canRaise) return _call(legal);
    final hero = view.hero!;
    // Round to chips a person would use.
    final unit = max(1, view.smallBlind);
    var target = (to / unit).round() * unit;
    // Leaving a sliver behind makes no sense.
    final committed = target - hero.bet;
    if (view.config.limit == BettingLimit.noLimit &&
        committed > hero.stack * 0.6) {
      target = legal.allInTo;
    }
    return PlayerAction.raise(target.clamp(legal.minRaiseTo, legal.maxRaiseTo));
  }
}
