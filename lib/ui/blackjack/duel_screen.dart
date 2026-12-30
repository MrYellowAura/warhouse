import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/blackjack/duel.dart';
import '../../core/blackjack/duel_config.dart';
import '../../core/room_rules.dart';
import '../../game/duel_session.dart';
import '../../net/room.dart';
import '../../services/audio.dart';
import '../../services/haptics.dart';
import '../../services/settings.dart';
import '../../services/stats.dart';
import '../format.dart';
import '../screens/how_to_play_screen.dart';
import '../screens/settings_screen.dart';
import '../table/action_bar.dart';
import '../table/table_parts.dart';
import '../table/table_surface.dart';
import '../widgets/asset_image.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/keep_awake.dart';
import 'bet_controls.dart';
import 'duel_controller.dart';
import 'duel_stage.dart';

/// A blackjack duel between two people.
class DuelScreen extends StatefulWidget {
  /// The host's side: starts the game in [room], and a rematch if wanted.
  const DuelScreen.host(HostedRoom this.room, {super.key}) : session = null;

  const DuelScreen.guest(DuelSession this.session, {super.key}) : room = null;

  final HostedRoom? room;
  final DuelSession? session;

  @override
  State<DuelScreen> createState() => _DuelScreenState();
}

class _DuelScreenState extends State<DuelScreen> {
  late DuelController _game;
  final _keys = FocusNode(debugLabel: 'duel');
  bool _left = false;
  (bool, CardBack)? _loadedCards;

  @override
  void initState() {
    super.initState();
    _game = _connect();
  }

  DuelController _connect() => DuelController(
    session: widget.session ?? widget.room!.startGame() as DuelSession,
    audio: context.read<AudioService>(),
    haptics: context.read<Haptics>(),
    stats: context.read<Stats>(),
  );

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
    if (!_left) _game.session.leave();
    _keys.dispose();
    super.dispose();
  }

  void _playAgain() {
    final before = _game;
    setState(() => _game = _connect());
    // The old one is still being listened to until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

  Future<void> _askToLeave() async {
    final session = _game.session;
    final over = _game.view.isOver || session.isEnded || _game.view.hero < 0;
    final sure =
        over ||
        await confirm(
          context,
          title: 'Give up?',
          message: 'If you leave now, the other player wins.',
          yes: 'Leave',
          no: 'Stay',
          danger: true,
        );
    if (sure) _leave();
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    _game.session.leave();
    context.popToHome();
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
    final VoidCallback? action = switch (event.logicalKey) {
      LogicalKeyboardKey.keyH => _game.hit,
      LogicalKeyboardKey.keyS => _game.stand,
      LogicalKeyboardKey.keyD => _game.doubleDown,
      LogicalKeyboardKey.keyP => _game.split,
      // Enter on a focused button presses that button.
      LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter
          when node.hasPrimaryFocus =>
        _game.placeBet,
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
    builder: (panel) {
      void then(VoidCallback action) {
        Navigator.of(panel).pop();
        action();
      }

      final session = _game.session;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          if (session.roomCode.isNotEmpty) RoomCodeItem(session.roomCode),
          MenuItem(
            Icons.menu_book_rounded,
            'How to play',
            onTap: () => then(
              () =>
                  context.push(const HowToPlayScreen(game: GameKind.blackjack)),
            ),
          ),
          MenuItem(
            Icons.settings_rounded,
            'Settings',
            onTap: () => then(() => context.push(const SettingsScreen())),
          ),
          MenuItem(
            Icons.logout_rounded,
            'Leave the table',
            color: Brand.danger,
            onTap: () => then(_askToLeave),
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    _game.motion = Motion.of(context).factor;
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
                    listenable: _game,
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
      return Column(
        children: [
          SizedBox(
            height: kTouchTarget,
            child: Row(
              children: [
                AppIconButton(
                  Icons.menu_rounded,
                  label: 'Menu',
                  onTap: _openMenu,
                ),
                Expanded(
                  child: Center(
                    child: ListenableBuilder(
                      listenable: _game,
                      builder: (_, _) => _RoundInfo(_game),
                    ),
                  ),
                ),
                AppIconButton(
                  Icons.add_reaction_rounded,
                  label: 'Reactions',
                  onTap: () => showEmotePicker(
                    context,
                    (emote) => _game.sendEmote(emote),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: DuelStage(game: _game, theme: theme),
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
  );

  Widget _overlay() {
    final session = _game.session;
    if (session.isEnded && !_left) {
      return TableNotice(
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
      return TableNotice(
        title: 'Connection lost',
        text: 'Getting you back to the table. Your seat is kept for you.',
        button: 'Leave',
        onTap: _askToLeave,
      );
    }
    if (!_game.view.isOver) return const SizedBox.shrink();
    final room = widget.room;
    if (room == null) return _DuelResult(game: _game, onLeave: _leave);
    return StreamBuilder(
      stream: room.changes,
      // Whoever is in the room by now can have the next game.
      builder: (_, _) => _DuelResult(
        game: _game,
        onLeave: _leave,
        onPlayAgain: room.lobby.isFull ? _playAgain : null,
      ),
    );
  }
}

/// `Round 3 of 10`, as dots of light on the way to the last one.
class _RoundInfo extends StatelessWidget {
  const _RoundInfo(this.game);
  final DuelController game;

  @override
  Widget build(BuildContext context) {
    final view = game.view;
    final rounds = view.config.rounds;
    return Semantics(
      container: true,
      label: 'Round ${view.round} of $rounds',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            view.round == rounds ? 'Last round' : '${view.round} / $rounds',
            style: Type.figure.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 5),
          SizedBox(
            width: 120,
            height: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: ColoredBox(
                color: Brand.line,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: (view.round / rounds).clamp(0.0, 1.0),
                  child: ColoredBox(color: Brand.brass),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Whatever the player can do now, or what everybody waits for.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.game,
    required this.style,
    required this.showKeys,
  });

  final DuelController game;
  final BarStyle style;
  final bool showKeys;

  static const _chips = [25, 100, 500, 1000];
  static const _bigChips = [100, 500, 1000, 5000];

  @override
  Widget build(BuildContext context) => ControlFrame(
    style: style,
    child: game.canBet
        ? _betting()
        : game.canPlay
        ? _playing()
        : Center(child: _status()),
  );

  Widget _betting() => ControlRows(
    style: style,
    top: BetChips(
      values: game.view.me!.chips >= 10000 ? _bigChips : _chips,
      canAdd: game.canAdd,
      onAdd: game.addChip,
    ),
    lastFlex: 2,
    buttons: [
      ActionButton(
        key: const Key('duel-clear'),
        title: 'Clear',
        kind: ButtonKind.secondary,
        onTap: game.clearBet,
      ),
      ActionButton(
        key: const Key('duel-all'),
        title: 'All in',
        kind: ButtonKind.secondary,
        onTap: game.betEverything,
      ),
      Opacity(
        opacity: game.canDeal ? 1 : 0.45,
        child: ActionButton(
          key: const Key('duel-bet'),
          title: game.canDeal ? 'Bet' : 'Bet at least',
          amount: game.canDeal ? game.bet : DuelConfig.minBet,
          kind: ButtonKind.primary,
          onTap: game.placeBet,
        ),
      ),
    ],
  );

  Widget _playing() {
    final box = game.box!;
    return ControlRows(
      style: style,
      top: ControlLine(
        box.hands.length == 1
            ? 'Your turn'
            : 'Hand ${box.active + 1} of ${box.hands.length}',
      ),
      buttons: [
        ActionButton(
          key: const Key('duel-hit'),
          title: 'Hit',
          kind: ButtonKind.primary,
          shortcut: showKeys ? 'H' : null,
          onTap: game.hit,
        ),
        ActionButton(
          key: const Key('duel-stand'),
          title: 'Stand',
          kind: ButtonKind.secondary,
          shortcut: showKeys ? 'S' : null,
          onTap: game.stand,
        ),
        if (box.canDouble)
          ActionButton(
            key: const Key('duel-double'),
            title: 'Double',
            kind: ButtonKind.secondary,
            shortcut: showKeys ? 'D' : null,
            onTap: game.doubleDown,
          ),
        if (box.canSplit)
          ActionButton(
            key: const Key('duel-split'),
            title: 'Split',
            kind: ButtonKind.secondary,
            shortcut: showKeys ? 'P' : null,
            onTap: game.split,
          ),
      ],
    );
  }

  Widget _status() {
    final view = game.view;
    final other = view.far.player.name;
    final text = switch (view.phase) {
      _ when game.dealing || view.hero < 0 => '',
      DuelPhase.betting ||
      DuelPhase.playing when view.far.isDeciding => 'Waiting for $other',
      DuelPhase.settled => _result(view.me!.net),
      _ => '',
    };
    return text.isEmpty ? const SizedBox.shrink() : ControlLine(text);
  }

  static String _result(int net) => net > 0
      ? 'You win ${Chips.full(net)}'
      : net < 0
      ? 'You lose ${Chips.full(-net)}'
      : 'Even';
}

/// Who won, on top of the table.
class _DuelResult extends StatelessWidget {
  const _DuelResult({
    required this.game,
    required this.onLeave,
    this.onPlayAgain,
  });

  final DuelController game;
  final VoidCallback onLeave;

  /// Null for guests, and while there is nobody to play against.
  final VoidCallback? onPlayAgain;

  @override
  Widget build(BuildContext context) {
    final view = game.view;
    final text = Theme.of(context).textTheme;
    final won = view.hero >= 0 && view.winner == view.hero;
    final winner = view.winner;
    final headline = won
        ? 'You win'
        : winner == null
        ? 'A draw'
        : '${view.seats[winner].player.name} wins';
    final seats = [view.near, view.far];
    return ColoredBox(
      color: const Color(0xEB100508),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.l),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (won)
                    const AssetPicture(
                      'assets/ui/trophy.webp',
                      width: 130,
                      height: 130,
                    ),
                  const SizedBox(height: Gap.s),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      headline,
                      textAlign: TextAlign.center,
                      style: text.headlineLarge!.copyWith(color: Felt.brassHi),
                    ),
                  ),
                  if (view.isForfeit)
                    Text(
                      'The other player left.',
                      style: text.bodyMedium!.copyWith(color: Felt.mist),
                    ),
                  const SizedBox(height: Gap.l),
                  Row(
                    children: [
                      for (final (i, seat) in seats.indexed)
                        Expanded(
                          child: Column(
                            children: [
                              Avatar(
                                seat.player.avatar,
                                size: 72,
                                ring: view.seats.indexOf(seat) == winner
                                    ? Felt.brass
                                    : const Color(0xFF5A464C),
                                ringWidth: 3,
                              ),
                              const SizedBox(height: Gap.xs),
                              Text(
                                i == 0 && view.hero >= 0
                                    ? 'You'
                                    : seat.player.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelLarge!.copyWith(
                                  color: Felt.ivory,
                                ),
                              ),
                              Text(
                                Chips.full(seat.chips),
                                style: Type.number.copyWith(
                                  fontSize: 24,
                                  color: Felt.brassHi,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: Gap.xl),
                  if (onPlayAgain != null) ...[
                    AppButton(
                      'Play again',
                      key: const Key('play-again'),
                      kind: ButtonKind.primary,
                      expand: true,
                      onTap: onPlayAgain,
                    ),
                    const SizedBox(height: Gap.s),
                  ] else if (!game.session.isHost) ...[
                    Text(
                      'The host can start another game.',
                      style: text.labelLarge!.copyWith(color: Felt.mist),
                    ),
                    const SizedBox(height: Gap.m),
                  ],
                  AppButton('Back to menu', expand: true, onTap: onLeave),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
