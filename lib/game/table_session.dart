import '../core/actions.dart';
import '../core/table_event.dart';
import '../core/table_view.dart';
import 'game_session.dart';

export 'game_session.dart';

/// A new picture of the table together with what led to it.
class TableUpdate {
  const TableUpdate(this.view, this.events);
  final TableView view;
  final List<TableEvent> events;
}

/// One player's connection to a poker table, whatever is behind it. This is the
/// only thing the table screen talks to.
abstract interface class TableSession implements GameSession {
  TableView get view;

  /// Broadcast stream of changes. Read [view] for the current state first.
  Stream<TableUpdate> get updates;

  /// Sends the player's choice. Ignored if it is no longer their turn.
  void act(PlayerAction action);

  /// Buys a new starting stack after going broke, if the game allows it.
  void rebuy();

  /// Skips hands until switched off again.
  void setSittingOut(bool value);

  /// Host only.
  void setPaused(bool value);

  /// Host only: removes the player or bot in [seat].
  void kick(int seat);
}
