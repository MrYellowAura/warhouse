import 'dart:async';

import '../core/table_view.dart';

/// A running game as the room around it sees it: people come and go, and
/// everybody gets a view of their own after every change.
abstract interface class GameHost {
  bool get gameOver;

  /// Whether a new player could take a seat now.
  bool get hasRoom;

  /// Returns the seat index, or -1 when there is no room.
  int addPlayer(PlayerInfo info);
  void removePlayer(String id);
  void setConnected(String id, bool value);

  void start();

  /// Calls [onChange] after every change with what happened, ready to be sent.
  StreamSubscription<void> watch(void Function(List<Object?> events) onChange);

  /// What the player [id] may see, ready to be sent.
  Map<String, Object?> viewJsonFor(String id);

  void dispose();
}
