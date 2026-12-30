import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/actions.dart';
import '../../core/cards.dart';
import '../../core/game_config.dart';
import '../../core/hand_evaluator.dart';
import '../../core/poker_table.dart';
import '../../core/table_event.dart';
import '../../core/table_view.dart';
import '../../game/table_session.dart';
import '../../services/audio.dart';
import '../../services/haptics.dart';
import '../../services/stats.dart';
import 'emotes.dart';
import 'hand_log.dart';
import 'hole_cards.dart';

/// A place chips can fly from or to.
sealed class ChipSpot {
  const ChipSpot();
}

class SeatSpot extends ChipSpot {
  const SeatSpot(this.seat);
  final int seat;
}

class BetSpot extends ChipSpot {
  const BetSpot(this.seat);
  final int seat;
}

class PotSpot extends ChipSpot {
  const PotSpot();
}

/// Chips on their way across the table. Decoration only.
class ChipFlight {
  ChipFlight(this.id, this.amount, this.from, this.to);
  final int id;
  final int amount;
  final ChipSpot from;
  final ChipSpot to;
}

/// How far the end of a hand has been presented.
enum Payout {
  /// Hands are being shown.
  reveal,

  /// The winning cards stand out and the winner is named.
  highlight,

  /// The pot has gone to the winners.
  paid,
}

/// What to do automatically when the hero's turn comes.
enum PreAction { checkOrFold, checkOrCall, callAny }

/// Refuses taps for a moment after the buttons under the finger change, so the
/// second half of a double tap never lands on a button nobody had seen yet.
class TapGate {
  Timer? _timer;

  bool get isOpen => _timer == null;

  void shut(Duration time) {
    _timer?.cancel();
    _timer = Timer(time, () => _timer = null);
  }

  void dispose() => _timer?.cancel();
}

class ActiveEmote {
  const ActiveEmote(this.id, this.emote);
  final int id;
  final Emote emote;
}

/// Clock of the player to act.
class TurnClock {
  /// [elapsed] counts the milliseconds since now. Real time by default.
  TurnClock({
    required this.seat,
    required this._leftMs,
    required this.totalMs,
    bool paused = false,
    int Function()? elapsed,
  }) : running = totalMs > 0 && !paused {
    if (elapsed != null) {
      _elapsed = elapsed;
    } else {
      final since = Stopwatch()..start();
      _elapsed = () => since.elapsedMilliseconds;
    }
  }

  final int seat;

  /// Zero when there is no time limit.
  final int totalMs;
  final int _leftMs;
  late final int Function() _elapsed;

  /// False while the game is paused or when there is no time limit.
  final bool running;

  int get leftMs => running ? max(0, _leftMs - _elapsed()) : _leftMs;

  /// Share of the time that remains, from 1 to 0.
  double get fraction => totalMs == 0 ? 1 : (leftMs / totalMs).clamp(0.0, 1.0);
}

/// Connects a [TableSession] to the table screen.
///
/// What is on the screen always follows [view]. Events and the differences
/// between two views only start sounds and animations, so losing some of them
/// is harmless.
class TableController extends ChangeNotifier {
  TableController({
    required this.session,
    required this._audio,
    required this._haptics,
    required this._stats,
    this.motion = 1,
    bool isContinued = false,
  }) : _view = session.view {
    // It was counted when its first hand ended.
    _gameRecorded =
        isContinued &&
        (_view.handNumber > 1 || _view.phase == HandPhase.complete);
    _updates = session.updates.listen(_onUpdate);
    _statuses = session.statusChanges.listen((_) => notifyListeners());
    _finaleShown = _view.gameOver || heroPlace != null;
    _followTurn();
  }

  /// How long buttons that have just appeared ignore taps.
  static const tapGuard = Duration(milliseconds: 350);

  /// The same for choices in advance. Longer, because they appear under the
  /// finger that has just bet.
  static const preActionGuard = Duration(milliseconds: 600);

  /// If the host has not reacted to an action by then, let the player retry.
  static const _retryAfter = Duration(seconds: 4);

  final TableSession session;
  final AudioService _audio;
  final Haptics _haptics;
  final Stats _stats;

  /// Multiplies animation lengths. Zero turns animations off.
  double motion;

  final HandLog log = HandLog();
  late final StreamSubscription<TableUpdate> _updates;
  late final StreamSubscription<SessionStatus> _statuses;
  final Set<Timer> _timers = {};
  bool _disposed = false;

  TableView get view => _view;
  TableView _view;

  bool get isTournament => view.config.format == GameFormat.tournament;

  // Presentation ------------------------------------------------------------

  /// The hand whose deal was seen from the start, and so is animated.
  int dealtHand = -1;

  Payout payout = Payout.paid;

  final List<ChipFlight> flights = [];
  final Map<int, ActiveEmote> emotes = {};
  int _nextId = 0;

  TurnClock? clock;

  void flightDone(ChipFlight flight) {
    if (flights.remove(flight)) notifyListeners();
  }

  /// The cards that make the winning hand, without its kickers, or null while
  /// nothing stands out.
  Set<PlayingCard>? get winningCards {
    if (payout == Payout.reveal || view.phase != HandPhase.complete) {
      return null;
    }
    if (view.results.isEmpty || view.results.first.best.isEmpty) return null;
    // Players who split the pot each show their own cards.
    return {
      ...HandEvaluator.evaluate(view.results.first.best).made,
      for (final w in view.results.first.winners)
        if (view.seats[w.seat]?.cards case final cards?)
          ...HandEvaluator.evaluate([...cards, ...view.board]).made,
    };
  }

  /// Seats in the order they are dealt to.
  List<int> get dealOrder {
    final n = view.seats.length;
    return [
      for (var i = 1; i <= n; i++)
        if (view.seats[(view.button + i) % n]?.inHand ?? false)
          (view.button + i) % n,
    ];
  }

  /// The hero's cards are still in the air. Whatever would give them away has
  /// to wait.
  bool get dealing => _dealingHand == view.handNumber;
  int _dealingHand = -1;

  void _followDeal() {
    final turn = dealOrder.indexOf(view.heroSeat);
    if (dealtHand != view.handNumber || motion == 0 || turn < 0) return;
    final hand = _dealingHand = view.handNumber;
    final lastCard = dealStep * (turn + dealOrder.length);
    _after(lastCard + HoleCards.arrival * motion, () {
      if (_dealingHand != hand) return;
      _dealingHand = -1;
      notifyListeners();
    });
  }

  /// Time between two cards, so that a full table is not slower to deal.
  Duration get dealStep => _ms(min(90, 1100 ~/ max(1, dealOrder.length * 2)));

  // The hero ----------------------------------------------------------------

  PreAction? get preAction => _preAction;
  PreAction? _preAction;
  String _preActionFor = '';

  /// Names the current decision. Differs for every turn of a hand.
  String get turnKey =>
      '${view.handNumber}/${view.street.name}/${view.legal?.currentBet}';
  String _actedKey = '';
  String _seenKey = '';
  final TapGate _turnGate = TapGate();

  /// The hero's controls should be on the screen.
  bool get showsActions =>
      view.isHeroTurn &&
      !view.paused &&
      session.status == SessionStatus.connected &&
      turnKey != _actedKey;

  bool get canPreAct {
    final hero = view.hero;
    return hero != null &&
        hero.holdsCards &&
        !hero.allIn &&
        !hero.sittingOut &&
        !view.isHeroTurn &&
        !view.paused &&
        view.phase == HandPhase.betting;
  }

  /// Chips the hero would have to add if it were their turn now.
  int get toCall {
    final hero = view.hero;
    if (hero == null) return 0;
    final bet = view.seats.nonNulls.fold(0, (m, s) => max(m, s.bet));
    return min(max(0, bet - hero.bet), hero.stack);
  }

  /// Matching the bet would take the hero's last chip. That is never agreed to
  /// in advance.
  bool get callIsAllIn => toCall > 0 && toCall >= (view.hero?.stack ?? 0);

  /// Where the hero finished, once known.
  int? get heroPlace {
    final id = view.hero?.player.id;
    return view.standings.where((s) => s.player.id == id).firstOrNull?.place;
  }

  /// The game is over, or over for the hero, and that has sunk in.
  bool get showsFinale => _finaleShown && !_finaleDismissed;
  bool _finaleShown = false;
  bool _finalePending = false;
  bool _finaleDismissed = false;

  /// Back to the table to watch the others finish.
  void dismissFinale() {
    _finaleDismissed = true;
    notifyListeners();
  }

  void reopenFinale() {
    _finaleDismissed = false;
    notifyListeners();
  }

  /// Plays [action] unless the tap was meant for something else.
  void act(PlayerAction action) {
    if (!showsActions || !_turnGate.isOpen) return;
    _send(action);
  }

  void _send(PlayerAction action) {
    final key = _actedKey = turnKey;
    _haptics.action();
    session.act(action);
    _after(_retryAfter, () {
      if (_actedKey == key && turnKey == key && view.isHeroTurn) {
        _actedKey = '';
        notifyListeners();
      }
    });
    notifyListeners();
  }

  /// Chooses [value] for the coming turn, or takes the choice back with null.
  void choosePreAction(PreAction? value) {
    if (value != null && !_preActionGate.isOpen) return;
    _preAction = value;
    _preActionFor = _situation(value);
    _haptics.light();
    notifyListeners();
  }

  final TapGate _preActionGate = TapGate();
  String _preActionsFor = '';

  /// Drops a choice that no longer fits, and shields the choices from taps
  /// when they appear or change their meaning.
  void _followPreActions() {
    final offered = canPreAct ? _situation(PreAction.checkOrCall) : '';
    if (offered != _preActionsFor) {
      _preActionsFor = offered;
      if (offered.isNotEmpty) _preActionGate.shut(preActionGuard);
    }
    final chosen = _preAction;
    if (chosen == null) return;
    final outdated = _situation(chosen) != _preActionFor;
    if (outdated || (chosen != PreAction.checkOrFold && callIsAllIn)) {
      _preAction = null;
    }
  }

  /// What a pre-action was chosen for. When this changes it is dropped.
  String _situation(PreAction? action) => [
    view.handNumber,
    view.street.name,
    if (action == PreAction.checkOrCall) toCall,
  ].join('/');

  void sendEmote(Emote emote) => session.sendEmote(emote.name);

  // Updates -----------------------------------------------------------------

  void _onUpdate(TableUpdate update) {
    if (_disposed) return;
    final before = _view;
    final now = _view = update.view;

    // A rematch starts over with hand 1.
    if (before.gameOver && !now.gameOver) _startOver();
    final newHand = now.handNumber != before.handNumber;
    if (newHand) {
      dealtHand = now.phase == HandPhase.betting ? now.handNumber : -1;
      flights.clear();
      payout = Payout.paid;
      _followDeal();
    }
    _moveChips(before, now, newHand: newHand);
    if (now.phase == HandPhase.complete &&
        (newHand || before.phase != HandPhase.complete)) {
      _finishHand(now);
    }
    _checkFinale(now);
    for (final event in update.events) {
      _onEvent(event, before);
    }
    _followTurn();
    notifyListeners();
  }

  void _startOver() {
    log.clear();
    _finaleShown = _finaleDismissed = _finalePending = false;
    _actedKey = _seenKey = '';
    _gameRecorded = _winRecorded = false;
    _recordedHand = -1;
  }

  void _moveChips(TableView before, TableView now, {required bool newHand}) {
    for (final seat in now.seats.nonNulls) {
      final i = seat.index;
      final old = newHand ? 0 : before.seats[i]?.bet ?? 0;
      if (seat.bet > old) {
        _fly(seat.bet - old, SeatSpot(i), BetSpot(i));
      } else if (old > 0 && seat.bet == 0) {
        _fly(old, BetSpot(i), const PotSpot());
      }
    }
  }

  void _fly(int amount, ChipSpot from, ChipSpot to) {
    if (motion > 0) flights.add(ChipFlight(_nextId++, amount, from, to));
  }

  void _finishHand(TableView v) {
    final showdown = v.results.any((r) => r.description.isNotEmpty);
    payout = Payout.reveal;
    final hand = v.handNumber;
    void stage(int ms, Payout next, void Function() also) {
      _after(_ms(ms), () {
        if (view.handNumber != hand || view.phase != HandPhase.complete) return;
        payout = next;
        also();
        notifyListeners();
      });
    }

    stage(showdown ? 650 : 100, Payout.highlight, () {
      if ((view.hero?.won ?? 0) > 0) {
        _audio.play(Sfx.win);
        _haptics.win();
      }
    });
    stage(showdown ? 1700 : 550, Payout.paid, () {
      _audio.play(Sfx.collect);
      for (final result in view.results) {
        for (final w in result.winners) {
          _fly(w.amount, const PotSpot(), SeatSpot(w.seat));
        }
      }
    });
    _record(v);
  }

  bool _gameRecorded = false;
  bool _winRecorded = false;
  int _recordedHand = -1;

  void _record(TableView v) {
    final hero = v.hero;
    if (hero == null || !hero.inHand || _recordedHand == v.handNumber) return;
    _recordedHand = v.handNumber;
    if (!_gameRecorded) {
      _gameRecorded = true;
      _stats.recordGame(tournament: isTournament);
    }
    _stats.recordHand(
      won: hero.won,
      cards: hero.folded || hero.cards == null
          ? const []
          : [...hero.cards!, ...v.board],
    );
  }

  void _checkFinale(TableView v) {
    if (v.gameOver && isTournament && heroPlace == 1 && !_winRecorded) {
      _winRecorded = true;
      _stats.recordTournamentWin();
    }
    final over = v.gameOver || heroPlace != null;
    if (!over || _finaleShown || _finalePending) return;
    _finalePending = true;
    // Let the last hand play out first.
    final wait = v.phase == HandPhase.complete ? 3600 : 400;
    _after(_ms(wait), () {
      _finalePending = false;
      if (!view.gameOver && heroPlace == null) return;
      _finaleShown = true;
      notifyListeners();
    });
  }

  String _nameAt(int seat, TableView before) {
    if (seat < 0) return '';
    return (view.seats[seat] ?? before.seats[seat])?.player.name ?? 'Somebody';
  }

  void _onEvent(TableEvent e, TableView before) {
    log.add(
      e,
      name: _nameAt(e.seat, before),
      isHero: e.seat >= 0 && e.seat == view.heroSeat,
      boardCards: view.board.length,
    );
    switch (e.type) {
      case TableEventType.handStarted:
        final step = dealStep;
        for (var i = 0; i < dealOrder.length * 2; i++) {
          _after(step * i, () => _audio.play(Sfx.deal));
        }
      case TableEventType.streetDealt:
        for (var i = 0; i < e.cards.length; i++) {
          _after(_ms(130 * i), () => _audio.play(Sfx.flip));
        }
      case TableEventType.cardsRevealed:
        _audio.play(Sfx.flip);
      case TableEventType.fold:
        _audio.play(Sfx.fold);
      case TableEventType.check:
        _audio.play(Sfx.check);
      case TableEventType.call || TableEventType.bet || TableEventType.raise:
        _audio.play(e.allIn ? Sfx.allin : Sfx.bet);
      case TableEventType.playerJoined:
        _audio.play(Sfx.join);
      case TableEventType.playerLeft:
        _audio.play(Sfx.leave);
      case TableEventType.playerBusted when e.seat == view.heroSeat:
        _audio.play(Sfx.lose);
      case TableEventType.emote:
        _showEmote(e);
      case _:
    }
  }

  void _showEmote(TableEvent e) {
    final emote = Emote.byName(e.text);
    if (emote == null || e.seat < 0) return;
    final active = ActiveEmote(_nextId++, emote);
    emotes[e.seat] = active;
    _audio.play(Sfx.emote);
    _after(const Duration(milliseconds: 2800), () {
      if (emotes[e.seat] == active) {
        emotes.remove(e.seat);
        notifyListeners();
      }
    });
  }

  // Turns -------------------------------------------------------------------

  Timer? _tick;

  void _followTurn() {
    clock = view.toAct < 0
        ? null
        : TurnClock(
            seat: view.toAct,
            leftMs: view.turnMillisLeft,
            totalMs: view.turnMillisTotal,
            paused: view.paused,
          );
    _scheduleTicks();
    _followPreActions();
    if (!view.isHeroTurn) {
      _seenKey = '';
      return;
    }
    if (_seenKey == turnKey) return;
    _seenKey = turnKey;
    _turnGate.shut(tapGuard);
    if (_preAction case final chosen?) {
      _preAction = null;
      // Long enough to see the turn arrive, short enough not to feel slow.
      final key = turnKey;
      _after(const Duration(milliseconds: 250), () {
        if (showsActions && turnKey == key) _send(_resolve(chosen));
      });
      return;
    }
    _audio.play(Sfx.turn);
    _haptics.yourTurn();
  }

  PlayerAction _resolve(PreAction chosen) {
    if (view.legal!.canCheck) return PlayerAction.check;
    return chosen == PreAction.checkOrFold
        ? PlayerAction.fold
        : PlayerAction.call;
  }

  /// Ticks through the hero's last five seconds.
  void _scheduleTicks() {
    _tick?.cancel();
    _tick = null;
    final clock = this.clock;
    if (!view.isHeroTurn || view.paused || clock == null) return;
    if (clock.totalMs == 0) return;
    void next() {
      final left = clock.leftMs;
      if (left <= 0) return;
      final wait = left > 5000 ? left - 5000 : left % 1000;
      _tick = Timer(Duration(milliseconds: max(wait, 30)), () {
        if (turnKey != _actedKey) _audio.play(Sfx.tick);
        next();
      });
    }

    next();
  }

  // Timers ------------------------------------------------------------------

  Duration _ms(int ms) => Duration(milliseconds: (ms * motion).round());

  void _after(Duration delay, void Function() action) {
    if (delay == Duration.zero) return action();
    late final Timer timer;
    timer = Timer(delay, () {
      _timers.remove(timer);
      if (!_disposed) action();
    });
    _timers.add(timer);
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    _turnGate.dispose();
    _preActionGate.dispose();
    for (final t in _timers) {
      t.cancel();
    }
    _updates.cancel();
    _statuses.cancel();
    super.dispose();
  }
}
