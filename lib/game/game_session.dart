enum SessionStatus {
  connected,

  /// Link lost, trying to get back to the host. Input is ignored.
  reconnecting,

  /// Over for good. See [GameSession.endReason].
  ended,
}

/// One player's connection to a game, whatever game it is and wherever it
/// runs. Every game adds its own view and moves.
abstract interface class GameSession {
  SessionStatus get status;
  Stream<SessionStatus> get statusChanges;

  /// Why the session [SessionStatus.ended], in plain words.
  String get endReason;

  /// This device runs the game.
  bool get isHost;

  bool get isMultiplayer;

  /// Room code to share with friends, or empty.
  String get roomCode;

  void sendEmote(String id);

  /// Leaves the game and releases everything. When the host leaves, the game
  /// ends for everybody.
  Future<void> leave();
}
