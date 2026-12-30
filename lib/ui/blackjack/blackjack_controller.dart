import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/blackjack/blackjack.dart';
import '../../services/audio.dart';
import '../../services/blackjack_store.dart';
import '../../services/haptics.dart';
import '../../services/stats.dart';

/// Connects a [Blackjack] table to its screen: pacing, sounds and storage.
///
/// The rules move on at once. What the player sees follows in small steps, and
/// [busy] keeps the controls away until it has caught up.
class BlackjackController extends ChangeNotifier {
  BlackjackController({
    required this._store,
    required this._audio,
    required this._haptics,
    required this._stats,
  }) : table = _store.load() {
    _bet = _affordable(table.lastBet > 0 ? table.lastBet : 25);
    // The app was closed while the dealer was drawing.
    if (table.phase == BlackjackPhase.dealer) _playDealer();
  }

  /// Time between two cards.
  static const _step = 260;

  final BlackjackStore _store;
  final AudioService _audio;
  final Haptics _haptics;
  final Stats _stats;
  final Blackjack table;
  final Set<Timer> _timers = {};

  /// Multiplies animation lengths. Zero turns animations off.
  double motion = 1;

  /// The round whose deal was seen from the start, and so is animated.
  int dealtRound = -1;

  /// Cards are on their way. The player has to wait.
  bool get busy => _busy;
  bool _busy = false;

  /// The bets are paid and everybody has seen the cards that decided it.
  bool get showsResult => table.phase == BlackjackPhase.settled && !_busy;

  /// The first four cards are still being dealt.
  bool get dealing => _dealing;
  bool _dealing = false;

  /// The dealer's second card has been turned over.
  bool get dealerOpen => table.dealerOpen && !_dealing;

  /// The player's chips as far as they have been paid out.
  int get chips => table.phase == BlackjackPhase.settled && _busy
      ? table.chips - table.returned
      : table.chips;

  /// The bet for the next round.
  int get bet => _bet;
  late int _bet;

  int _affordable(int bet) => bet > table.chips ? (table.chips ~/ 5) * 5 : bet;

  bool get canDeal =>
      !_busy && table.canBet && _bet >= Blackjack.minBet && _bet <= table.chips;

  bool canAdd(int chip) =>
      !_busy &&
      table.canBet &&
      _bet + chip <= table.chips &&
      _bet + chip <= Blackjack.maxBet;

  void addChip(int chip) {
    if (!canAdd(chip)) return;
    _bet += chip;
    _audio.play(Sfx.bet);
    _haptics.light();
    notifyListeners();
  }

  void clearBet() {
    if (_busy || !table.canBet) return;
    _bet = 0;
    notifyListeners();
  }

  void deal() {
    if (!canDeal || !table.deal(_bet)) return;
    _haptics.action();
    dealtRound = table.round;
    _busy = _dealing = true;
    for (var i = 0; i < 4; i++) {
      _after(_step * i, () => _audio.play(Sfx.deal));
    }
    _after(_step * 3 + 620, _catchUp);
    _changed();
  }

  void insure(bool wanted) => _act(
    table.phase == BlackjackPhase.insurance && (!wanted || table.canInsure),
    () => table.insure(wanted),
    wanted ? Sfx.bet : Sfx.check,
  );
  void hit() => _act(table.canHit, table.hit, Sfx.deal);
  void stand() => _act(table.canStand, table.stand, Sfx.check);
  void doubleDown() => _act(table.canDouble, table.doubleDown, Sfx.bet);
  void split() => _act(table.canSplit, table.split, Sfx.bet);

  void _act(bool allowed, VoidCallback move, Sfx sound) {
    if (_busy || !allowed) return;
    final cards = _cards;
    move();
    _haptics.action();
    _audio.play(sound);
    _busy = true;
    _after(_cards == cards ? 120 : 420, _catchUp);
    _changed();
  }

  int get _cards => table.hands.fold(0, (sum, h) => sum + h.cards.length);

  void _catchUp() {
    _dealing = false;
    switch (table.phase) {
      case BlackjackPhase.dealer:
        _playDealer();
      case BlackjackPhase.settled:
        _audio.play(Sfx.flip);
        _after(560, _finish);
      case _:
        _busy = false;
    }
    notifyListeners();
  }

  void _playDealer() {
    _busy = true;
    // First the hidden card is turned over, then the dealer draws.
    _audio.play(Sfx.flip);
    _after(620, _drawForDealer);
  }

  void _drawForDealer() {
    final cards = table.dealer.length;
    table.dealerStep();
    if (table.phase == BlackjackPhase.settled) {
      _finish();
    } else {
      if (table.dealer.length > cards) _audio.play(Sfx.deal);
      _after(620, _drawForDealer);
      _changed();
    }
  }

  void _finish() {
    _busy = false;
    final net = table.net;
    _stats.recordBlackjack(
      net: net,
      natural: table.hands.any((h) => h.isBlackjack),
    );
    if (net > 0) {
      _audio.play(Sfx.win);
      _haptics.win();
    } else {
      _audio.play(net < 0 ? Sfx.lose : Sfx.collect);
    }
    _bet = _affordable(table.lastBet);
    _changed();
  }

  void rebuy() {
    if (_busy || !table.isBroke) return;
    table
      ..clear()
      ..rebuy();
    _bet = 25;
    _audio.play(Sfx.collect);
    _changed();
  }

  /// Only between rounds.
  void setRules(BlackjackRules rules) {
    if (_busy || !table.canBet) return;
    table.rules = rules;
    _changed();
  }

  void _changed() {
    _store.save(table);
    notifyListeners();
  }

  void _after(int ms, VoidCallback action) {
    late final Timer timer;
    timer = Timer(Duration(milliseconds: (ms * motion).round()), () {
      _timers.remove(timer);
      action();
    });
    _timers.add(timer);
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }
}
