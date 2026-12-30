import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/room_rules.dart';
import '../../core/truce/enemies.dart';
import '../../core/truce/truce.dart';
import '../../core/truce/truce_config.dart';
import '../../core/truce/truce_view.dart';
import '../../game/truce_session.dart';
import '../../net/room.dart';
import '../../services/audio.dart';
import '../../services/haptics.dart';
import '../../services/profile.dart';
import '../../services/stats.dart';
import '../../services/truce_memory.dart';
import '../blackjack/bet_controls.dart';
import '../screens/how_to_play_screen.dart';
import '../screens/settings_screen.dart';
import '../table/action_bar.dart';
import '../table/table_parts.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/keep_awake.dart';
import '../widgets/pressable.dart';
import 'truce_controller.dart';
import 'truce_parts.dart';
import 'truce_result.dart';
import 'truce_stage.dart';

/// A match of The Truce.
class TruceScreen extends StatefulWidget {
  /// Against an enemy, a random one unless a test names it.
  const TruceScreen.alone(TruceConfig this.config, {super.key, this.enemy})
    : room = null,
      session = null;

  /// The host's side: starts the match in [room], and a rematch if wanted.
  const TruceScreen.host(HostedRoom this.room, {super.key})
    : session = null,
      config = null,
      enemy = null;

  const TruceScreen.guest(TruceSession this.session, {super.key})
    : room = null,
      config = null,
      enemy = null;

  final TruceConfig? config;
  final Enemy? enemy;
  final HostedRoom? room;
  final TruceSession? session;

  @override
  State<TruceScreen> createState() => _TruceScreenState();
}

class _TruceScreenState extends State<TruceScreen> {
  late TruceController _game;
  bool _left = false;
  bool _lit = false;

  @override
  void initState() {
    super.initState();
    _game = _connect();
  }

  TruceController _connect() {
    final audio = context.read<AudioService>();
    final haptics = context.read<Haptics>();
    final stats = context.read<Stats>();
    final memory = context.read<TruceMemory>();
    if (widget.config case final config?) {
      return TruceController.alone(
        config: config,
        me: context.read<Profile>().info,
        audio: audio,
        haptics: haptics,
        stats: stats,
        memory: memory,
        enemy: widget.enemy,
      );
    }
    return TruceController(
      session: widget.session ?? widget.room!.startGame() as TruceSession,
      audio: audio,
      haptics: haptics,
      stats: stats,
      memory: memory,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _light();
  }

  /// Shows the table once all its pictures are there. On the web they may still
  /// be on their way.
  Future<void> _light() async {
    if (_lit) return;
    await Future.wait([
      for (final name in const [
        'share', 'betray', 'back', 'glove_you', 'glove_other', 'lamp', //
        'candle',
      ])
        precacheImage(
          AssetImage('assets/truce/$name.webp'),
          context,
          onError: (_, _) {},
        ),
    ]);
    if (mounted && !_lit) setState(() => _lit = true);
  }

  @override
  void dispose() {
    _game.dispose();
    if (!_left) _game.session.leave();
    super.dispose();
  }

  void _playAgain() {
    final before = _game;
    setState(() => _game = _connect());
    // The old one is still being listened to until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      before.dispose();
      // A room goes on, a game for one does not.
      if (widget.config != null) before.session.leave();
    });
  }

  Future<void> _askToLeave() async {
    final session = _game.session;
    final over =
        _game.view.isOver ||
        session.isEnded ||
        session.foulPlay != null ||
        _game.view.hero < 0;
    final sure =
        over ||
        await confirm(
          context,
          title: 'Leave the table?',
          message: !session.isMultiplayer
              ? 'You will not learn who sat there.'
              : session.isHost && _game.view.config.council
              ? 'You are the host. The match ends for everybody.'
              : _game.view.config.council
              ? 'The others go on without you.'
              : 'If you leave now, the other player wins.',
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
              () => context.push(const HowToPlayScreen(game: GameKind.truce)),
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

  void _openCouncil() => showSidePanel<void>(
    context,
    title: 'War Council',
    builder: (_) => ListenableBuilder(
      listenable: _game,
      builder: (_, _) => CouncilList(view: _game.view, rounds: _game.rounds),
    ),
  );

  @override
  Widget build(BuildContext context) {
    _game.motion = Motion.of(context).factor;
    return KeepAwake(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _askToLeave();
        },
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              const BunkerTable(),
              SafeArea(child: LayoutBuilder(builder: _body)),
              ListenableBuilder(
                listenable: _game,
                builder: (context, _) => _overlay(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, BoxConstraints box) {
    final strip = MediaQuery.sizeOf(context).height < 480;
    final council = _game.view.config.council;
    final side = council && box.maxWidth >= 1000;
    final table = Column(
      children: [
        SizedBox(
          height: kTouchTarget,
          child: Row(
            children: [
              AppIconButton(
                Icons.menu_rounded,
                label: 'Menu',
                color: Felt.ivory,
                onTap: _openMenu,
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: _game,
                  builder: (_, _) => _RoundInfo(_game),
                ),
              ),
              if (council && !side)
                AppIconButton(
                  Icons.groups_rounded,
                  label: 'War Council',
                  color: Felt.ivory,
                  onTap: _openCouncil,
                )
              else
                const SizedBox(width: kTouchTarget),
            ],
          ),
        ),
        Expanded(
          child: AnimatedOpacity(
            opacity: _lit ? 1 : 0,
            duration: Motion.of(context).ms(600),
            alwaysIncludeSemantics: true,
            child: TruceStage(game: _game),
          ),
        ),
        ColoredBox(
          color: Brand.night,
          child: SizedBox(
            height: strip ? 60 : 128,
            child: ListenableBuilder(
              listenable: _game,
              builder: (_, _) => _Controls(
                // The message being written belongs to one round.
                key: ValueKey((_game.view.match, _game.view.turn)),
                game: _game,
                style: strip ? BarStyle.strip : BarStyle.stacked,
              ),
            ),
          ),
        ),
      ],
    );
    if (!side) return table;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: table),
        SizedBox(
          width: 300,
          child: ColoredBox(
            color: Brand.night,
            child: ListenableBuilder(
              listenable: _game,
              builder: (_, _) =>
                  CouncilList(view: _game.view, rounds: _game.rounds),
            ),
          ),
        ),
      ],
    );
  }

  Widget _overlay() {
    final session = _game.session;
    final view = _game.view;
    if (session.foulPlay case final problem? when !_left) {
      return TableNotice(
        icon: Icons.gpp_bad_rounded,
        title: 'This match is void',
        text: problem,
        button: 'Back to menu',
        onTap: _leave,
      );
    }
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
        text: 'Getting you back. The match waits for one minute.',
        button: 'Leave',
        onTap: _askToLeave,
      );
    }
    if (view.isPaused) {
      final away = [
        for (final s in view.seats)
          if (!s.hasLeft && !s.connected) s.player.name,
      ].join(' and ');
      return TableNotice(
        title: 'Waiting for $away',
        text:
            'The connection was lost. The match waits for '
            '${_game.secondsLeft ?? 0} seconds.',
        button: 'Leave',
        onTap: _askToLeave,
      );
    }
    if (!view.isOver) return const SizedBox.shrink();
    final room = widget.room;
    if (room == null) {
      return TruceResult(
        game: _game,
        onLeave: _leave,
        onPlayAgain: widget.config == null ? null : _playAgain,
      );
    }
    return StreamBuilder(
      stream: room.changes,
      // Whoever is in the room by now can have the next game.
      builder: (_, _) => TruceResult(
        game: _game,
        onLeave: _leave,
        onPlayAgain: room.lobby.players.length >= room.lobby.config.minPlayers
            ? _playAgain
            : null,
      ),
    );
  }
}

/// The round, and what is known about the last one.
class _RoundInfo extends StatelessWidget {
  const _RoundInfo(this.game);
  final TruceController game;

  @override
  Widget build(BuildContext context) {
    final view = game.view;
    final config = view.config;
    final clock = view.isPaused ? null : game.secondsLeft;
    final title = config.random
        ? 'Round ${view.round}'
        : 'Round ${view.round} of ${config.rounds}';
    // Always the same words, so that they say nothing about this match.
    final rule = config.random
        ? 'After round 3, each round has a 20% chance to be the last'
        : null;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            clock == null ? title : '$title  ·  $clock s',
            style: Type.number.copyWith(
              fontSize: 18,
              color: clock != null && clock <= 5 ? betrayColour : Felt.ivory,
            ),
          ),
        ),
        if (rule != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              rule,
              style: Type.caption.copyWith(fontSize: 12, color: Felt.mist),
            ),
          ),
      ],
    );
  }
}

/// What the player can say and do now, or what everybody waits for.
class _Controls extends StatefulWidget {
  const _Controls({super.key, required this.game, required this.style});
  final TruceController game;
  final BarStyle style;

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  final _message = TextEditingController();
  TruceController get game => widget.game;

  static const _phrases = [
    'I will share. Promise.',
    'Trust me this time.',
    'Three chips each. Peace?',
    'If you betray me, I will remember it.',
    'I will betray you.',
    'You lied to me.',
  ];

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _send() {
    if (_message.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    game.say(_message.text);
  }

  Future<void> _pickPhrase() async {
    final phrase = await showSidePanel<String>(
      context,
      title: 'Say something',
      builder: (panel) => ListView(
        shrinkWrap: true,
        children: [
          for (final p in _phrases)
            MenuItem(
              Icons.chat_bubble_outline_rounded,
              p,
              onTap: () => Navigator.of(panel).pop(p),
            ),
        ],
      ),
    );
    if (phrase != null) game.say(phrase);
  }

  @override
  Widget build(BuildContext context) => ControlFrame(
    style: widget.style,
    child: game.canChoose ? _choosing() : Center(child: _status()),
  );

  Widget _choosing() => ControlRows(
    style: widget.style,
    top: game.canSpeak ? _speaking() : const ControlLine('Choose your card'),
    buttons: [
      _ChoiceButton(
        key: const Key('truce-share'),
        choice: TruceChoice.share,
        onTap: () => game.choose(TruceChoice.share),
      ),
      _ChoiceButton(
        key: const Key('truce-betray'),
        choice: TruceChoice.betray,
        onTap: () => game.choose(TruceChoice.betray),
      ),
    ],
  );

  Widget _speaking() => Row(
    children: [
      AppIconButton(
        Icons.format_quote_rounded,
        label: 'Ready-made messages',
        onTap: _pickPhrase,
      ),
      Expanded(
        child: Semantics(
          label: 'Message to the other player',
          child: TextField(
            key: const Key('truce-message'),
            controller: _message,
            maxLines: 1,
            inputFormatters: [
              LengthLimitingTextInputFormatter(TruceView.maxMessage),
            ],
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: const InputDecoration(
              hintText: 'One message. It may be a lie.',
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
            ),
          ),
        ),
      ),
      AppIconButton(
        Icons.send_rounded,
        label: 'Send',
        color: Brand.brass,
        onTap: _send,
      ),
    ],
  );

  Widget _status() {
    final view = game.view;
    if (view.phase == TrucePhase.revealed) {
      if (game.reveal != Reveal.done) return const SizedBox.shrink();
      final line = ControlLine(_result(view));
      if (game.session.isMultiplayer) return line;
      return Row(
        children: [
          Expanded(child: line),
          const SizedBox(width: Gap.m),
          AppButton(
            'Go on',
            key: const Key('truce-go-on'),
            kind: ButtonKind.primary,
            height: 46,
            onTap: game.goOn,
          ),
        ],
      );
    }
    if (view.isOver || view.hero < 0) return const SizedBox.shrink();
    if (view.isResting) {
      return const ControlLine('You rest this round and get 2 chips');
    }
    final chosen = game.session.chosen;
    if (chosen == null) return const SizedBox.shrink();
    final card = chosen == TruceChoice.share ? 'Share' : 'Betray';
    final other = view.seats[view.opponent!];
    return ControlLine(
      other.isLocked
          ? 'You locked $card. Waiting for the reveal'
          : 'You locked $card. Waiting for ${other.player.name}',
    );
  }

  static String _result(TruceView view) {
    final round = view.history.last;
    final other = round.pairing.opponentOf(view.hero);
    if (other == null) return 'You rested. +$restPay for you';
    final name = view.seats[other].player.name;
    return switch ((round.choices[view.hero]!, round.choices[other]!)) {
      (TruceChoice.share, TruceChoice.share) => 'The truce holds. +3 each',
      (TruceChoice.betray, TruceChoice.share) =>
        'You betrayed $name. +5 for you',
      (TruceChoice.share, TruceChoice.betray) =>
        '$name betrayed you. Nothing for you',
      (TruceChoice.betray, TruceChoice.betray) =>
        'You betrayed each other. +1 each',
    };
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({super.key, required this.choice, required this.onTap});
  final TruceChoice choice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final share = choice == TruceChoice.share;
    final title = share ? 'Share' : 'Betray';
    return Pressable(
      onTap: onTap,
      sound: false,
      label: title,
      focusRadius: 14,
      builder: (context, state) => Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: share
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF6FA787)),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: state.active
                      ? const [Color(0xFF568B73), Color(0xFF3C6955)]
                      : const [Color(0xFF477863), Color(0xFF305645)],
                ),
              )
            : AppButton.surface(ButtonKind.danger, state),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              Icon(
                share ? Icons.eco_rounded : Icons.close_rounded,
                color: Felt.ivory,
              ),
              const SizedBox(width: 6),
              Text(title, style: Type.number.copyWith(fontSize: 21)),
            ],
          ),
        ),
      ),
    );
  }
}
