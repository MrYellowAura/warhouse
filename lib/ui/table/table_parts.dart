import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../game/game_session.dart';
import '../../services/haptics.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/layout.dart';
import '../widgets/pressable.dart';
import 'emotes.dart';

// What the tables of all games have in common.

/// One line of a table's menu.
class MenuItem extends StatelessWidget {
  const MenuItem(
    this.icon,
    this.title, {
    super.key,
    required this.onTap,
    this.detail,
    this.color,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Color? color;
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
          Icon(icon, color: color ?? Brand.text, size: 24),
          const SizedBox(width: Gap.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge!
                      .copyWith(color: color ?? Brand.text, fontSize: 16),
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

class RoomCodeItem extends StatelessWidget {
  const RoomCodeItem(this.code, {super.key});
  final String code;

  @override
  Widget build(BuildContext context) => MenuItem(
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

/// Lets the player pick a reaction.
Future<void> showEmotePicker(
  BuildContext context,
  void Function(Emote emote) onPick,
) => showSidePanel<void>(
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
              onPick(emote);
              Navigator.of(context).pop();
            },
            label: emote.text,
            sound: false,
            focusRadius: 24,
            builder: (context, state) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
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

/// A message that covers the table until something changes.
class TableNotice extends StatelessWidget {
  const TableNotice({
    super.key,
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

/// Whether the session has a link that can still be used.
extension SessionLink on GameSession {
  bool get isEnded => status == SessionStatus.ended;
  bool get isReconnecting => status == SessionStatus.reconnecting;
}
