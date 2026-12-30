import 'package:flutter/material.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/game_config.dart';
import '../../core/table_view.dart';
import '../format.dart';
import '../screens/how_to_play_screen.dart';
import '../screens/settings_screen.dart';
import '../widgets/asset_image.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/game_config_editor.dart';
import 'table_controller.dart';
import 'table_parts.dart';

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
            style: Type.figure.copyWith(fontSize: 17 * scale),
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
        if (session.roomCode.isNotEmpty) RoomCodeItem(session.roomCode),
        if (session.isHost && !view.gameOver)
          MenuItem(
            view.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            view.paused ? 'Resume' : 'Pause the game',
            detail: session.isMultiplayer ? 'For everybody' : null,
            onTap: () => then(() => session.setPaused(!view.paused)),
          ),
        if (hero != null && !hero.busted && !view.gameOver)
          MenuItem(
            hero.sittingOut ? Icons.event_seat_rounded : Icons.coffee_rounded,
            hero.sittingOut ? "I'm back" : 'Sit out',
            detail: hero.sittingOut
                ? null
                : view.config.format == GameFormat.tournament
                ? 'Your hands are folded until you return'
                : 'Skip hands until you return',
            onTap: () => then(() => session.setSittingOut(!hero.sittingOut)),
          ),
        MenuItem(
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
        MenuItem(
          Icons.menu_book_rounded,
          'How to play',
          onTap: () => then(() => table.push(const HowToPlayScreen())),
        ),
        MenuItem(
          Icons.settings_rounded,
          'Settings',
          onTap: () => then(() => table.push(const SettingsScreen())),
        ),
        MenuItem(
          Icons.logout_rounded,
          'Leave the table',
          color: Brand.danger,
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
                    color: Brand.danger,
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
