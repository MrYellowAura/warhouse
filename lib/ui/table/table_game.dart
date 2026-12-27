import '../../core/table_view.dart';
import '../../game/local_session.dart';
import '../../game/table_host.dart';
import '../../game/table_session.dart';
import '../../services/game_setup.dart';
import '../../services/saved_game.dart';

/// How the table screen gets its session, and the next one for another game.
class TableGame {
  const TableGame({
    required this.open,
    this.playAgain,
    this.isContinued = false,
  });

  /// A game against bots on this device, kept in [saved] while it lasts.
  factory TableGame.singlePlayer(
    GameSetup setup,
    PlayerInfo me, {
    SavedGame? saved,
  }) => TableGame._againstBots(setup, me, saved, null);

  /// Goes on with [host], which came out of [saved].
  factory TableGame.continued(TableHost host, PlayerInfo me, SavedGame saved) =>
      TableGame._againstBots(
        GameSetup(
          config: host.config,
          bots: [
            for (final p in host.players)
              if (p.isBot) p.id,
          ],
        ),
        me,
        saved,
        host,
      );

  factory TableGame._againstBots(
    GameSetup setup,
    PlayerInfo me,
    SavedGame? saved,
    TableHost? unfinished,
  ) {
    TableSession start(TableHost host) {
      if (saved != null) host.changes.listen((_) => saved.keep(host));
      final session = LocalSession(host, me.id);
      host.start();
      return session;
    }

    TableHost newGame() {
      final host = TableHost(setup.tableConfig)..addPlayer(me);
      // A different seating every time.
      for (final bot in setup.profiles..shuffle()) {
        host.addBot(bot);
      }
      return host;
    }

    return TableGame(
      open: () => start(unfinished ?? newGame()),
      playAgain: (finished) {
        finished.leave();
        return start(newGame());
      },
      isContinued: unfinished != null,
    );
  }

  final TableSession Function() open;

  /// Starts over after a game. Null for guests, who wait for the host.
  final TableSession Function(TableSession finished)? playAgain;

  /// What [open] returns was begun earlier.
  final bool isContinued;
}
