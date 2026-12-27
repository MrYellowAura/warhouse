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

  bool get isEmpty => handsPlayed == 0 && gamesPlayed == 0;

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

  void reset() {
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
      'best': [for (final c in bestHand?.best ?? const <PlayingCard>[]) c.id],
    });
  }
}
