import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';
import 'package:velvet_river/core/table_view.dart';
import 'package:velvet_river/game/table_host.dart';

PlayerInfo person(String id) =>
    PlayerInfo(id: id, name: 'Player $id', avatar: 'panda');

/// Round numbers, so that tests can say exactly when something happens.
const testPacing = Pacing(
  beforeFirstHand: Duration(seconds: 1),
  deal: Duration.zero,
  thinkMin: Duration(seconds: 1),
  thinkMax: Duration(seconds: 1),
  nextStreet: Duration(seconds: 1),
  runoutStreet: Duration(seconds: 2),
  afterFold: Duration(seconds: 3),
  afterShowdown: Duration(seconds: 5),
);

/// A [TableHost] on a virtual clock, with people `a`, `b`, `c`... in seats 0,
/// 1, 2...
class HostGame {
  HostGame(
    this._tester, {
    GameConfig config = const GameConfig(),
    int people = 3,
    int seed = 1,
    PlayerInfo Function(String id) describe = person,
  }) : host = TableHost(
         config,
         random: Random(seed),
         pacing: testPacing,
         clock: () => _tester.binding.clock.now().millisecondsSinceEpoch,
       ) {
    host.changes.listen(events.addAll);
    for (final id in 'abcdefghi'.split('').take(people)) {
      expect(
        host.addPlayer(describe(id)),
        isNonNegative,
        reason: 'no seat for $id',
      );
    }
  }

  final WidgetTester _tester;
  final TableHost host;

  /// Everything that has happened so far.
  final List<TableEvent> events = [];

  TableView get view => host.viewFor(null);
  SeatView? seat(String id) => host.viewFor(id).hero;
  int stack(String id) => seat(id)!.stack;

  /// Id of the player to act, or null.
  String? get turn => view.toAct < 0 ? null : idAt(view.toAct);
  String idAt(int seat) => view.seats[seat]!.player.id;
  String get button => idAt(view.button);
  String get smallBlind => idAt(view.smallBlindSeat);
  String get bigBlind => idAt(view.bigBlindSeat);

  bool get betting => view.phase == HandPhase.betting;
  int count(TableEventType type) => events.where((e) => e.type == type).length;

  /// All chips at the table, those in the pot included.
  int get chips {
    final v = view;
    final stacks = v.seats.nonNulls.fold(0, (sum, s) => sum + s.stack);
    return stacks + (v.phase == HandPhase.complete ? 0 : v.potTotal);
  }

  Future<void> wait(Duration duration) => _tester.pump(duration);
  Future<void> seconds(num seconds) =>
      wait(Duration(milliseconds: (seconds * 1000).round()));

  /// Starts the game and waits for the first deal.
  Future<void> deal() async {
    host.start();
    await seconds(1);
    expect(view.handNumber, 1);
  }

  /// Plays [action] for whoever's turn it is.
  void act(PlayerAction action) {
    final id = turn;
    expect(id, isNotNull, reason: 'it is nobody\'s turn');
    expect(host.act(id!, action), isTrue, reason: '$id: $action');
  }

  void checkOrCall() => act(
    host.viewFor(turn).legal!.canCheck ? PlayerAction.check : PlayerAction.call,
  );

  void allIn() {
    final legal = host.viewFor(turn).legal!;
    act(
      legal.canRaise ? PlayerAction.raise(legal.maxRaiseTo) : PlayerAction.call,
    );
  }

  /// Folds to the last player.
  void foldOut() {
    while (betting) {
      act(PlayerAction.fold);
    }
  }

  /// Checks and calls until the hand is over.
  Future<void> checkDown() async {
    while (view.phase != HandPhase.complete) {
      betting ? checkOrCall() : await seconds(2);
    }
  }

  /// Everybody goes all-in until the hand is over.
  Future<void> shoveDown() async {
    while (view.phase != HandPhase.complete) {
      betting ? allIn() : await seconds(2);
    }
  }

  Future<void> nextHand() async {
    final hand = view.handNumber;
    await seconds(5);
    expect(view.handNumber, hand + 1);
  }
}

/// A test on a virtual clock. The host is disposed at the end, and the test
/// fails if any timer is still running after that.
void hostTest(
  String description,
  Future<void> Function(
    HostGame Function({GameConfig config, int people, int seed}) create,
  )
  body,
) {
  testWidgets(description, (tester) async {
    final games = <HostGame>[];
    HostGame create({
      GameConfig config = const GameConfig(),
      int people = 3,
      int seed = 1,
    }) {
      final game = HostGame(tester, config: config, people: people, seed: seed);
      games.add(game);
      return game;
    }

    await body(create);
    for (final game in games) {
      game.host.dispose();
    }
  });
}
