import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/game_config.dart';
import '../../core/table_view.dart';
import '../../game/table_session.dart';
import '../../services/haptics.dart';
import '../format.dart';
import '../screens/how_to_play_screen.dart';
import '../screens/settings_screen.dart';
import '../widgets/asset_image.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/game_config_editor.dart';
import '../widgets/pressable.dart';
import 'emotes.dart';
import 'table_controller.dart';

/// Blinds, ante and when they go up.
class BlindsInfo extends StatelessWidget {
  const BlindsInfo(
    this.view, {
    super.key,
    required this.centred,
    this.scale = 1,
  });

  final TableView view;
  final bool centred;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final hands = view.handsToNextLevel;
    final rising = hands > 0;
    final detail = [
      if (view.ante > 0) 'Ante ${Chips.compact(view.ante)}',
      if (rising)
        hands == 1 ? 'Up next hand' : 'Up in $hands hands'
      else if (view.handNumber > 0)
        'Hand ${view.handNumber}',
    ];
    return Semantics(
      container: true,
      label: [
        'Blinds ${view.smallBlind} and ${view.bigBlind}',
        if (rising) 'level ${view.level + 1}',
        ...detail,
      ].join(', '),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: centred
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            '${Chips.compact(view.smallBlind)} / ${Chips.compact(view.bigBlind)}',
            style: Type.number.copyWith(fontSize: 17 * scale),
          ),
          for (final line in centred ? [detail.join('  ·  ')] : detail)
            Text(
              line,
              maxLines: 1,
              style: Type.caption.copyWith(fontSize: 12 * scale, height: 1.2),
            ),
        ],
      ),
    );
  }
}

/// The table's menu. [onLeave] asks before it leaves.
Future<void> showTableMenu(
  BuildContext context, {
  required TableController controller,
  required VoidCallback onLeave,
}) => showSidePanel<void>(
  context,
  title: 'Menu',
  builder: (panel) => ListenableBuilder(
    listenable: controller,
    builder: (_, _) =>
        _Menu(controller: controller, table: context, onLeave: onLeave),
  ),
);

class _Menu extends StatelessWidget {
  const _Menu({
    required this.controller,
    required this.table,
    required this.onLeave,
  });

  final TableController controller;

  /// The table screen's context, which outlives the panel.
  final BuildContext table;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final session = controller.session;
    final view = controller.view;
    final hero = view.hero;

    void then(VoidCallback action) {
      Navigator.of(context).pop();
      action();
    }

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (session.roomCode.isNotEmpty) _RoomCode(session.roomCode),
        if (session.isHost && !view.gameOver)
          _Item(
            view.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            view.paused ? 'Resume' : 'Pause the game',
            detail: session.isMultiplayer ? 'For everybody' : null,
            onTap: () => then(() => session.setPaused(!view.paused)),
          ),
        if (hero != null && !hero.busted && !view.gameOver)
          _Item(
            hero.sittingOut ? Icons.event_seat_rounded : Icons.coffee_rounded,
            hero.sittingOut ? "I'm back" : 'Sit out',
            detail: hero.sittingOut
                ? null
                : view.config.format == GameFormat.tournament
                ? 'Your hands are folded until you return'
                : 'Skip hands until you return',
            onTap: () => then(() => session.setSittingOut(!hero.sittingOut)),
          ),
        _Item(
          Icons.groups_rounded,
          'Players',
          detail: session.isHost && session.isMultiplayer
              ? 'See everybody, or remove someone'
              : null,
          onTap: () => then(
            () => showSidePanel<void>(
              table,
              title: 'Players',
              builder: (_) => ListenableBuilder(
                listenable: controller,
                builder: (_, _) => _Players(controller),
              ),
            ),
          ),
        ),
        _Item(
          Icons.menu_book_rounded,
          'How to play',
          onTap: () => then(() => table.push(const HowToPlayScreen())),
        ),
        _Item(
          Icons.settings_rounded,
          'Settings',
          onTap: () => then(() => table.push(const SettingsScreen())),
        ),
        _Item(
          Icons.logout_rounded,
          'Leave the table',
          color: Brand.garnetHi,
          onTap: () => then(onLeave),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Text(view.config.summary, style: Type.caption),
        ),
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(
    this.icon,
    this.title, {
    required this.onTap,
    this.detail,
    this.color = Brand.ivory,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: detail == null ? title : '$title. $detail',
    scaleOnPress: false,
    builder: (context, state) => Container(
      color: state.active ? Brand.slateHi : Brand.slate,
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: Gap.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge!
                      .copyWith(color: color, fontSize: 16),
                ),
                if (detail != null) Text(detail!, style: Type.caption),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _RoomCode extends StatelessWidget {
  const _RoomCode(this.code);
  final String code;

  @override
  Widget build(BuildContext context) => _Item(
    Icons.vpn_key_rounded,
    'Room code $code',
    detail: 'Tap to copy',
    color: Brand.brassHi,
    onTap: () {
      Clipboard.setData(ClipboardData(text: code)).ignore();
      Navigator.of(context).pop();
      showMessage(context, 'Code copied');
    },
  );
}

class _Players extends StatelessWidget {
  const _Players(this.controller);
  final TableController controller;

  @override
  Widget build(BuildContext context) {
    final view = controller.view;
    final session = controller.session;
    final canRemove = session.isHost && session.isMultiplayer;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 16),
      children: [
        for (final seat in view.seats.nonNulls)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Avatar(seat.player.avatar, size: 44),
                const SizedBox(width: Gap.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        seat.index == view.heroSeat
                            ? '${seat.player.name} (you)'
                            : seat.player.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      Text(
                        [
                          '${Chips.full(seat.stack)} chips',
                          if (!seat.connected) 'offline',
                          if (seat.sittingOut) 'away',
                        ].join(', '),
                        style: Type.caption,
                      ),
                    ],
                  ),
                ),
                if (canRemove && seat.index != view.heroSeat)
                  AppIconButton(
                    Icons.person_remove_rounded,
                    label: 'Remove ${seat.player.name}',
                    color: Brand.garnetHi,
                    onTap: () => _remove(context, seat),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _remove(BuildContext context, SeatView seat) async {
    final sure = await confirm(
      context,
      title: 'Remove ${seat.player.name}?',
      message: 'They lose their seat and their chips.',
      yes: 'Remove',
      danger: true,
    );
    // Somebody else could be sitting there by now.
    if (sure &&
        controller.view.seats[seat.index]?.player.id == seat.player.id) {
      controller.session.kick(seat.index);
    }
  }
}

/// Lets the player pick a reaction.
Future<void> showEmotePicker(BuildContext context, TableController table) =>
    showSidePanel<void>(
      context,
      title: 'Reactions',
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final emote in Emote.values)
              Pressable(
                onTap: () {
                  context.read<Haptics>().light();
                  table.sendEmote(emote);
                  Navigator.of(context).pop();
                },
                label: emote.text,
                sound: false,
                focusRadius: 24,
                builder: (context, state) => Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 7,
                  ),
                  child: AnimatedScale(
                    scale: state.active ? 1.05 : 1,
                    duration: const Duration(milliseconds: 100),
                    child: EmoteBubble(emote, scale: 1.2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

/// Whether the session has a link that can still be used.
extension SessionLink on TableSession {
  bool get isEnded => status == SessionStatus.ended;
  bool get isReconnecting => status == SessionStatus.reconnecting;
}
