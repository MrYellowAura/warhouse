import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/table_view.dart';
import '../../core/truce/enemies.dart';
import '../../core/truce/truce.dart';
import '../../core/truce/truce_config.dart';
import '../../core/truce/truce_view.dart';
import '../../game/truce_host.dart';
import '../../game/truce_session.dart';
import '../../services/audio.dart';
import '../../services/haptics.dart';
import '../../services/stats.dart';
import '../../services/truce_memory.dart';

/// How far the cards of a round have been turned.
enum Reveal { hidden, mine, theirs, done }

/// Connects a [TruceSession] to its screen: the slow reveal, sounds, clocks and
/// what is remembered afterwards.
class TruceController extends ChangeNotifier {
  TruceController({
    required this.session,
    required this._audio,
    required this._haptics,
    required this._stats,
    required this._memory,
    this.enemy,
  }) : _view = session.view {
    if (_view.phase == TrucePhase.revealed) _reveal = Reveal.done;
    _readClock();
    _updates = session.updates.listen(_onView);
    _statuses = session.statusChanges.listen((_) => notifyListeners());
  }

  /// A match against an enemy who is not named before the end.
  factory TruceController.alone({
    required TruceConfig config,
    required PlayerInfo me,
    required AudioService audio,
    required Haptics haptics,
    required Stats stats,
    required TruceMemory memory,
    Enemy? enemy,
  }) {
    final random = Random.secure();
    enemy ??= Enemy.values[random.nextInt(Enemy.values.length)];
    final host = TruceHost(config)
      ..addPlayer(me)
      ..addPlayer(
        const PlayerInfo(id: 'enemy', name: 'The stranger', avatar: 'stranger'),
      );
    final session = LocalTruceSession(host, me.id);
    TruceBot(host, 'enemy', enemy, reads: memory.reads, random: random);
    host.start();
    return TruceController(
      session: session,
      audio: audio,
      haptics: haptics,
      stats: stats,
      memory: memory,
      enemy: enemy,
    );
  }

  final TruceSession session;
  final AudioService _audio;
  final Haptics _haptics;
  final Stats _stats;
  final TruceMemory _memory;

  /// Null when playing against people. Not to be shown before the end.
  final Enemy? enemy;

  late final StreamSubscription<void> _updates;
  late final StreamSubscription<void> _statuses;
  final List<Timer> _steps = [];
  Timer? _tick;

  /// Multiplies animation lengths. Zero turns animations off.
  double motion = 1;

  TruceView get view => _view;
  TruceView _view;

  Reveal get reveal => _reveal;
  Reveal _reveal = Reveal.hidden;

  /// Seconds left to choose, or for somebody to come back. Null without a
  /// clock.
  int? get secondsLeft => _seconds;
  int? _seconds;

  /// The rounds the player has seen the cards of.
  List<TruceRound> get rounds =>
      _view.phase == TrucePhase.revealed && _reveal != Reveal.done
      ? _view.history.sublist(0, _view.history.length - 1)
      : _view.history;

  int chips(int seat) => chipsOf(seat, rounds);

  TruceRound? get _open =>
      _view.phase == TrucePhase.revealed ? _view.history.last : null;

  /// The card [seat] shows, null while it lies face down.
  TruceChoice? cardOf(int seat) {
    final shown = seat == _view.hero ? Reveal.mine : Reveal.theirs;
    return _reveal.index >= shown.index ? _open?.choices[seat] : null;
  }

  bool get canChoose =>
      _view.phase == TrucePhase.choosing &&
      _view.opponent != null &&
      session.chosen == null &&
      !_view.isPaused;

  bool get canSpeak => canChoose && _view.me?.said == null;

  void say(String text) {
    if (canSpeak) session.say(text);
  }

  void choose(TruceChoice choice) {
    if (!canChoose) return;
    _audio.play(Sfx.fold);
    _haptics.action();
    session.choose(choice);
    notifyListeners();
  }

  void goOn() => session.goOn();

  void _onView(TruceView now) {
    final before = _view;
    _view = now;
    if (before.match != now.match || before.turn != now.turn) {
      _stopSteps();
      _reveal = Reveal.hidden;
      _audio.play(Sfx.deal);
    }
    if (now.phase == TrucePhase.revealed &&
        (before.phase != TrucePhase.revealed || before.turn != now.turn)) {
      _begin(now);
    } else if (now.phase == TrucePhase.choosing) {
      _hearOther(before, now);
    }
    if (now.isOver && !(before.isOver && before.match == now.match)) {
      _finish(now);
    }
    _readClock();
    notifyListeners();
  }

  void _hearOther(TruceView before, TruceView now) {
    final other = now.opponent;
    if (other == null || before.turn != now.turn) return;
    final was = before.seats[other], isNow = now.seats[other];
    if (was.said == null && isNow.said != null) {
      _audio.play(Sfx.emote);
    } else if (!was.isLocked && isNow.isLocked) {
      _audio.play(Sfx.check);
    }
  }

  void _begin(TruceView now) {
    _learn(now);
    final round = now.history.last;
    final other = round.pairing.opponentOf(now.hero);
    if (other == null) {
      _after(1200, () => _show(Reveal.done, Sfx.collect));
      return;
    }
    // One heart, two cards.
    _after(150, () => _audio.play(Sfx.heart));
    _after(950, () => _audio.play(Sfx.heart));
    _after(1600, () => _show(Reveal.mine, Sfx.flip));
    _after(2200, () => _audio.play(Sfx.heart));
    _after(3000, () => _show(Reveal.theirs, Sfx.flip));
    _after(3700, () {
      final betrayed =
          round.choices[now.hero] == TruceChoice.betray ||
          round.choices[other] == TruceChoice.betray;
      if (round.pointsOf(now.hero) == 5) _haptics.win();
      _show(Reveal.done, betrayed ? Sfx.betray : Sfx.share);
    });
  }

  void _show(Reveal stage, Sfx sound) {
    _reveal = stage;
    _audio.play(sound);
    notifyListeners();
  }

  /// Something for the Old General to study.
  void _learn(TruceView now) {
    if (now.config.council || now.hero < 0) return;
    final other = 1 - now.hero;
    final mine = [for (final r in now.history) r.choices[now.hero]!];
    final theirs = [for (final r in now.history) r.choices[other]!];
    final last = mine.removeLast();
    theirs.removeLast();
    _memory
      ..reads.learn(mine, theirs, last)
      ..save();
  }

  void _finish(TruceView now) {
    _stopSteps();
    if (now.hero < 0) return;
    final won = now.winners.contains(now.hero);
    final mine = [for (final r in now.history) r.choices[now.hero]];
    _stats.recordTruce(
      won: won && now.winners.length == 1,
      shared: mine.where((c) => c == TruceChoice.share).length,
      betrayed: mine.where((c) => c == TruceChoice.betray).length,
    );
    _audio.play(won ? Sfx.win : Sfx.lose);
    if (won) _haptics.win();
  }

  void _readClock() {
    _tick?.cancel();
    final ms = _view.pausedMs ?? (_view.leftMs > 0 ? _view.leftMs : null);
    _seconds = ms == null || _view.isOver ? null : (ms / 1000).ceil();
    if (_seconds == null) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      final left = _seconds = _seconds! - 1;
      if (left <= 0) {
        timer.cancel();
        _seconds = 0;
        // Silence means peace.
        choose(TruceChoice.share);
      } else if (left <= 5 && canChoose) {
        _audio.play(Sfx.tick);
      }
      notifyListeners();
    });
  }

  void _after(int ms, VoidCallback action) => _steps.add(
    // The host does not wait longer for slower animations.
    Timer(Duration(milliseconds: (ms * min(motion, 1)).round()), action),
  );

  void _stopSteps() {
    for (final t in _steps) {
      t.cancel();
    }
    _steps.clear();
  }

  @override
  void dispose() {
    _updates.cancel();
    _statuses.cancel();
    _tick?.cancel();
    _stopSteps();
    super.dispose();
  }
}
