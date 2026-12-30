import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/blackjack/blackjack.dart';
import '../../core/room_rules.dart';
import '../../services/audio.dart';
import '../../services/blackjack_store.dart';
import '../../services/haptics.dart';
import '../../services/settings.dart';
import '../../services/stats.dart';
import '../format.dart';
import '../screens/how_to_play_screen.dart';
import '../screens/settings_screen.dart';
import '../table/action_bar.dart';
import '../table/board.dart';
import '../table/table_surface.dart';
import '../widgets/buttons.dart';
import '../widgets/chips.dart';
import '../widgets/controls.dart';
import '../widgets/dialogs.dart';
import '../widgets/keep_awake.dart';
import '../widgets/playing_card.dart';
import 'bet_controls.dart';
import 'blackjack_controller.dart';
import 'blackjack_hands.dart';

/// Blackjack against the house.
class BlackjackScreen extends StatefulWidget {
  const BlackjackScreen({super.key});

  @override
  State<BlackjackScreen> createState() => _BlackjackScreenState();
}

class _BlackjackScreenState extends State<BlackjackScreen> {
  late final _game = BlackjackController(
    store: context.read<BlackjackStore>(),
    audio: context.read<AudioService>(),
    haptics: context.read<Haptics>(),
    stats: context.read<Stats>(),
  );
  (bool, CardBack)? _loadedCards;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = context.watch<Settings>();
    final cards = (settings.fourColour, settings.cardBack);
    if (_loadedCards != cards) {
      _loadedCards = cards;
      precacheTable(context, settings);
    }
  }

  @override
  void dispose() {
    _game.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    context.read<AudioService>().userInteracted();
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final phase = _game.table.phase;
    final VoidCallback? action = switch (event.logicalKey) {
      LogicalKeyboardKey.keyH => _game.hit,
      LogicalKeyboardKey.keyS => _game.stand,
      LogicalKeyboardKey.keyD => _game.doubleDown,
      LogicalKeyboardKey.keyP => _game.split,
      LogicalKeyboardKey.keyY when phase == BlackjackPhase.insurance =>
        () => _game.insure(true),
      LogicalKeyboardKey.keyN when phase == BlackjackPhase.insurance =>
        () => _game.insure(false),
      // Enter on a focused button presses that button.
      LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter
          when node.hasPrimaryFocus =>
        _game.table.isBroke ? _game.rebuy : _game.deal,
      _ => null,
    };
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  static bool get _hasKeyboard => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => false,
    _ => true,
  };

  void _openMenu() => showSidePanel<void>(
    context,
    title: 'Menu',
    builder: (panel) => ListenableBuilder(
      listenable: _game,
      builder: (_, _) => _Menu(game: _game, table: context),
    ),
  );

  @override
  Widget build(BuildContext context) {
    _game.motion = Motion.of(context).factor;
    final theme = context.select((Settings s) => s.tableTheme);
    return KeepAwake(
      child: Scaffold(
        body: Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: RoomBackground(
            theme: theme,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final style = BarStyle.forSize(box.biggest);
                  return Column(
                    children: [
                      SizedBox(
                        height: kTouchTarget,
                        child: Row(
                          children: [
                            AppIconButton(
                              Icons.arrow_back_rounded,
                              label: 'Back',
                              onTap: () => Navigator.of(context).maybePop(),
                            ),
                            Expanded(
                              child: Center(
                                child: ListenableBuilder(
                                  listenable: _game,
                                  builder: (_, _) => _Purse(_game),
                                ),
                              ),
                            ),
                            AppIconButton(
                              Icons.menu_rounded,
                              label: 'Menu',
                              onTap: _openMenu,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _Stage(game: _game, theme: theme),
                      ),
                      SizedBox(
                        height: style.height,
                        child: ListenableBuilder(
                          listenable: _game,
                          builder: (_, _) => _Controls(
                            game: _game,
                            style: style,
                            showKeys: _hasKeyboard && style == BarStyle.panel,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The player's chips.
class _Purse extends StatelessWidget {
  const _Purse(this.game);
  final BlackjackController game;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '${Chips.full(game.chips)} chips',
    excludeSemantics: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChipPile(max(1, game.chips), size: 24, limit: 3),
          const SizedBox(width: Gap.s),
          CountingText(
            game.chips,
            factor: game.motion,
            format: Chips.full,
            style: Type.figure.copyWith(fontSize: 20),
          ),
        ],
      ),
    ),
  );
}

/// The felt with everything on it.
class _Stage extends StatelessWidget {
  const _Stage({required this.game, required this.theme});
  final BlackjackController game;
  final TableTheme theme;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final scale = min(size.width / 380, size.height / 430).clamp(0.55, 1.6);
      final table = Rect.fromLTWH(8, 4, size.width - 16, size.height - 12);
      // Two rows of cards, with the writing on the felt between them.
      final cardWidth = min(
        (size.height - 176 * scale) / 2 / kCardAspect,
        size.width * 0.24,
      ).clamp(34.0, 132.0);
      return Stack(
        children: [
          Positioned.fill(
            child: TableSurface(table: table, theme: theme, scale: scale),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 8 + 24 * scale,
                vertical: 4 + 18 * scale,
              ),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.12,
                child: ListenableBuilder(
                  listenable: game,
                  builder: (context, _) => BlackjackHands(
                    game: game,
                    cardWidth: cardWidth,
                    width: table.width - 48 * scale,
                    scale: scale,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Whatever the player can do now.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.game,
    required this.style,
    required this.showKeys,
  });

  final BlackjackController game;
  final BarStyle style;
  final bool showKeys;

  @override
  Widget build(BuildContext context) {
    final table = game.table;
    final Widget child;
    if (game.busy) {
      child = const SizedBox.shrink();
    } else if (table.isBroke) {
      child = _rows(const ControlLine('You are out of chips.'), [
        ActionButton(
          key: const Key('bj-rebuy'),
          title: 'New stake',
          amount: Blackjack.buyIn,
          kind: ButtonKind.primary,
          onTap: game.rebuy,
        ),
      ]);
    } else {
      child = switch (table.phase) {
        BlackjackPhase.insurance => _rows(
          ControlLine(
            table.canInsure
                ? 'Insurance for ${Chips.full(table.insuranceCost)}?'
                : 'The dealer shows an ace.',
          ),
          [
            ActionButton(
              key: const Key('bj-no'),
              title: table.canInsure ? 'No, thanks' : 'Go on',
              kind: ButtonKind.secondary,
              shortcut: showKeys ? 'N' : null,
              onTap: () => game.insure(false),
            ),
            if (table.canInsure)
              ActionButton(
                key: const Key('bj-yes'),
                title: 'Insure',
                kind: ButtonKind.primary,
                shortcut: showKeys ? 'Y' : null,
                onTap: () => game.insure(true),
              ),
          ],
        ),
        BlackjackPhase.playing => _rows(ControlLine(_advice(table)), [
          ActionButton(
            key: const Key('bj-hit'),
            title: 'Hit',
            kind: ButtonKind.primary,
            shortcut: showKeys ? 'H' : null,
            onTap: game.hit,
          ),
          ActionButton(
            key: const Key('bj-stand'),
            title: 'Stand',
            kind: ButtonKind.secondary,
            shortcut: showKeys ? 'S' : null,
            onTap: game.stand,
          ),
          if (table.canDouble)
            ActionButton(
              key: const Key('bj-double'),
              title: 'Double',
              kind: ButtonKind.secondary,
              shortcut: showKeys ? 'D' : null,
              onTap: game.doubleDown,
            ),
          if (table.canSplit)
            ActionButton(
              key: const Key('bj-split'),
              title: 'Split',
              kind: ButtonKind.secondary,
              shortcut: showKeys ? 'P' : null,
              onTap: game.split,
            ),
        ]),
        BlackjackPhase.dealer => const SizedBox.shrink(),
        BlackjackPhase.betting || BlackjackPhase.settled => _rows(
          BetChips(
            values: game.table.chips >= 50000 ? BetChips.large : BetChips.small,
            canAdd: game.canAdd,
            onAdd: game.addChip,
          ),
          [
            ActionButton(
              key: const Key('bj-clear'),
              title: 'Clear',
              kind: ButtonKind.secondary,
              onTap: game.clearBet,
            ),
            Opacity(
              opacity: game.canDeal ? 1 : 0.45,
              child: ActionButton(
                key: const Key('bj-deal'),
                title: game.bet < Blackjack.minBet ? 'Place a bet' : 'Deal for',
                amount: game.bet < Blackjack.minBet ? null : game.bet,
                kind: ButtonKind.primary,
                onTap: game.deal,
              ),
            ),
          ],
          lastFlex: 2,
        ),
      };
    }
    return ControlFrame(style: style, child: child);
  }

  static String _advice(Blackjack table) => table.hands.length == 1
      ? 'Your turn'
      : 'Hand ${table.active + 1} of ${table.hands.length}';

  Widget _rows(Widget top, List<Widget> buttons, {int lastFlex = 1}) =>
      ControlRows(top: top, buttons: buttons, style: style, lastFlex: lastFlex);
}

class _Menu extends StatelessWidget {
  const _Menu({required this.game, required this.table});
  final BlackjackController game;

  /// The table's context, which outlives the panel.
  final BuildContext table;

  @override
  Widget build(BuildContext context) {
    final rules = game.table.rules;
    final open = !game.busy && game.table.canBet;
    void show(Widget screen) {
      Navigator.of(context).pop();
      table.push(screen);
    }

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        StepperRow<int>(
          title: 'Decks',
          detail: open ? null : 'Can be changed between rounds',
          values: BlackjackRules.deckChoices,
          selected: rules.decks,
          labelOf: (int n) => '$n',
          onChanged: open
              ? (n) => game.setRules(rules.copyWith(decks: n))
              : null,
        ),
        ToggleRow(
          title: 'Dealer hits soft 17',
          detail: 'A little harder for you',
          value: rules.hitsSoft17,
          onChanged: open
              ? (v) => game.setRules(rules.copyWith(hitsSoft17: v))
              : null,
        ),
        const SizedBox(height: Gap.m),
        AppButton(
          'How to play',
          icon: Icons.menu_book_rounded,
          expand: true,
          onTap: () => show(const HowToPlayScreen(game: GameKind.blackjack)),
        ),
        const SizedBox(height: Gap.s),
        AppButton(
          'Settings',
          icon: Icons.settings_rounded,
          expand: true,
          onTap: () => show(const SettingsScreen()),
        ),
      ],
    );
  }
}
