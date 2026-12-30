import 'dart:math';

import '../table_view.dart';
import 'seal.dart';
import 'truce.dart';
import 'truce_config.dart';

enum TrucePhase {
  /// Everybody chooses, and may say something first.
  choosing,

  /// All cards are locked. The secrets behind them are on their way.
  opening,

  /// The cards of the round are on the table.
  revealed,
  over,
}

class TruceSeat {
  const TruceSeat({
    required this.player,
    this.connected = true,
    this.hasLeft = false,
    this.isLocked = false,
    this.hasOpened = false,
    this.said,
  });

  final PlayerInfo player;
  final bool connected;

  /// Gone for good.
  final bool hasLeft;
  final bool isLocked;
  final bool hasOpened;

  /// This round's message, if the viewer may read it.
  final String? said;

  Map<String, Object?> toJson() => {
    'id': player.id,
    'n': player.name,
    'av': player.avatar,
    if (!connected) 'dc': true,
    if (hasLeft) 'left': true,
    if (isLocked) 'lk': true,
    if (hasOpened) 'op': true,
    if (said != null) 'say': said,
  };
}

/// The match as one player may see it. Chips, pairs and the winner are worked
/// out from the rounds played, so a host cannot claim anything else.
class TruceView {
  TruceView({
    required this.match,
    required this.config,
    required this.phase,
    required this.turn,
    required this.seats,
    required this.hero,
    required this.history,
    this.locks = const [],
    this.openings = const [],
    this.endedEarly = false,
    this.leftMs = 0,
    this.pausedMs,
  });

  static const maxMessage = 80;

  static final _unprintable = RegExp(
    r'[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u2028-\u202E\u2060-\u206F\uFEFF]',
  );

  /// A message that is safe to show, or null when nothing is left of it.
  static String? cleanMessage(Object? value) {
    if (value is! String) return null;
    // Cut first, so that a huge message costs nothing.
    final text = value
        .substring(0, min(value.length, 4 * maxMessage))
        .replaceAll(_unprintable, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final short = String.fromCharCodes(text.runes.take(maxMessage)).trim();
    return short.isEmpty ? null : short;
  }

  /// Random name of this match. Part of every lock.
  final String match;
  final TruceConfig config;
  final TrucePhase phase;

  /// Counts the choices asked for, including rounds that were dealt again.
  final int turn;
  final List<TruceSeat> seats;

  /// The viewer's index in [seats], or -1.
  final int hero;

  /// The rounds whose cards are on the table.
  final List<TruceRound> history;

  /// By seat, while [TrucePhase.opening].
  final List<TruceLock?> locks;

  /// By seat, for the last round in [history].
  final List<TruceOpening?> openings;

  /// Over because too few players were left.
  final bool endedEarly;

  /// Time to choose, zero without a clock.
  final int leftMs;

  /// Time left for somebody to come back. Null unless the match is paused.
  final int? pausedMs;

  bool get isOver => phase == TrucePhase.over;
  bool get isPaused => pausedMs != null;
  bool get _between =>
      phase == TrucePhase.choosing || phase == TrucePhase.opening;

  /// Counted from one.
  int get round => history.length + (_between ? 1 : 0);

  List<int> get active => [
    for (final (i, s) in seats.indexed)
      if (!s.hasLeft) i,
  ];

  /// Who meets whom in this [round].
  late final Pairing pairing = _between
      ? pairUp(active, history)
      : history.lastOrNull?.pairing ?? const Pairing([]);

  int? get opponent => hero < 0 ? null : pairing.opponentOf(hero);
  bool get isResting => hero >= 0 && pairing.rest == hero;
  TruceSeat? get me => hero < 0 ? null : seats[hero];

  int chips(int seat) => chipsOf(seat, history);

  /// Most chips among those who stayed. More than one for a draw.
  List<int> get winners {
    if (!isOver) return const [];
    // Leaving when everything is decided changes nothing.
    final running = endedEarly || history.isEmpty
        ? active
        : history.last.pairing.seats;
    final most = running.fold(0, (m, s) => max(m, chips(s)));
    return [
      for (final s in running)
        if (chips(s) == most) s,
    ];
  }

  Map<String, Object?> toJson() => {
    'id': match,
    'cfg': config.toJson(),
    'ph': phase.name,
    'q': turn,
    's': [for (final s in seats) s.toJson()],
    'me': hero,
    'h': [for (final r in history) r.toJson()],
    if (locks.isNotEmpty) 'l': [for (final l in locks) l?.toJson()],
    if (openings.isNotEmpty) 'o': [for (final o in openings) o?.toJson()],
    if (endedEarly) 'early': true,
    if (leftMs > 0) 't': leftMs,
    if (isPaused) 'pause': pausedMs,
  };

  /// Throws if [j] is malformed. [cleanName] and [cleanAvatar] make what others
  /// typed safe to show.
  factory TruceView.fromJson(
    Map<String, Object?> j, {
    required String Function(Object?) cleanName,
    required String Function(Object?) cleanAvatar,
  }) {
    final seats = [
      for (final s in (j['s']! as List).cast<Map>())
        TruceSeat(
          player: PlayerInfo(
            id: s['id'] as String,
            name: cleanName(s['n']),
            avatar: cleanAvatar(s['av']),
          ),
          connected: s['dc'] != true,
          hasLeft: s['left'] == true,
          isLocked: s['lk'] == true,
          hasOpened: s['op'] == true,
          said: cleanMessage(s['say']),
        ),
    ];
    List<T?> bySeat<T>(Object? list, T Function(Object?) read) => [
      for (final v in list as List? ?? const []) v == null ? null : read(v),
    ];
    final view = TruceView(
      match: j['id']! as String,
      config: TruceConfig.fromJson((j['cfg']! as Map).cast()),
      phase: TrucePhase.values.byName(j['ph']! as String),
      turn: j['q']! as int,
      seats: seats,
      hero: j['me']! as int,
      history: [
        for (final r in j['h']! as List)
          TruceRound.fromJson((r as Map).cast(), seats.length, cleanMessage),
      ],
      locks: bySeat(j['l'], TruceLock.fromJson),
      openings: bySeat(j['o'], TruceOpening.fromJson),
      endedEarly: j['early'] == true,
      leftMs: j['t'] as int? ?? 0,
      pausedMs: j['pause'] as int?,
    );
    bool fits(List<Object?> list) =>
        list.isEmpty || list.length == seats.length;
    if (seats.length < 2 ||
        seats.length > TruceConfig.councilMax ||
        view.hero < -1 ||
        view.hero >= seats.length ||
        !fits(view.locks) ||
        !fits(view.openings) ||
        (view._between && view.active.length < 2) ||
        (view.phase == TrucePhase.revealed && view.history.isEmpty)) {
      throw const FormatException();
    }
    return view;
  }
}
