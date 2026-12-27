import '../core/actions.dart';
import '../core/table_event.dart';
import '../core/table_view.dart';

/// A new picture of the table together with what led to it.
class TableUpdate {
  const TableUpdate(this.view, this.events);
  final TableView view;
  final List<TableEvent> events;
}

enum SessionStatus {
  connected,

  /// Link lost, trying to get back to the host. Input is ignored.
  reconnecting,

  /// Over for good. See [TableSession.endReason].
  ended,
}

/// One player's connection to a game, whatever is behind it. This is the only
/// thing the table screen talks to.
abstract interface class TableSession {
  TableView get view;

  /// Broadcast stream of changes. Read [view] for the current state first.
  Stream<TableUpdate> get updates;

  SessionStatus get status;
  Stream<SessionStatus> get statusChanges;

  /// Why the session [SessionStatus.ended], in plain words.
  String get endReason;

  /// This device runs the game, so it can pause and remove players.
  bool get isHost;

  bool get isMultiplayer;

  /// Room code to share with friends, or empty.
  String get roomCode;

  /// Sends the player's choice. Ignored if it is no longer their turn.
  void act(PlayerAction action);

  /// Buys a new starting stack after going broke, if the game allows it.
  void rebuy();

  /// Skips hands until switched off again.
  void setSittingOut(bool value);

  void sendEmote(String id);

  /// Host only.
  void setPaused(bool value);

  /// Host only: removes the player or bot in [seat].
  void kick(int seat);

  /// Leaves the game and releases everything. When the host leaves, the game
  /// ends for everybody.
  Future<void> leave();
}
