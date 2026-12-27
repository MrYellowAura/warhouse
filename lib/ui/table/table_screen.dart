import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/table_view.dart';
import '../../game/table_session.dart';
import '../../services/audio.dart';
import '../../services/game_setup.dart';
import '../../services/haptics.dart';
import '../../services/saved_game.dart';
import '../../services/settings.dart';
import '../../services/stats.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/keep_awake.dart';
import '../widgets/layout.dart';
import '../widgets/playing_card.dart';
import 'action_bar.dart';
import 'finale.dart';
import 'hand_log.dart';
import 'table_controller.dart';
import 'table_game.dart';
import 'table_menu.dart';
import 'table_stage.dart';
import 'table_surface.dart';

/// A running game, whoever hosts it.
class TableScreen extends StatefulWidget {
  const TableScreen(this.game, {super.key});

  TableScreen.singlePlayer({
    Key? key,
    required GameSetup setup,
    required PlayerInfo me,
    SavedGame? saved,
  }) : this(TableGame.singlePlayer(setup, me, saved: saved), key: key);

  final TableGame game;

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> with WidgetsBindingObserver {
  late TableController _controller;
  final _bar = GlobalKey<ActionBarState>();
  final _keys = FocusNode(debugLabel: 'table');
  bool _left = false;

  /// Settings the card pictures were loaded for.
  (bool, CardBack)? _loadedCards;

  TableController _connect(TableSession session, {bool isContinued = false}) =>
      TableController(
        session: session,
        audio: context.read<AudioService>(),
        haptics: context.read<Haptics>(),
        stats: context.read<Stats>(),
        isContinued: isContinued,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = _connect(
      widget.game.open(),
      isContinued: widget.game.isContinued,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Nobody should lose a hand to a phone call. With friends at the table the
    // game has to go on.
    final session = _controller.session;
    if (state == AppLifecycleState.hidden && !session.isMultiplayer) {
      session.setPaused(true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = context.watch<Settings>();
    final cards = (settings.fourColour, settings.cardBack);
    if (_loadedCards != cards) {
      _loadedCards = cards;
      precacheCards(context, settings);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    if (!_left) _controller.session.leave();
    _keys.dispose();
    super.dispose();
  }

  void _playAgain() {
    final before = _controller;
    final session = widget.game.playAgain!(before.session);
    setState(() => _controller = _connect(session));
    // The old one is still being listened to until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

  Future<void> _askToLeave() async {
    final session = _controller.session;
    final view = _controller.view;
    final idle = view.gameOver || session.isEnded || view.heroSeat < 0;
    final endsForAll = session.isMultiplayer && session.isHost;
    final saved =
        !session.isMultiplayer && context.read<SavedGame>().view != null;
    final sure =
        (idle && !endsForAll) ||
        await confirm(
          context,
          title: endsForAll ? 'End the game?' : 'Leave the table?',
          message: endsForAll
              ? 'You are the host. When you leave, the game ends for everyone.'
              : session.isMultiplayer
              ? 'You give up your seat and your chips.'
              : saved
              ? 'Your game is saved. You can continue it from the main menu.'
              : 'This game will not be saved.',
          yes: endsForAll ? 'End game' : 'Leave',
          no: 'Stay',
          danger: !saved,
        );
    if (sure) _leave();
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    _controller.session.leave();
    context.popToHome();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final repeat = event is KeyRepeatEvent;
    if (event is! KeyDownEvent && !repeat) return KeyEventResult.ignored;
    context.read<AudioService>().userInteracted();
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final arrow =
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight;
    if (repeat && !arrow) return KeyEventResult.ignored;
    // Enter on a focused button presses that button.
    final enter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    if (enter && !node.hasPrimaryFocus) return KeyEventResult.ignored;
    return _bar.currentState?.handleKey(key) ?? false
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  static bool get _hasKeyboard => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => false,
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    _controller.motion = Motion.of(context).factor;
    final theme = context.select((Settings s) => s.tableTheme);
    return KeepAwake(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _askToLeave();
        },
        child: Scaffold(
          body: Focus(
            focusNode: _keys,
            autofocus: true,
            onKeyEvent: _onKey,
            child: RoomBackground(
              theme: theme,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SafeArea(child: _body(theme)),
                  ListenableBuilder(
                    listenable: _controller,
                    builder: (context, _) => _overlay(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(TableTheme theme) => LayoutBuilder(
    builder: (context, box) {
      final style = BarStyle.forSize(box.biggest);
      final tall = box.maxWidth < (box.maxHeight - style.height) * 1.05;
      final bar = ActionBar(
        key: _bar,
        controller: _controller,
        style: style,
        showKeys: _hasKeyboard && style == BarStyle.panel,
      );
      final menu = AppIconButton(
        Icons.menu_rounded,
        key: const Key('table-menu'),
        label: 'Menu',
        onTap: () => showTableMenu(
          context,
          controller: _controller,
          onLeave: _askToLeave,
        ),
      );
      final tools = [
        AppIconButton(
          Icons.receipt_long_rounded,
          label: 'Hand history',
          onTap: () => showSidePanel<void>(
            context,
            title: 'Hand history',
            builder: (_) => ListenableBuilder(
              listenable: _controller,
              builder: (_, _) => HandLogView(_controller.log),
            ),
          ),
        ),
        AppIconButton(
          Icons.add_reaction_rounded,
          label: 'Reactions',
          onTap: () => showEmotePicker(context, _controller),
        ),
      ];
      return ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          // Figures on the felt have fixed places and grow only a little.
          final stage = MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.12,
            child: TableStage(controller: _controller, theme: theme),
          );
          final blinds = BlindsInfo(
            _controller.view,
            centred: tall,
            scale: style == BarStyle.panel ? 1.3 : 1,
          );
          return Column(
            children: [
              if (tall)
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      menu,
                      const SizedBox(width: kTouchTarget),
                      Expanded(
                        child: FittedBox(fit: BoxFit.scaleDown, child: blinds),
                      ),
                      ...tools,
                    ],
                  ),
                ),
              Expanded(
                child: tall
                    ? stage
                    : Stack(
                        children: [
                          Positioned.fill(child: stage),
                          Positioned(left: 4, top: 2, child: menu),
                          Positioned(
                            left: 14,
                            top: 46,
                            width: style == BarStyle.panel ? 135 : 90,
                            height: style == BarStyle.panel ? 66 : 42,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.topLeft,
                              child: blinds,
                            ),
                          ),
                          Positioned(
                            right: 4,
                            top: 2,
                            child: Row(children: tools),
                          ),
                        ],
                      ),
              ),
              bar,
            ],
          );
        },
      );
    },
  );

  Widget _overlay() {
    final session = _controller.session;
    final view = _controller.view;
    if (session.isEnded && !_left) {
      return _Notice(
        icon: Icons.link_off_rounded,
        title: 'The game has ended',
        text: session.endReason.isEmpty
            ? 'The table was closed.'
            : session.endReason,
        button: 'Back to menu',
        onTap: _leave,
      );
    }
    if (session.isReconnecting) {
      return _Notice(
        title: 'Connection lost',
        text: 'Getting you back to the table. Your seat is kept for you.',
        button: 'Leave',
        onTap: _askToLeave,
      );
    }
    if (_controller.showsFinale) {
      return Finale(
        controller: _controller,
        onLeave: _askToLeave,
        onPlayAgain: widget.game.playAgain == null ? null : _playAgain,
      );
    }
    if (view.paused) {
      return _Notice(
        icon: Icons.pause_circle_outline_rounded,
        title: 'Paused',
        text: session.isHost
            ? 'Take your time. Nobody can act until you resume.'
            : 'The host has paused the game.',
        button: session.isHost ? 'Resume' : null,
        onTap: () => session.setPaused(false),
        see: true,
      );
    }
    return const SizedBox.shrink();
  }
}

/// A message that covers the table until something changes.
class _Notice extends StatelessWidget {
  const _Notice({
    this.icon,
    required this.title,
    required this.text,
    required this.button,
    required this.onTap,
    this.see = false,
  });

  /// A spinner when null.
  final IconData? icon;
  final String title;
  final String text;
  final String? button;
  final VoidCallback onTap;

  /// Leaves the table visible, and the menu usable.
  final bool see;

  @override
  Widget build(BuildContext context) {
    final box = Center(
      child: Padding(
        padding: const EdgeInsets.all(Gap.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Panel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Icon(icon, size: 40, color: Brand.brass)
                else
                  const SizedBox.square(
                    dimension: 34,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                const SizedBox(height: Gap.m),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium!
                      .copyWith(color: Brand.mist),
                ),
                if (button != null) ...[
                  const SizedBox(height: Gap.l),
                  AppButton(
                    button!,
                    // Waiting is the thing to do while the spinner turns.
                    kind: icon == null
                        ? ButtonKind.secondary
                        : ButtonKind.primary,
                    expand: true,
                    onTap: onTap,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return see ? box : ColoredBox(color: const Color(0xB3081013), child: box);
  }
}
