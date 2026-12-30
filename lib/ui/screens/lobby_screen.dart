import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/bots/bot_profile.dart';
import '../../core/room_rules.dart';
import '../../core/table_view.dart';
import '../../net/multiplayer.dart';
import '../../net/room_game.dart';
import '../../services/audio.dart';
import '../games.dart';
import '../widgets/asset_image.dart';
import '../widgets/bot_card.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/keep_awake.dart';
import '../widgets/layout.dart';
import '../widgets/pressable.dart';

/// The waiting room, for the host and for guests.
class LobbyScreen extends StatefulWidget {
  const LobbyScreen.host(HostedRoom room, {super.key})
    : host = room,
      guest = null;

  const LobbyScreen.guest(JoinedRoom room, {super.key})
    : guest = room,
      host = null;

  final HostedRoom? host;
  final JoinedRoom? guest;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  late final StreamSubscription<LobbyState> _changes;

  /// The room lives on in the table screen, or was closed.
  bool _handedOver = false;

  HostedRoom? get _host => widget.host;
  JoinedRoom? get _guest => widget.guest;
  GameUi get _ui => GameUi.of(_lobby.game);
  LobbyState get _lobby => _host?.lobby ?? _guest!.lobby;
  String get _me => _host?.playerId ?? _guest!.playerId;

  @override
  void initState() {
    super.initState();
    var players = _lobby.players.length;
    _changes = (_host?.changes ?? _guest!.changes).listen((lobby) {
      if (!mounted) return;
      if (lobby.players.length != players) {
        context.read<AudioService>().play(
          lobby.players.length > players ? Sfx.join : Sfx.leave,
        );
        players = lobby.players.length;
      }
      setState(() {});
    });
    if (_guest case final room?) {
      room.gameStarted.then((session) {
        if (!mounted || _handedOver) return;
        _openTable(_ui.guestTable(session));
      });
      room.closed.then(_roomClosed);
    }
  }

  @override
  void dispose() {
    _changes.cancel();
    if (!_handedOver) {
      _host?.close();
      _guest?.leave();
    }
    super.dispose();
  }

  void _openTable(Widget table) {
    _handedOver = true;
    _closeDialogs();
    context.replaceWith(table);
  }

  /// Closes whatever is open on top of the lobby.
  void _closeDialogs() {
    final lobby = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == lobby);
  }

  void _start() => _openTable(_ui.hostTable(_host!));

  Future<void> _roomClosed(String reason) async {
    if (!mounted || _handedOver) return;
    _handedOver = true;
    _closeDialogs();
    await showAppDialog<void>(
      context,
      title: 'You left the room',
      child: Text(reason),
      actions: (context) => [
        AppButton('OK', onTap: () => Navigator.of(context).pop()),
      ],
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _askToLeave() async {
    final hosting = _host != null;
    final alone = _lobby.players.length < 2;
    final sure =
        (hosting && alone) ||
        await confirm(
          context,
          title: hosting ? 'Close the room?' : 'Leave the room?',
          message: hosting
              ? 'You are the host. When you leave, the room closes for '
                    'everyone.'
              : 'You can join again as long as there is a free seat.',
          yes: hosting ? 'Close room' : 'Leave',
          no: 'Stay',
          danger: true,
        );
    if (sure && mounted) Navigator.of(context).pop();
  }

  Future<void> _addBot() async {
    final room = _host!;
    final inRoom = {for (final p in _lobby.players) p.info.avatar};
    final bot = await showSidePanel<BotProfile>(
      context,
      title: 'Add a bot',
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(Gap.m),
        children: [
          for (final bot in BotProfile.all)
            if (!inRoom.contains(bot.id))
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.s),
                child: BotCard(
                  bot: bot,
                  selected: false,
                  onTap: () => Navigator.of(context).pop(bot),
                ),
              ),
        ],
      ),
    );
    if (bot != null) room.addBot(bot);
  }

  Future<void> _editRules() async {
    final room = _host!;
    var config = _lobby.config;
    final saved = await showAppDialog<bool>(
      context,
      title: 'Rules',
      maxWidth: 560,
      child: StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            _ui.editor(
              config,
              (c) => setState(() => config = c),
              playersInRoom: _lobby.players.length,
            ),
            if (config.problem case final problem?)
              Note(
                problem,
                icon: Icons.error_outline_rounded,
                color: Brand.danger,
              ),
          ],
        ),
      ),
      actions: (context) => [
        AppButton('Cancel', onTap: () => Navigator.of(context).pop(false)),
        AppButton(
          'Save',
          kind: ButtonKind.primary,
          onTap: () {
            if (config.problem == null) Navigator.of(context).pop(true);
          },
        ),
      ],
    );
    if (saved ?? false) room.setConfig(config);
  }

  @override
  Widget build(BuildContext context) {
    final lobby = _lobby;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final host = _host;
    final bots = RoomGame.of(lobby.game).allowsBots;
    final missing = lobby.config.minPlayers - lobby.players.length;

    final invite = Column(
      children: [
        SectionTitle(
          'Invite',
          // Level with the title next to it, which has a button.
          trailing: wide && host != null ? const SizedBox(height: 44) : null,
        ),
        _Invite(
          code: lobby.roomCode,
          online: host?.online ?? OnlineState.ready,
          problem: host?.onlineProblem ?? '',
          addresses: host?.lanAddresses ?? const [],
        ),
      ],
    );
    final rules = Column(
      children: [
        SectionTitle(
          'Rules',
          trailing: host == null
              ? null
              : AppButton(
                  'Change',
                  icon: Icons.tune_rounded,
                  kind: ButtonKind.quiet,
                  height: 44,
                  onTap: _editRules,
                ),
        ),
        _Rules(lobby.config),
      ],
    );
    final players = Column(
      children: [
        SectionTitle(
          'Players (${lobby.players.length} of ${lobby.config.maxSeats})',
          trailing: host == null || !bots
              ? null
              : AppButton(
                  'Add a bot',
                  key: const Key('add-bot'),
                  icon: Icons.smart_toy_rounded,
                  kind: ButtonKind.quiet,
                  height: 44,
                  onTap: lobby.isFull ? null : _addBot,
                ),
        ),
        _Players(
          lobby: lobby,
          me: _me,
          onRemove: host == null ? null : (p) => _remove(host, p),
        ),
      ],
    );

    final page = PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _askToLeave();
      },
      child: PageFrame(
        title: lobby.roomName,
        maxWidth: wide ? 1000 : 600,
        onBack: _askToLeave,
        footer: host == null
            ? const Note(
                'Waiting for the host to start the game.',
                icon: Icons.hourglass_top_rounded,
              )
            : Row(
                children: [
                  Expanded(
                    child: Note(
                      missing > 0
                          ? bots
                                ? 'You need at least one more player. Bots count.'
                                : missing == 1 && lobby.config.maxSeats == 2
                                ? 'Waiting for the other player.'
                                : 'Waiting for $missing more '
                                      '${missing == 1 ? 'player' : 'players'}.'
                          : 'Keep the app open while you host.',
                      icon: missing > 0
                          ? Icons.group_add_rounded
                          : Icons.info_outline_rounded,
                    ),
                  ),
                  const SizedBox(width: Gap.m),
                  AppButton(
                    'Start game',
                    key: const Key('start-game'),
                    kind: ButtonKind.primary,
                    onTap: missing > 0 ? null : _start,
                  ),
                ],
              ),
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Column(children: [invite, rules])),
                  const SizedBox(width: Gap.xl),
                  Expanded(child: players),
                ],
              )
            : Column(children: [invite, players, rules]),
      ),
    );
    return host == null ? page : KeepAwake(child: page);
  }

  Future<void> _remove(HostedRoom room, PlayerInfo player) async {
    final sure =
        player.isBot ||
        await confirm(
          context,
          title: 'Remove ${player.name}?',
          message: 'They will have to leave the room.',
          yes: 'Remove',
          danger: true,
        );
    if (sure) room.remove(player.id);
  }
}

/// Where the website is, so that invitations from the apps can link to it.
/// Set with `--dart-define=WEB_URL=https://...`.
const _website = String.fromEnvironment('WEB_URL');

String _nativeInvitation(String code) => _website.isEmpty
    ? 'Join my table in War House with the room code $code'
    : 'Join my table in War House: $_website?join=$code\n'
          'Or enter the room code $code in the app.';

/// Room code, address and how the internet connection is doing.
class _Invite extends StatelessWidget {
  const _Invite({
    required this.code,
    required this.online,
    required this.problem,
    required this.addresses,
  });

  final String code;
  final OnlineState online;
  final String problem;
  final List<String> addresses;

  /// On the web the link opens the game with the code filled in.
  ShareParams get _invitation => ShareParams(
    text: kIsWeb
        ? Uri.base
              .replace(queryParameters: {'join': code})
              .removeFragment()
              .toString()
        : _nativeInvitation(code),
    subject: 'War House',
  );

  Future<void> _share(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final invitation = _invitation;
    // Desktop systems have nothing to share with.
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.windows)) {
      return _copy(context, invitation.text!, 'Invitation copied');
    }
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: invitation.text,
          subject: invitation.subject,
          // Browsers without a share sheet would open an email otherwise.
          mailToFallbackEnabled: false,
          // iPads show the sheet as a popover next to the button.
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } on Object catch (e) {
      // Some desktop browsers have nothing to share with.
      debugPrint('Share: $e');
      if (context.mounted) {
        await _copy(context, invitation.text!, 'Invitation copied');
      }
    }
  }

  Future<void> _copy(BuildContext context, String text, String message) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      // Browsers may refuse. Then the player has to do it by hand.
      message = 'Copying is blocked here. Send this: $text';
    }
    if (context.mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Panel(
      child: Column(
        children: [
          if (code.isNotEmpty) ...[
            Text('Room code', style: Type.overline),
            const SizedBox(height: Gap.xs),
            Semantics(
              label: 'Room code ${code.split('').join(' ')}',
              excludeSemantics: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SelectableText(
                  code,
                  key: const Key('lobby-code'),
                  style: Type.figure.copyWith(
                    fontSize: 46,
                    letterSpacing: 7,
                    color: Brand.brassHi,
                  ),
                ),
              ),
            ),
            const SizedBox(height: Gap.xs),
            _OnlineLine(online, problem),
            const SizedBox(height: Gap.l),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    'Copy',
                    icon: Icons.copy_rounded,
                    onTap: () => _copy(context, code, 'Code copied'),
                  ),
                ),
                const SizedBox(width: Gap.m),
                Expanded(
                  child: Builder(
                    builder: (context) => AppButton(
                      kIsWeb ? 'Share link' : 'Share',
                      icon: Icons.ios_share_rounded,
                      onTap: () => _share(context),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (online == OnlineState.off)
            const Note(
              'This room is only for friends on the same Wi-Fi.',
              icon: Icons.wifi_rounded,
            )
          else
            _OnlineLine(online, problem),
          if (addresses.isNotEmpty) ...[
            const SizedBox(height: Gap.l),
            const Divider(),
            const SizedBox(height: Gap.m),
            Text(
              'On the same Wi-Fi the game shows up by itself. If it does not, '
              'friends can type in this address:',
              style: text.bodySmall,
            ),
            const SizedBox(height: Gap.xs),
            for (final address in addresses)
              Pressable(
                onTap: () => _copy(context, address, 'Address copied'),
                label: 'Copy the address $address',
                builder: (context, state) => SizedBox(
                  height: 44,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        address,
                        style: Type.figure.copyWith(
                          fontSize: 20,
                          color: state.active ? Brand.brassHi : Brand.text,
                        ),
                      ),
                      const SizedBox(width: Gap.s),
                      Icon(Icons.copy_rounded, size: 18, color: Brand.mist),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _OnlineLine extends StatelessWidget {
  const _OnlineLine(this.state, this.problem);
  final OnlineState state;
  final String problem;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = switch (state) {
      OnlineState.off => (Icons.wifi_rounded, Brand.mist, 'Wi-Fi only'),
      OnlineState.connecting => (
        Icons.sync_rounded,
        Brand.mist,
        'Connecting to the internet',
      ),
      OnlineState.ready => (
        Icons.check_circle_rounded,
        Brand.good,
        'Friends can join from anywhere',
      ),
      OnlineState.failed => (
        Icons.error_rounded,
        Brand.danger,
        '${problem.isEmpty ? 'Internet play is not available.' : problem} '
            'Still trying.',
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: Type.caption.copyWith(color: color, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _Rules extends StatelessWidget {
  const _Rules(this.config);
  final RoomRules config;

  @override
  Widget build(BuildContext context) {
    final rules = GameUi.of(config.game).details(config);
    final text = Theme.of(context).textTheme;
    return Panel(
      child: Column(
        children: [
          for (final (name, value) in rules)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: text.bodyMedium!.copyWith(color: Brand.mist),
                    ),
                  ),
                  Text(value, style: text.labelLarge),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Players extends StatelessWidget {
  const _Players({
    required this.lobby,
    required this.me,
    required this.onRemove,
  });

  final LobbyState lobby;
  final String me;

  /// Null for guests.
  final ValueChanged<PlayerInfo>? onRemove;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.fromLTRB(Gap.l, Gap.s, Gap.s, Gap.s),
    child: Column(
      children: [
        for (final player in lobby.players) _row(context, player),
        for (var i = lobby.players.length; i < lobby.config.maxSeats; i++)
          const _FreeSeat(),
      ],
    ),
  );

  Widget _row(BuildContext context, LobbyPlayer player) {
    final info = player.info;
    final text = Theme.of(context).textTheme;
    final you = info.id == me;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Row(
        children: [
          Avatar(
            info.avatar,
            size: 46,
            ring: you ? Brand.brass : Brand.line,
            ringWidth: 2,
          ),
          const SizedBox(width: Gap.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  you ? '${info.name} (you)' : info.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
                Text(
                  !player.connected
                      ? 'Reconnecting'
                      : player.isHost
                      ? 'Host'
                      : info.isBot
                      ? 'Bot, ${BotProfile.byId(info.avatar)?.title ?? ''}'
                      : 'Ready',
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
          if (onRemove != null && !you)
            AppIconButton(
              Icons.close_rounded,
              label: 'Remove ${info.name}',
              color: Brand.mist,
              onTap: () => onRemove!(info),
            ),
        ],
      ),
    );
  }
}

class _FreeSeat extends StatelessWidget {
  const _FreeSeat();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Brand.line, width: 1.5),
          ),
          child: Icon(Icons.chair_alt_rounded, color: Brand.line),
        ),
        const SizedBox(width: Gap.m),
        Text('Free seat', style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}
