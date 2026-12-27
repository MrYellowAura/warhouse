import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/actions.dart';
import 'package:velvet_river/core/game_config.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';
import 'package:velvet_river/ui/table/table_controller.dart';

import '../support/app_harness.dart';
import '../support/table_harness.dart';

/// What the hero's controls send. Three players with 2,000 chips, blinds 10
/// and 20, hero `a` on the button and so first to act.
void main() {
  /// One size for each arrangement of the bar.
  const arrangements = {
    'phone upright': Size(390, 844),
    'phone sideways': Size(640, 360),
    'large screen': Size(1440, 900),
  };

  void testBar(
    String description,
    Future<void> Function(WidgetTester tester, TableHarness table) body, {
    GameConfig config = const GameConfig(turnSeconds: 0),
    Map<String, Size> sizes = arrangements,
    void Function(TableHarness table)? prepare,
  }) {
    for (final MapEntry(key: name, value: size) in sizes.entries) {
      testWidgets('$description, $name', (tester) async {
        useShape(tester, size);
        // This seed gives the hero the button.
        final table = await TableHarness.open(tester, config: config, seed: 5);
        prepare?.call(table);
        await table.game.deal();
        expect(table.game.button, 'a');
        expect(table.game.turn, 'a');
        await table.ready();
        await body(tester, table);
        await table.close();
      });
    }
  }

  /// What the hero has done, blinds aside.
  List<(TableEventType, int)> heroActions(TableHarness table) => [
    for (final e in table.game.events)
      if (e.seat == 0 &&
          const {
            TableEventType.fold,
            TableEventType.check,
            TableEventType.call,
            TableEventType.bet,
            TableEventType.raise,
          }.contains(e.type))
        (e.type, table.game.view.seats[0]!.bet),
  ];

  /// Opens the size controls where they are not always visible.
  Future<void> openSizes(WidgetTester tester) async {
    if (find.bySemanticsLabel('Bigger bet').evaluate().isEmpty) {
      await tester.tap(TableHarness.raise);
      await settleFrames(tester);
    }
  }

  Finder sender() => TableHarness.confirmRaise.evaluate().isNotEmpty
      ? TableHarness.confirmRaise
      : TableHarness.raise;

  testBar('fold', (tester, table) async {
    await tester.tap(TableHarness.fold);
    await settleFrames(tester);
    expect(heroActions(table), [(TableEventType.fold, 0)]);
    expect(TableHarness.fold, findsNothing);
  });

  testBar('call', (tester, table) async {
    await tester.tap(TableHarness.call);
    await settleFrames(tester);
    expect(heroActions(table), [(TableEventType.call, 20)]);
    expect(table.game.stack('a'), 1980);
  });

  testBar('sizes follow the pot', (tester, table) async {
    await openSizes(tester);
    // 30 in the pot and 20 to call: a pot-sized raise calls, which makes it
    // 50, and raises by those 50.
    for (final (label, amount) in [
      ('Minimum', '40'),
      ('Half the pot', '45'),
      ('The size of the pot', '70'),
      ('All-in', '2,000'),
    ]) {
      await tester.tap(find.bySemanticsLabel('$label, $amount'));
      await settleFrames(tester);
      expect(
        find.bySemanticsLabel(RegExp('^(Raise to|All-in) $amount\$')),
        findsOneWidget,
        reason: label,
      );
    }
    await tester.tap(find.bySemanticsLabel('The size of the pot, 70'));
    await settleFrames(tester);
    await tester.tap(sender());
    await settleFrames(tester);
    expect(heroActions(table), [(TableEventType.raise, 70)]);
  });

  testBar('the step buttons stop at the limits', (tester, table) async {
    await openSizes(tester);
    await tester.tap(find.bySemanticsLabel('Bigger bet'));
    await settleFrames(tester);
    await tester.tap(find.bySemanticsLabel('Smaller bet'));
    await settleFrames(tester);
    await tester.tap(find.bySemanticsLabel('Smaller bet'));
    await settleFrames(tester);
    await tester.tap(sender());
    await settleFrames(tester);
    expect(heroActions(table), [(TableEventType.raise, 40)]);
  });

  testBar('all-in asks first', (tester, table) async {
    await openSizes(tester);
    await tester.tap(find.bySemanticsLabel('All-in, 2,000'));
    await settleFrames(tester);
    await tester.tap(sender());
    await settleFrames(tester);
    expect(heroActions(table), isEmpty);
    expect(find.text('Put all 2,000 chips in?'), findsOneWidget);
    await tester.tap(TableHarness.confirmAllIn);
    await settleFrames(tester);
    expect(heroActions(table), [(TableEventType.raise, 2000)]);
  });

  testBar('all-in does not ask when that is switched off', (
    tester,
    table,
  ) async {
    await openSizes(tester);
    await tester.tap(find.bySemanticsLabel('All-in, 2,000'));
    await settleFrames(tester);
    await tester.tap(sender());
    await settleFrames(tester);
    expect(heroActions(table), [(TableEventType.raise, 2000)]);
  }, prepare: (table) => table.services.settings.confirmAllIn = false);

  testBar('fixed limit has one size', (tester, table) async {
    expect(find.bySemanticsLabel('Bigger bet'), findsNothing);
    await tester.tap(TableHarness.raise);
    await settleFrames(tester);
    expect(heroActions(table), [(TableEventType.raise, 40)]);
  }, config: const GameConfig(turnSeconds: 0, limit: BettingLimit.fixedLimit));

  group('a second tap in the same place does nothing', () {
    /// Taps twice at human speed, in the upper part of [button], where the
    /// choices in advance appear as soon as the hero has acted.
    Future<void> doubleTap(
      WidgetTester tester,
      TableHarness table,
      Finder button,
    ) async {
      final at = tester.getRect(button).topCenter + const Offset(0, 12);
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.tapAt(at);
      await settleFrames(tester);
    }

    Future<void> expectStillAsked(WidgetTester tester, TableHarness t) async {
      expect(heroActions(t), hasLength(1));
      expect(find.byIcon(Icons.check_box_rounded), findsNothing);
      final stack = t.game.stack('a');
      t.game.allIn();
      await settleFrames(tester);
      if (t.game.turn != 'a') t.game.act(PlayerAction.fold);
      await t.ready();
      expect(t.game.turn, 'a', reason: 'the hero decides about the all-in');
      expect(t.game.stack('a'), stack);
      expect(TableHarness.fold, findsOneWidget);
    }

    testBar('call', (tester, table) async {
      await doubleTap(tester, table, TableHarness.call);
      await expectStillAsked(tester, table);
    });

    testBar('raise', (tester, table) async {
      await openSizes(tester);
      await doubleTap(tester, table, sender());
      await expectStillAsked(tester, table);
    });

    testBar('raise, when that opens the sizes', (tester, table) async {
      await doubleTap(tester, table, TableHarness.raise);
      expect(heroActions(table), isEmpty);
      expect(TableHarness.confirmRaise, findsOneWidget);
    }, sizes: {...arrangements}..remove('large screen'));

    testBar('all-in, when that asks', (tester, table) async {
      await openSizes(tester);
      await tester.tap(find.bySemanticsLabel('All-in, 2,000'));
      await settleFrames(tester);
      await doubleTap(tester, table, sender());
      expect(heroActions(table), isEmpty);
      expect(TableHarness.confirmAllIn, findsOneWidget);
    });

    testBar('fold', (tester, table) async {
      await doubleTap(tester, table, TableHarness.fold);
      expect(heroActions(table), hasLength(1));
      expect(table.game.seat('a')!.sittingOut, isFalse);
    });
  });

  testBar('a tap meant for something else is ignored', (tester, table) async {
    await tester.tap(TableHarness.call);
    await settleFrames(tester);
    table.game
      ..checkOrCall()
      ..act(const PlayerAction.raise(60));
    await tester.pump();
    // The call button has only just appeared under the finger.
    expect(table.game.turn, 'a');
    await tester.tap(TableHarness.call);
    await settleFrames(tester);
    expect(heroActions(table), hasLength(1));
    await table.ready();
    await tester.tap(TableHarness.call);
    await settleFrames(tester);
    expect(heroActions(table), hasLength(2));
  });

  group('choices in advance', () {
    /// The hero calls, and the others are still to act.
    Future<void> callAndWait(WidgetTester tester, TableHarness table) async {
      await tester.tap(TableHarness.call);
      await settleFrames(tester);
      expect(table.game.turn, 'b');
      await tester.pump(TableController.preActionGuard);
    }

    Finder choice(String label) =>
        find.bySemanticsLabel('When it is my turn: $label');

    testBar('check / fold gives up against a raise', (tester, table) async {
      await callAndWait(tester, table);
      await tester.tap(choice('Check / fold'));
      await settleFrames(tester);
      table.game
        ..act(const PlayerAction.raise(60))
        ..act(PlayerAction.fold);
      await settleFrames(tester);
      expect(heroActions(table).last.$1, TableEventType.fold);
    });

    testBar('check is dropped when somebody bets', (tester, table) async {
      await callAndWait(tester, table);
      await tester.tap(choice('Check'));
      await settleFrames(tester);
      table.game
        ..act(const PlayerAction.raise(60))
        ..act(PlayerAction.fold);
      await settleFrames(tester);
      expect(table.game.turn, 'a');
      expect(heroActions(table), hasLength(1));
      expect(TableHarness.fold, findsOneWidget);
    });

    testBar('call any calls', (tester, table) async {
      await callAndWait(tester, table);
      await tester.tap(choice('Call any'));
      await settleFrames(tester);
      table.game
        ..act(const PlayerAction.raise(60))
        ..act(PlayerAction.fold);
      await settleFrames(tester);
      expect(heroActions(table), hasLength(2));
      expect(heroActions(table).last.$1, TableEventType.call);
    });

    testBar('a second tap takes it back', (tester, table) async {
      await callAndWait(tester, table);
      await tester.tap(choice('Call any'));
      await settleFrames(tester);
      await tester.tap(choice('Call any'));
      await settleFrames(tester);
      table.game
        ..act(const PlayerAction.raise(60))
        ..act(PlayerAction.fold);
      await settleFrames(tester);
      expect(heroActions(table), hasLength(1));
    });

    testBar('it does not carry over to the next hand', (tester, table) async {
      await callAndWait(tester, table);
      await tester.tap(choice('Check / fold'));
      await settleFrames(tester);
      table.game.foldOut();
      await table.game.seconds(3);
      await settleFrames(tester);
      expect(table.game.view.handNumber, 2);
      final before = heroActions(table).length;
      while (table.game.turn != 'a') {
        table.game.checkOrCall();
      }
      await settleFrames(tester);
      expect(heroActions(table), hasLength(before));
      expect(table.game.turn, 'a');
    });
  });

  group('keyboard', () {
    const desktop = {'large screen': Size(1440, 900)};

    void testKeys(
      String description,
      List<LogicalKeyboardKey> keys,
      (TableEventType, int)? expected,
    ) => testBar(description, (tester, table) async {
      for (final key in keys) {
        await tester.sendKeyEvent(key);
        await settleFrames(tester);
      }
      expect(heroActions(table), [?expected]);
    }, sizes: desktop);

    const k = LogicalKeyboardKey.new;
    testKeys('F folds', [LogicalKeyboardKey.keyF], (TableEventType.fold, 0));
    testKeys('C calls', [LogicalKeyboardKey.keyC], (TableEventType.call, 20));
    testKeys(
      'R raises the least',
      [LogicalKeyboardKey.keyR],
      (TableEventType.raise, 40),
    );
    testKeys(
      'arrows change the size',
      [
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.keyR,
      ],
      (TableEventType.raise, 60),
    );
    testKeys('other keys do nothing', [
      LogicalKeyboardKey.keyA,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.escape,
      k(0x31),
    ], null);

    testBar('nothing reaches the table through an open panel', (
      tester,
      table,
    ) async {
      for (final panel in ['Menu', 'Hand history', 'Reactions']) {
        await tester.tap(find.bySemanticsLabel(panel));
        await settleFrames(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await settleFrames(tester);
        expect(heroActions(table), isEmpty, reason: panel);
        await tester.tap(find.bySemanticsLabel('Close').last);
        await settleFrames(tester);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await settleFrames(tester);
      expect(heroActions(table), hasLength(1), reason: 'keys work again');
    }, sizes: desktop);
  });

  test('taps are ignored for less time than a person needs to react', () {
    expect(
      TableController.tapGuard,
      lessThan(const Duration(milliseconds: 400)),
    );
  });

  testBar('a paused table takes no action', (tester, table) async {
    table.game.host.setPaused(true);
    await settleFrames(tester);
    expect(TableHarness.fold, findsNothing);
    expect(table.game.view.phase, HandPhase.betting);
  });
}
