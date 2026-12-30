import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/room_rules.dart';
import '../../net/multiplayer.dart';
import '../../services/profile.dart';
import '../../services/settings.dart';
import '../games.dart';
import '../widgets/asset_image.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/layout.dart';
import '../widgets/pressable.dart';
import 'host_screen.dart';
import 'lobby_screen.dart';

/// Host a game, or find one to join.
class MultiplayerScreen extends StatefulWidget {
  const MultiplayerScreen({super.key, this.game, this.joinCode});

  /// The game to host. Without one this is only for joining, which works for
  /// every game.
  final GameKind? game;

  /// Fills in the room code, from an invitation link.
  final String? joinCode;

  @override
  State<MultiplayerScreen> createState() => _MultiplayerScreenState();
}

class _MultiplayerScreenState extends State<MultiplayerScreen> {
  late final _code = TextEditingController(text: widget.joinCode ?? '');
  final _address = TextEditingController();

  /// Which join is running: a code, an address or a found game.
  String? _joining;

  @override
  void dispose() {
    _code.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _join(String what, Future<JoinedRoom> Function() join) async {
    if (_joining != null) return;
    FocusScope.of(context).unfocus();
    setState(() => _joining = what);
    try {
      final room = await join();
      if (!mounted) {
        await room.leave();
        return;
      }
      setState(() => _joining = null);
      await context.push(LobbyScreen.guest(room));
    } on RoomException catch (e) {
      if (!mounted) return;
      setState(() => _joining = null);
      await showAppDialog<void>(
        context,
        title: 'Could not join',
        child: Text(e.message),
        actions: (context) => [
          AppButton('OK', onTap: () => Navigator.of(context).pop()),
        ],
      );
    }
  }

  void _joinWithCode() => _join(
    'code',
    () => Multiplayer.joinOnline(
      me: context.read<Profile>().info,
      code: _code.text,
      signalingUrl: context.read<Settings>().signalingUrl,
    ),
  );

  void _joinAddress(String address) => _join(
    address,
    () =>
        Multiplayer.joinLan(me: context.read<Profile>().info, address: address),
  );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final lan = Multiplayer.lanSupported;
    final game = widget.game;
    final code = _CodePanel(
      controller: _code,
      busy: _joining == 'code',
      onJoin: _joinWithCode,
    );
    final nearby = Column(
      children: [
        const SectionTitle('Games on this Wi-Fi'),
        _NearbyGames(joining: _joining, onJoin: _joinAddress),
        const SectionTitle('Join by address'),
        _AddressPanel(
          controller: _address,
          busy: _joining != null && _joining == _address.text.trim(),
          onJoin: () => _joinAddress(_address.text.trim()),
        ),
      ],
    );
    final left = Column(
      children: [
        if (game != null) ...[
          const SizedBox(height: Gap.s),
          _HostCard(
            game: GameUi.of(game),
            onTap: () => context.push(HostScreen(game: game)),
          ),
        ],
        const SectionTitle('Join with a room code'),
        code,
        if (!lan)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, Gap.m, 4, 0),
            child: Note(
              'The room code also works when you are on the same Wi-Fi.',
            ),
          ),
      ],
    );
    return PageFrame(
      title: game?.title ?? 'Join a game',
      maxWidth: wide && lan ? 1000 : 600,
      child: !lan
          ? left
          : wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                const SizedBox(width: Gap.xl),
                Expanded(child: nearby),
              ],
            )
          : Column(children: [left, nearby]),
    );
  }
}

class _HostCard extends StatelessWidget {
  const _HostCard({required this.game, required this.onTap});
  final GameUi game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Pressable(
      key: const Key('host-game'),
      onTap: onTap,
      label: 'Host a game',
      focusRadius: 18,
      builder: (context, state) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(Gap.l),
        decoration: BoxDecoration(
          color: state.active ? Brand.slateHi : Brand.slate,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Brand.brass.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            _GamePicture(game, width: 84),
            const SizedBox(width: Gap.l),
            Expanded(child: Text('Host a game', style: text.titleLarge)),
            Icon(Icons.add_circle_rounded, size: 34, color: Brand.brass),
          ],
        ),
      ),
    );
  }
}

/// A game's poster, small.
class _GamePicture extends StatelessWidget {
  const _GamePicture(this.game, {required this.width});
  final GameUi game;
  final double width;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: AssetPicture(
      game.picture,
      width: width,
      height: width * 0.75,
      fit: BoxFit.cover,
      decodeWidth: 240,
    ),
  );
}

class _CodePanel extends StatelessWidget {
  const _CodePanel({
    required this.controller,
    required this.busy,
    required this.onJoin,
  });

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) => Panel(
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final ready = controller.text.trim().isNotEmpty;
        return Column(
          children: [
            Semantics(
              label: 'Room code',
              child: TextField(
                key: const Key('room-code'),
                controller: controller,
                textAlign: TextAlign.center,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9 -]')),
                  LengthLimitingTextInputFormatter(16),
                  const _UpperCase(),
                ],
                style: Type.figure.copyWith(fontSize: 28, letterSpacing: 5),
                decoration: const InputDecoration(hintText: 'CODE'),
                onSubmitted: ready ? (_) => onJoin() : null,
              ),
            ),
            const SizedBox(height: Gap.m),
            AppButton(
              busy ? 'Joining' : 'Join',
              key: const Key('join-code'),
              kind: ButtonKind.primary,
              expand: true,
              busy: busy,
              onTap: ready ? onJoin : null,
            ),
          ],
        );
      },
    ),
  );
}

class _UpperCase extends TextInputFormatter {
  const _UpperCase();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

class _AddressPanel extends StatelessWidget {
  const _AddressPanel({
    required this.controller,
    required this.busy,
    required this.onJoin,
  });

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) => Panel(
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final ready = controller.text.trim().isNotEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'If the game is not listed, type the address shown on the '
              "host's screen.",
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Gap.m),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: 'Address of the game',
                    child: TextField(
                      key: const Key('lan-address'),
                      controller: controller,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        hintText: '192.168.1.20:45455',
                      ),
                      onSubmitted: ready ? (_) => onJoin() : null,
                    ),
                  ),
                ),
                const SizedBox(width: Gap.s),
                AppButton('Join', busy: busy, onTap: ready ? onJoin : null),
              ],
            ),
          ],
        );
      },
    ),
  );
}

/// Live list of the games found on the local network.
class _NearbyGames extends StatefulWidget {
  const _NearbyGames({required this.joining, required this.onJoin});

  final String? joining;
  final ValueChanged<String> onJoin;

  @override
  State<_NearbyGames> createState() => _NearbyGamesState();
}

class _NearbyGamesState extends State<_NearbyGames> {
  late final StreamSubscription<List<LanGame>> _search;
  List<LanGame> _games = const [];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _search = Multiplayer.discover().listen(
      (games) => setState(() {
        _games = games;
        _failed = false;
      }),
      onError: (Object e) {
        debugPrint('Search for games: $e');
        setState(() => _failed = true);
      },
    );
  }

  @override
  void dispose() {
    _search.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_games.isEmpty) {
      return Panel(
        child: Row(
          children: [
            AssetPicture(
              'assets/ui/empty_lan.webp',
              width: 84,
              height: 84,
              fallback: Icon(Icons.wifi_rounded, size: 40, color: Brand.mist),
            ),
            const SizedBox(width: Gap.l),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _failed ? 'Cannot search here' : 'Looking for games',
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _failed
                        ? 'Check that Wi-Fi is on, or use the address or room '
                              'code instead.'
                        : 'Games hosted on your Wi-Fi appear here by '
                              'themselves.',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (final (i, game) in _games.indexed) ...[
          if (i > 0) const SizedBox(height: Gap.s),
          _gameTile(context, game),
        ],
      ],
    );
  }

  Widget _gameTile(BuildContext context, LanGame game) {
    final text = Theme.of(context).textTheme;
    final address = '${game.address}:${game.port}';
    return Panel(
      padding: const EdgeInsets.all(Gap.m),
      child: Row(
        children: [
          _GamePicture(GameUi.of(game.game), width: 60),
          const SizedBox(width: Gap.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.roomName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium,
                ),
                Text(
                  [
                    game.hostName,
                    '${game.players} of ${game.maxSeats} players',
                    if (game.started) 'in progress',
                  ].join(', '),
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: Gap.s),
          AppButton(
            game.isFull ? 'Full' : 'Join',
            label: game.isFull
                ? '${game.roomName} is full'
                : 'Join ${game.roomName}',
            height: 44,
            kind: ButtonKind.primary,
            busy: widget.joining == address,
            onTap: game.isFull ? null : () => widget.onJoin(address),
          ),
        ],
      ),
    );
  }
}
