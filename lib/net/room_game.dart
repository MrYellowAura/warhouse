import 'dart:async';

import '../core/actions.dart';
import '../core/blackjack/duel.dart';
import '../core/blackjack/duel_config.dart';
import '../core/blackjack/duel_view.dart';
import '../core/bots/bot_profile.dart';
import '../core/game_config.dart';
import '../core/room_rules.dart';
import '../core/table_event.dart';
import '../core/table_view.dart';
import '../core/truce/seal.dart';
import '../core/truce/truce_config.dart';
import '../core/truce/truce_view.dart';
import '../game/duel_host.dart';
import '../game/duel_session.dart';
import '../game/game_host.dart';
import '../game/local_session.dart';
import '../game/table_host.dart';
import '../game/table_session.dart';
import '../game/truce_host.dart';
import '../game/truce_session.dart';
import 'protocol.dart';

/// How a room takes what a guest sent.
enum Heard {
  /// Makes no sense at all.
  nonsense,

  understood,

  /// A genuine move, which does not count towards the flood limit.
  move,
}

/// What a room has to know about one kind of game. A new multiplayer game
/// needs one of these, its rules in [RoomRules], and its screens in
/// `lib/ui/games.dart`.
abstract class RoomGame {
  const RoomGame();

  static RoomGame of(GameKind kind) => switch (kind) {
    GameKind.poker => const _PokerRoom(),
    GameKind.blackjack => const _DuelRoom(),
    GameKind.truce => const _TruceRoom(),
  };

  /// Whether bots can fill seats.
  bool get allowsBots => false;

  /// How long a seat in a running game is kept for a guest who lost the
  /// connection.
  Duration get grace => const Duration(seconds: 90);

  /// [rules] with at least [seats] seats, if the game can have so many.
  RoomRules withSeats(RoomRules rules, int seats) => rules;

  /// Why [rules] keep somebody out of a running game, or null. [wasHere] is
  /// true for somebody who gave up their seat in it.
  String? lateArrival(RoomRules rules, {required bool wasHere}) => null;

  /// [pacing] overrides the speed in the rules. For tests.
  GameHost create(RoomRules rules, List<BotProfile> bots, {Pacing? pacing});

  /// The host's own session at [host], created here.
  GameSession sit(
    GameHost host,
    String playerId, {
    required String roomCode,
    required Future<void> Function() onLeave,
    required void Function(String playerId) onKick,
  });

  /// Handles the message [m] from the guest [id]. [host] is null as long as
  /// nothing is running.
  Heard hear(GameHost? host, String id, Map<String, Object?> m);

  /// A guest's session, beginning with the `table` message [first].
  RemoteSession connect(RemoteLink link, Map<String, Object?> first);

  static final _emote = RegExp(r'^\w{1,16}$');

  /// The reaction in [m], or null when it is none.
  static String? emoteOf(Map<String, Object?> m) => switch (m['id']) {
    final String id when _emote.hasMatch(id) => id,
    _ => null,
  };
}

/// What a guest's session needs from the connection.
abstract interface class RemoteLink {
  String get roomCode;
  void send(String kind, [Map<String, Object?> body]);
  Future<void> leave();
}

/// A guest's end of a game that runs on the host's device.
abstract class RemoteSession implements GameSession {
  RemoteSession(this.link);

  final RemoteLink link;
  SessionStatus _status = SessionStatus.connected;
  String _endReason = '';
  final _statuses = StreamController<SessionStatus>.broadcast();

  /// Takes in a `table` message. Throws when it is malformed.
  void receive(Map<String, Object?> message);

  void setStatus(SessionStatus status) {
    if (_status == status || _status == SessionStatus.ended) return;
    _status = status;
    _statuses.add(status);
  }

  void end(String reason) {
    _endReason = reason;
    setStatus(SessionStatus.ended);
    _statuses.close();
  }

  @override
  SessionStatus get status => _status;

  @override
  Stream<SessionStatus> get statusChanges => _statuses.stream;

  @override
  String get endReason => _endReason;

  @override
  bool get isHost => false;

  @override
  bool get isMultiplayer => true;

  @override
  String get roomCode => link.roomCode;

  @override
  void sendEmote(String id) => link.send('emote', {'id': id});

  @override
  Future<void> leave() => link.leave();
}

// Poker ---------------------------------------------------------------------

class _PokerRoom extends RoomGame {
  const _PokerRoom();

  @override
  bool get allowsBots => true;

  @override
  RoomRules withSeats(RoomRules rules, int seats) =>
      (rules as GameConfig).copyWith(maxSeats: seats);

  @override
  String? lateArrival(RoomRules rules, {required bool wasHere}) {
    final config = rules as GameConfig;
    if (config.format == GameFormat.tournament) {
      return 'This tournament has already started.';
    }
    // Otherwise leaving and coming back would be a free rebuy.
    if (!config.rebuysEnabled && wasHere) {
      return 'You already left this game, and it has no rebuys.';
    }
    return null;
  }

  @override
  GameHost create(RoomRules rules, List<BotProfile> bots, {Pacing? pacing}) =>
      _PokerHost(rules as GameConfig, bots, pacing: pacing);

  @override
  GameSession sit(
    GameHost host,
    String playerId, {
    required String roomCode,
    required Future<void> Function() onLeave,
    required void Function(String playerId) onKick,
  }) => LocalSession(
    host as TableHost,
    playerId,
    isMultiplayer: true,
    roomCode: roomCode,
    onLeave: onLeave,
    onKick: onKick,
  );

  @override
  Heard hear(GameHost? host, String id, Map<String, Object?> m) {
    final table = host as TableHost?;
    switch (m['k']) {
      case 'act':
        final action = PlayerAction.tryParse(m['a']);
        final seq = m['q'];
        if (action == null || seq is! int) return Heard.nonsense;
        if (table?.act(id, action, seq: seq) ?? false) return Heard.move;
      case 'rebuy':
        table?.rebuy(id);
      case 'away':
        table?.setSittingOut(id, m['v'] == true);
      case 'emote':
        final emote = RoomGame.emoteOf(m);
        if (emote == null) return Heard.nonsense;
        table?.emote(id, emote);
      default:
        return Heard.nonsense;
    }
    return Heard.understood;
  }

  @override
  RemoteSession connect(RemoteLink link, Map<String, Object?> first) =>
      _RemoteTable(link, _RemoteTable._read(first).view);
}

/// Seats the bots last, after everybody in the room.
class _PokerHost extends TableHost {
  _PokerHost(super.config, this._bots, {super.pacing});
  final List<BotProfile> _bots;

  @override
  void start() {
    if (!started) _bots.forEach(addBot);
    super.start();
  }
}

class _RemoteTable extends RemoteSession implements TableSession {
  _RemoteTable(super.link, this._view);

  TableView _view;
  final _updates = StreamController<TableUpdate>.broadcast();

  static TableUpdate _read(Map<String, Object?> m) => TableUpdate(
    TableView.fromJson(m['view']! as Map<String, Object?>),
    [for (final e in m['ev']! as List) ?TableEvent.tryParse(e)],
  );

  @override
  void receive(Map<String, Object?> message) {
    final update = _read(message);
    if (_updates.isClosed) return;
    _view = update.view;
    _updates.add(update);
  }

  @override
  void end(String reason) {
    super.end(reason);
    _updates.close();
  }

  @override
  TableView get view => _view;

  @override
  Stream<TableUpdate> get updates => _updates.stream;

  @override
  void act(PlayerAction action) =>
      link.send('act', {'q': _view.seq, 'a': action.toJson()});

  @override
  void rebuy() => link.send('rebuy');

  @override
  void setSittingOut(bool value) => link.send('away', {'v': value});

  @override
  void setPaused(bool value) {}

  @override
  void kick(int seat) {}
}

// Blackjack -----------------------------------------------------------------

class _DuelRoom extends RoomGame {
  const _DuelRoom();

  @override
  GameHost create(RoomRules rules, List<BotProfile> bots, {Pacing? pacing}) =>
      DuelHost(rules as DuelConfig, pace: pacing == Pacing.instant ? 0 : 1);

  @override
  GameSession sit(
    GameHost host,
    String playerId, {
    required String roomCode,
    required Future<void> Function() onLeave,
    required void Function(String playerId) onKick,
  }) => LocalDuelSession(
    host as DuelHost,
    playerId,
    roomCode: roomCode,
    onLeave: onLeave,
  );

  @override
  Heard hear(GameHost? host, String id, Map<String, Object?> m) {
    final duel = host as DuelHost?;
    final turn = m['q'];
    switch (m['k']) {
      case 'bet':
        final amount = m['n'];
        if (amount is! int || turn is! int) return Heard.nonsense;
        if (duel?.bet(id, amount, turn: turn) ?? false) return Heard.move;
      case 'move':
        final move = DuelMove.values.asNameMap()[m['m']];
        if (move == null || turn is! int) return Heard.nonsense;
        if (duel?.act(id, move, turn: turn) ?? false) return Heard.move;
      case 'emote':
        final emote = RoomGame.emoteOf(m);
        if (emote == null) return Heard.nonsense;
        duel?.emote(id, emote);
      default:
        return Heard.nonsense;
    }
    return Heard.understood;
  }

  @override
  RemoteSession connect(RemoteLink link, Map<String, Object?> first) =>
      _RemoteDuel(link, _RemoteDuel._read(first).view);
}

class _RemoteDuel extends RemoteSession implements DuelSession {
  _RemoteDuel(super.link, this._view);

  DuelView _view;
  final _updates = StreamController<DuelUpdate>.broadcast();

  static DuelUpdate _read(Map<String, Object?> m) =>
      DuelUpdate(DuelView.fromJson(m['view']! as Map<String, Object?>), [
        for (final e in (m['ev']! as List).cast<Map>())
          (seat: e['s'] as int, id: e['id'] as String),
      ]);

  @override
  void receive(Map<String, Object?> message) {
    final update = _read(message);
    if (_updates.isClosed) return;
    _view = update.view;
    _updates.add(update);
  }

  @override
  void end(String reason) {
    super.end(reason);
    _updates.close();
  }

  @override
  DuelView get view => _view;

  @override
  Stream<DuelUpdate> get updates => _updates.stream;

  int get _turn => _view.me?.turn ?? -1;

  @override
  void bet(int amount) => link.send('bet', {'q': _turn, 'n': amount});

  @override
  void act(DuelMove move) => link.send('move', {'q': _turn, 'm': move.name});
}

// The Truce -----------------------------------------------------------------

class _TruceRoom extends RoomGame {
  const _TruceRoom();

  @override
  Duration get grace => TruceHost.grace;

  @override
  RoomRules withSeats(RoomRules rules, int seats) => seats > rules.maxSeats
      ? (rules as TruceConfig).copyWith(council: true)
      : rules;

  @override
  String lateArrival(RoomRules rules, {required bool wasHere}) =>
      'This match has already started.';

  @override
  GameHost create(RoomRules rules, List<BotProfile> bots, {Pacing? pacing}) =>
      TruceHost(rules as TruceConfig, pace: pacing == Pacing.instant ? 0 : 1);

  @override
  GameSession sit(
    GameHost host,
    String playerId, {
    required String roomCode,
    required Future<void> Function() onLeave,
    required void Function(String playerId) onKick,
  }) => LocalTruceSession(
    host as TruceHost,
    playerId,
    isMultiplayer: true,
    roomCode: roomCode,
    onLeave: onLeave,
  );

  @override
  Heard hear(GameHost? host, String id, Map<String, Object?> m) {
    final truce = host as TruceHost?;
    final turn = m['q'];
    if (turn is! int) return Heard.nonsense;
    final bool? done;
    try {
      done = switch (m['k']) {
        'say' => truce?.say(id, m['t']! as String, turn: turn),
        'lock' => truce?.lock(id, TruceLock.fromJson(m['l']), turn: turn),
        'open' => truce?.open(id, TruceOpening.fromJson(m['o']), turn: turn),
        _ => throw const FormatException(),
      };
    } catch (_) {
      return Heard.nonsense;
    }
    return done ?? false ? Heard.move : Heard.understood;
  }

  @override
  RemoteSession connect(RemoteLink link, Map<String, Object?> first) =>
      _RemoteTruce(link, _RemoteTruce._read(first));
}

class _RemoteTruce extends RemoteSession
    with TrucePlayer
    implements TruceSession {
  _RemoteTruce(super.link, TruceView view) {
    take(view);
  }

  static TruceView _read(Map<String, Object?> m) => TruceView.fromJson(
    m['view']! as Map<String, Object?>,
    cleanName: (n) => Protocol.cleanText(n, Protocol.maxNameLength, 'Player'),
    cleanAvatar: Protocol.cleanAvatar,
  );

  @override
  void receive(Map<String, Object?> message) => take(_read(message));

  @override
  void setStatus(SessionStatus status) {
    final back =
        this.status == SessionStatus.reconnecting &&
        status == SessionStatus.connected;
    super.setStatus(status);
    if (back) resend();
  }

  @override
  void end(String reason) {
    super.end(reason);
    closeUpdates();
  }

  @override
  void sendMessage(String text, int turn) =>
      link.send('say', {'q': turn, 't': text});

  @override
  void sendLock(TruceLock lock, int turn) =>
      link.send('lock', {'q': turn, 'l': lock.toJson()});

  @override
  void sendOpening(TruceOpening opening, int turn) =>
      link.send('open', {'q': turn, 'o': opening.toJson()});

  @override
  void sendEmote(String id) {}

  @override
  void goOn() {}
}
