import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/cards.dart';
import '../core/hand_evaluator.dart';
import 'store.dart';

/// Lifetime results on this device.
class Stats extends ChangeNotifier {
  Stats(this._store) {
    final j = _store.read(_key);
    handsPlayed = j.integer('hands');
    handsWon = min(j.integer('won'), handsPlayed);
    biggestPot = j.integer('pot');
    gamesPlayed = j.integer('games');
    tournamentsPlayed = j.integer('tournaments');
    tournamentsWon = min(j.integer('titles'), tournamentsPlayed);
    blackjackRounds = j.integer('bjRounds');
    blackjackWins = min(j.integer('bjWins'), blackjackRounds);
    blackjacks = min(j.integer('bjNaturals'), blackjackRounds);
    biggestBlackjackWin = j.integer('bjBest');
    duelsPlayed = j.integer('duels');
    duelsWon = min(j.integer('duelsWon'), duelsPlayed);
    trucesPlayed = j.integer('truces');
    trucesWon = min(j.integer('trucesWon'), trucesPlayed);
    cardsShared = j.integer('shared');
    cardsBetrayed = j.integer('betrayed');
    final cards = j
        .items<int>('best')
        .where((id) => id >= 0 && id < 52)
        .map(PlayingCard.fromId)
        .toSet()
        .toList();
    if (cards.length == 5) bestHand = HandEvaluator.evaluate(cards);
  }

  static const _key = 'stats';
  final Store _store;

  int handsPlayed = 0;
  int handsWon = 0;

  /// Most chips won in one hand.
  int biggestPot = 0;

  int gamesPlayed = 0;
  int tournamentsPlayed = 0;
  int tournamentsWon = 0;

  /// Best five cards ever held to the end of a hand.
  HandRank? bestHand;

  int blackjackRounds = 0;

  /// Rounds that ended with more chips than they began.
  int blackjackWins = 0;

  /// Twenty-one in the first two cards.
  int blackjacks = 0;
  int biggestBlackjackWin = 0;

  /// Blackjack against another person.
  int duelsPlayed = 0;
  int duelsWon = 0;

  /// Matches of The Truce, and the cards played in them.
  int trucesPlayed = 0;
  int trucesWon = 0;
  int cardsShared = 0;
  int cardsBetrayed = 0;

  bool get isEmpty =>
      handsPlayed == 0 &&
      gamesPlayed == 0 &&
      blackjackRounds == 0 &&
      duelsPlayed == 0 &&
      trucesPlayed == 0;

  /// Share of hands won, from 0 to 1.
  double get winRate => handsPlayed == 0 ? 0 : handsWon / handsPlayed;

  /// Records a finished hand. [cards] are the player's hole cards and the
  /// board if they stayed in, otherwise empty.
  void recordHand({required int won, List<PlayingCard> cards = const []}) {
    handsPlayed++;
    if (won > 0) handsWon++;
    biggestPot = max(biggestPot, won);
    if (cards.length >= 5) {
      final rank = HandEvaluator.evaluate(cards);
      if (bestHand == null || rank.score > bestHand!.score) bestHand = rank;
    }
    _changed();
  }

  void recordGame({required bool tournament}) {
    gamesPlayed++;
    if (tournament) tournamentsPlayed++;
    _changed();
  }

  void recordTournamentWin() {
    tournamentsWon++;
    _changed();
  }

  /// Records a finished round of blackjack that changed the chips by [net].
  void recordBlackjack({required int net, required bool natural}) {
    blackjackRounds++;
    if (net > 0) blackjackWins++;
    if (natural) blackjacks++;
    biggestBlackjackWin = max(biggestBlackjackWin, net);
    _changed();
  }

  void recordDuel({required bool won}) {
    duelsPlayed++;
    if (won) duelsWon++;
    _changed();
  }

  /// Records a finished match of The Truce.
  void recordTruce({
    required bool won,
    required int shared,
    required int betrayed,
  }) {
    trucesPlayed++;
    if (won) trucesWon++;
    cardsShared += shared;
    cardsBetrayed += betrayed;
    _changed();
  }

  void reset() {
    trucesPlayed = trucesWon = cardsShared = cardsBetrayed = 0;
    duelsPlayed = duelsWon = 0;
    blackjackRounds = blackjackWins = blackjacks = biggestBlackjackWin = 0;
    handsPlayed = handsWon = biggestPot = 0;
    gamesPlayed = tournamentsPlayed = tournamentsWon = 0;
    bestHand = null;
    _changed();
  }

  void _changed() {
    notifyListeners();
    _store.write(_key, {
      'hands': handsPlayed,
      'won': handsWon,
      'pot': biggestPot,
      'games': gamesPlayed,
      'tournaments': tournamentsPlayed,
      'titles': tournamentsWon,
      'bjRounds': blackjackRounds,
      'bjWins': blackjackWins,
      'bjNaturals': blackjacks,
      'bjBest': biggestBlackjackWin,
      'duels': duelsPlayed,
      'duelsWon': duelsWon,
      'truces': trucesPlayed,
      'trucesWon': trucesWon,
      'shared': cardsShared,
      'betrayed': cardsBetrayed,
      'best': [for (final c in bestHand?.best ?? const <PlayingCard>[]) c.id],
    });
  }
}
