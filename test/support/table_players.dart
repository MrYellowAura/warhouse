import 'dart:async';

import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/table_view.dart';
import 'package:velvet_river/game/table_session.dart';

/// Plays for [session] whenever it is its turn: checks or calls, or with
/// [shove] goes all-in, which ends games quickly and with few messages. Buys in
/// again when broke, where the game allows it: a table on which only bots have
/// chips waits for a person.
StreamSubscription<TableUpdate> autoPlay(
  TableSession session, {
  bool shove = false,
}) {
  void play(TableView view) {
    if (view.config.rebuysEnabled && (view.hero?.busted ?? false)) {
      session.rebuy();
    }
    final legal = view.legal;
    if (legal == null || view.paused) return;
    session.act(
      shove && legal.canRaise
          ? PlayerAction.raise(legal.maxRaiseTo)
          : legal.canCheck
          ? PlayerAction.check
          : PlayerAction.call,
    );
  }

  final subscription = session.updates.listen((update) => play(update.view));
  scheduleMicrotask(() => play(session.view));
  return subscription;
}
