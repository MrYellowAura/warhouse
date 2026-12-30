import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/blackjack/blackjack.dart';
import '../../core/blackjack/duel.dart';
import '../../core/blackjack/duel_config.dart';
import '../../core/blackjack/duel_view.dart';
import '../../game/duel_host.dart';
import '../../game/duel_session.dart';
import '../../services/audio.dart';
import '../../services/haptics.dart';
import '../../services/stats.dart';
import '../table/emotes.dart';
import '../table/table_controller.dart' show TurnClock;

/// Connects a [DuelSession] to its screen: sounds, clocks, results, and the bet
/// that is being put together.
class DuelController extends ChangeNotifier {
  DuelController({
    required this.session,
    required this._audio,
    required this._haptics,
    required this._stats,
  }) : _view = session.view {
    _readClocks();
    _suggestBet();
    _updates = session.updates.listen(_onUpdate);
    _statuses = session.statusChanges.listen((_) {
      _waiting = false;
      notifyListeners();
    });
  }

  /// Time between two cards of the first deal.
  static const dealStep = 230;

  final DuelSession session;
  final AudioService _audio;
  final Haptics _haptics;
  final Stats _stats;
  late final StreamSubscription<void> _updates;
  late final StreamSubscription<void> _statuses;
  final Set<Timer> _timers = {};

  /// Multiplies animation lengths. Zero turns animations off.
  double motion = 1;

  /// The deal has to be over before the host turns the dealer's card.
  double get dealMotion => min(motion, 1);

  DuelView get view => _view;
  DuelView _view;

  /// The first six cards are still being dealt.
  bool get dealing => _dealing;
  bool _dealing = false;

  /// A decision is on its way to the host.
  bool _waiting = false;

  /// Clocks of both seats, null while there is nothing to decide.
  final List<TurnClock?> clocks = [null, null];

  /// Reactions by seat.
  final Map<int, Emote> emotes = {};

  /// The bet for the next deal.
  int get bet => _bet;
  int _bet = 0;
  int _lastBet = 0;

  bool get canBet =>
      _view.phase == DuelPhase.betting &&
      (_view.me?.isDeciding ?? false) &&
      !_waiting;

  bool get canPlay =>
      _view.phase == DuelPhase.playing &&
      (_view.me?.isDeciding ?? false) &&
      !_waiting &&
      !_dealing;

  bool get canDeal => canBet && _bet >= DuelConfig.minBet;

  /// The player's own hands with the rules for doubling and splitting.
  BlackjackBox? get box => _view.me?.box;

  bool canAdd(int chip) => canBet && _bet + chip <= _view.me!.chips;

  void addChip(int chip) {
    if (!canAdd(chip)) return;
    _bet += chip;
    _audio.play(Sfx.bet);
    _haptics.light();
    notifyListeners();
  }

  void clearBet() {
    if (!canBet) return;
    _bet = 0;
    notifyListeners();
  }

  void betEverything() {
    if (!canBet) return;
    _bet = _view.me!.chips;
    _audio.play(Sfx.allin);
    _haptics.light();
    notifyListeners();
  }

  void placeBet() {
    if (!canDeal) return;
    _lastBet = _bet;
    _send(Sfx.bet, () => session.bet(_bet));
  }

  void hit() => _move(canPlay, DuelMove.hit, Sfx.deal);
  void stand() => _move(canPlay, DuelMove.stand, Sfx.check);
  void doubleDown() =>
      _move(canPlay && box!.canDouble, DuelMove.double, Sfx.bet);
  void split() => _move(canPlay && box!.canSplit, DuelMove.split, Sfx.bet);

  void _move(bool allowed, DuelMove move, Sfx sound) {
    if (allowed) _send(sound, () => session.act(move));
  }

  void _send(Sfx sound, VoidCallback send) {
    _waiting = true;
    _audio.play(sound);
    _haptics.action();
    notifyListeners();
    // Last, because the host's own table answers at once.
    send();
  }

  void sendEmote(Emote emote) => session.sendEmote(emote.name);

  void _onUpdate(DuelUpdate update) {
    final before = _view;
    final now = _view = update.view;
    if (update.emotes.isEmpty) {
      _waiting = false;
      _readClocks();
    }
    update.emotes.forEach(_showEmote);
    if (before.phase != now.phase || before.round != now.round) {
      _newPhase(before, now);
    } else {
      _hearOther(before, now);
    }
    notifyListeners();
  }

  void _newPhase(DuelView before, DuelView now) {
    switch (now.phase) {
      case DuelPhase.betting:
        _suggestBet();
        _audio.play(Sfx.turn);
      case DuelPhase.playing || DuelPhase.dealer:
        if (before.phase == DuelPhase.betting) {
          _deal();
        } else if (now.phase == DuelPhase.dealer) {
          _after(500, () => _audio.play(Sfx.flip));
        }
      case DuelPhase.settled:
        final net = now.me?.net ?? 0;
        _audio.play(
          net > 0
              ? Sfx.win
              : net < 0
              ? Sfx.lose
              : Sfx.collect,
        );
        if (net > 0) _haptics.win();
        if (now.me case final me?) {
          _stats.recordBlackjack(
            net: net,
            natural: me.hands.any((h) => h.isBlackjack),
          );
        }
      case DuelPhase.over:
        if (now.hero < 0 || before.isOver) return;
        final won = now.winner == now.hero;
        _stats.recordDuel(won: won);
        _audio.play(won ? Sfx.win : Sfx.lose);
        if (won) _haptics.win();
    }
  }

  void _deal() {
    _dealing = true;
    final step = dealStep * dealMotion;
    for (var i = 0; i < 6; i++) {
      _after((step * i).round(), () => _audio.play(Sfx.deal));
    }
    _after((step * 5 + 400 * dealMotion).round(), () {
      _dealing = false;
      notifyListeners();
    });
  }

  /// What the opponent and the dealer do.
  void _hearOther(DuelView before, DuelView now) {
    int cards(DuelSeat s) => s.hands.fold(0, (sum, h) => sum + h.cards.length);
    if (now.phase == DuelPhase.betting) {
      if (now.far.isReady && !before.far.isReady) _audio.play(Sfx.bet);
    } else if (cards(now.far) > cards(before.far) ||
        now.dealer.length > before.dealer.length) {
      _audio.play(Sfx.deal);
    }
  }

  void _readClocks() {
    for (final (i, s) in _view.seats.indexed) {
      clocks[i] = s.isDeciding
          ? TurnClock(seat: i, leftMs: s.leftMs, totalMs: s.totalMs)
          : null;
    }
  }

  /// The last bet again, as far as the chips go.
  void _suggestBet() {
    final chips = _view.me?.chips ?? 0;
    final wanted = _view.round == 1 || _lastBet == 0 ? 100 : _lastBet;
    _bet = min(wanted, chips);
  }

  void _showEmote(DuelEmote e) {
    final emote = Emote.byName(e.id);
    if (emote == null) return;
    emotes[e.seat] = emote;
    _audio.play(Sfx.emote);
    _after(2800, () {
      if (emotes[e.seat] != emote) return;
      emotes.remove(e.seat);
      notifyListeners();
    });
  }

  void _after(int ms, VoidCallback action) {
    late final Timer timer;
    timer = Timer(Duration(milliseconds: ms), () {
      _timers.remove(timer);
      action();
    });
    _timers.add(timer);
  }

  @override
  void dispose() {
    _updates.cancel();
    _statuses.cancel();
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }
}
