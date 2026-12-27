import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/game_config.dart';
import '../../net/multiplayer.dart';
import '../../services/game_setup.dart';
import '../../services/profile.dart';
import '../../services/settings.dart';
import '../widgets/buttons.dart';
import '../widgets/controls.dart';
import '../widgets/dialogs.dart';
import '../widgets/game_config_editor.dart';
import '../widgets/layout.dart';
import 'lobby_screen.dart';

const _maxRoomName = 28;

/// Sets up a room before opening it.
class HostScreen extends StatefulWidget {
  const HostScreen({super.key});

  @override
  State<HostScreen> createState() => _HostScreenState();
}

class _HostScreenState extends State<HostScreen> {
  late final TextEditingController _name;
  late GameConfig _config;
  late bool _lan;
  late bool _internet;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    final last = context.read<SetupStore>().hosting;
    final owner = context.read<Profile>().name;
    _config = last.config;
    _lan = Multiplayer.lanSupported && last.lan;
    _internet = !Multiplayer.lanSupported || last.internet;
    _name = TextEditingController(
      text: last.roomName.isEmpty ? "$owner's table" : last.roomName,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _roomName {
    final name = _name.text.trim();
    return name.isEmpty ? "${context.read<Profile>().name}'s table" : name;
  }

  String? get _problem =>
      !_lan && !_internet ? 'Choose Wi-Fi, internet or both.' : _config.problem;

  Future<void> _open() async {
    setState(() => _opening = true);
    context.read<SetupStore>().saveHosting(
      config: _config,
      roomName: _name.text.trim(),
      lan: _lan,
      internet: _internet,
    );
    try {
      final room = await Multiplayer.host(
        me: context.read<Profile>().info,
        roomName: _roomName,
        config: _config,
        lan: _lan,
        internet: _internet,
        signalingUrl: context.read<Settings>().signalingUrl,
      );
      if (!mounted) {
        await room.close();
        return;
      }
      await context.replaceWith(LobbyScreen.host(room));
    } on RoomException catch (e) {
      if (!mounted) return;
      setState(() => _opening = false);
      await showAppDialog<void>(
        context,
        title: 'Could not open the room',
        child: Text(e.message),
        actions: (context) => [
          AppButton('OK', onTap: () => Navigator.of(context).pop()),
        ],
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return PageFrame(
      title: 'Host a game',
      maxWidth: 640,
      footer: Row(
        children: [
          Expanded(
            child: problem == null
                ? Text(
                    _config.summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : Note(
                    problem,
                    icon: Icons.error_outline_rounded,
                    color: Brand.garnetHi,
                  ),
          ),
          const SizedBox(width: Gap.m),
          AppButton(
            _opening ? 'Opening' : 'Open the room',
            key: const Key('open-room'),
            kind: ButtonKind.primary,
            busy: _opening,
            onTap: problem == null ? _open : null,
          ),
        ],
      ),
      child: Column(
        children: [
          const SectionTitle('Room'),
          Panel(
            child: Column(
              children: [
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(_maxRoomName),
                  ],
                  decoration: const InputDecoration(labelText: 'Room name'),
                ),
                const SizedBox(height: Gap.s),
                if (Multiplayer.lanSupported) ...[
                  ToggleRow(
                    title: 'Same Wi-Fi',
                    detail: 'Friends nearby see your game in their list',
                    value: _lan,
                    onChanged: (v) => setState(() => _lan = v),
                  ),
                  ToggleRow(
                    title: 'Internet',
                    detail: 'Friends anywhere join with a room code',
                    value: _internet,
                    onChanged: (v) => setState(() => _internet = v),
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: Gap.s),
                    child: Note(
                      'Friends join with a room code, from anywhere or from '
                      'the same Wi-Fi.',
                    ),
                  ),
              ],
            ),
          ),
          const SectionTitle('Rules'),
          Panel(
            child: GameConfigEditor(
              config: _config,
              showSeats: true,
              onChanged: (c) => setState(() => _config = c),
            ),
          ),
        ],
      ),
    );
  }
}
