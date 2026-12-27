import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/app/services.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_view.dart';
import 'package:velvet_river/game/local_session.dart';
import 'package:velvet_river/services/store.dart';
import 'package:velvet_river/ui/table/table_controller.dart';
import 'package:velvet_river/ui/table/table_game.dart';
import 'package:velvet_river/ui/table/table_screen.dart';

import 'app_harness.dart';
import 'host_game.dart';

/// The table screen of player `a`, in a game whose other players the test
/// plays through [game].
class TableHarness {
  TableHarness._(this.tester, this.game, this.session, this.services);

  static Future<TableHarness> open(
    WidgetTester tester, {
    GameConfig config = const GameConfig(turnSeconds: 0),
    int people = 3,
    int seed = 1,
    PlayerInfo Function(String id) describe = person,
    Store? store,
    void Function(AppServices services)? prepare,
    bool isMultiplayer = false,
  }) async {
    final game = HostGame(
      tester,
      config: config,
      people: people,
      seed: seed,
      describe: describe,
    );
    final session = LocalSession(
      game.host,
      'a',
      isMultiplayer: isMultiplayer,
      roomCode: isMultiplayer ? 'K7QPX2' : '',
    );
    final services = await pumpApp(
      tester,
      store: store,
      prepare: prepare,
      screen: TableScreen(TableGame(open: () => session)),
    );
    return TableHarness._(tester, game, session, services);
  }

  final WidgetTester tester;
  final HostGame game;
  final LocalSession session;
  final AppServices services;

  static final fold = find.byKey(const Key('action-fold'));
  static final call = find.byKey(const Key('action-call'));
  static final raise = find.byKey(const Key('action-raise'));
  static final confirmRaise = find.byKey(const Key('action-confirm-raise'));
  static final confirmAllIn = find.byKey(const Key('action-confirm-all-in'));

  bool get heroTurn => game.turn == 'a';

  /// The others check or call until it is the hero's turn or the hand is over.
  Future<void> toHero() async {
    while (!heroTurn && game.view.phase != HandPhase.complete) {
      game.betting ? game.checkOrCall() : await game.seconds(1);
    }
    await ready();
  }

  /// Waits until taps count for the current turn. The table ignores those that
  /// come right after a turn begins.
  Future<void> ready() async {
    await tester.pump(TableController.tapGuard);
    await settleFrames(tester);
  }

  Future<void> close() => closeApp(tester);
}
