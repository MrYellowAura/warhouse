import '../core/bots/bot_profile.dart';
import '../core/room_rules.dart';
import '../core/table_view.dart';
import '../game/game_session.dart';

/// Multiplayer as the UI sees it: a host opens a [HostedRoom], guests join it
/// and get a [JoinedRoom], and both end up with a [GameSession]: the one that
/// belongs to the game in [LobbyState.config].

class LobbyPlayer {
  const LobbyPlayer({
    required this.info,
    this.isHost = false,
    this.connected = true,
  });

  final PlayerInfo info;
  final bool isHost;
  final bool connected;
}

/// What everybody in the waiting room sees.
class LobbyState {
  const LobbyState({
    required this.roomName,
    required this.roomCode,
    required this.config,
    required this.players,
    this.started = false,
  });

  final String roomName;

  /// Code for joining over the internet, or empty for a Wi-Fi only room.
  final String roomCode;
  final RoomRules config;
  final List<LobbyPlayer> players;
  final bool started;

  GameKind get game => config.game;

  bool get isFull => players.length >= config.maxSeats;
}

/// A game found on the local network.
class LanGame {
  const LanGame({
    required this.game,
    required this.roomName,
    required this.hostName,
    required this.address,
    required this.port,
    required this.players,
    required this.maxSeats,
    required this.started,
  });

  final GameKind game;
  final String roomName;
  final String hostName;
  final String address;
  final int port;
  final int players;
  final int maxSeats;
  final bool started;

  bool get isFull => players >= maxSeats;
}

/// A multiplayer problem with a [message] that can be shown as it is.
class RoomException implements Exception {
  const RoomException(this.message);
  final String message;

  @override
  String toString() => message;
}

enum OnlineState {
  /// Internet play was not requested for this room.
  off,
  connecting,

  /// Friends can join with the room code.
  ready,

  /// See [HostedRoom.onlineProblem]. Retries by itself.
  failed,
}

/// The host's side of a waiting room.
abstract interface class HostedRoom {
  /// This device's player in [lobby].
  String get playerId;

  LobbyState get lobby;

  /// Fires on every change to [lobby], [online] or [lanAddresses].
  Stream<LobbyState> get changes;

  OnlineState get online;
  String get onlineProblem;

  /// `ip:port` addresses guests on the same Wi-Fi can type in. Empty when this
  /// platform cannot listen for connections (the web).
  List<String> get lanAddresses;

  void setConfig(RoomRules config);

  /// Does nothing when the room is full, the bot is already in, or the game is
  /// for people only.
  void addBot(BotProfile bot);

  /// Removes a guest or a bot.
  void remove(String playerId);

  /// Deals everybody in. Needs at least two players. The room stays open, so
  /// friends can still join a cash game in a free seat. The room closes when
  /// the returned session is left.
  ///
  /// Once the game is over this can be called again for a rematch with
  /// everybody still in the room. Do not leave the old session first. Guests
  /// keep their session and see its view start over.
  GameSession startGame();

  Future<void> close();
}

/// A guest's side of a waiting room.
abstract interface class JoinedRoom {
  /// This device's player in [lobby].
  String get playerId;

  LobbyState get lobby;
  Stream<LobbyState> get changes;

  /// Completes when the host starts (at once if the game is already running).
  /// Never completes if the room closes first.
  Future<GameSession> get gameStarted;

  /// Completes with the reason when the room is closed, the host removes this
  /// player, or the connection is lost for good before the game starts.
  Future<String> get closed;

  Future<void> leave();
}
