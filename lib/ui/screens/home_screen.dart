import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../services/profile.dart';
import '../../services/saved_game.dart';
import '../table/table_game.dart';
import '../table/table_screen.dart';
import '../widgets/asset_image.dart';
import '../widgets/buttons.dart';
import '../widgets/game_config_editor.dart';
import '../widgets/home_scene.dart';
import '../widgets/poster_card.dart';
import '../widgets/pressable.dart';
import 'games_screen.dart';
import 'how_to_play_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final landscape = box.maxWidth > box.maxHeight;
          return Stack(
            fit: StackFit.expand,
            children: [
              const HomeScene(),
              SafeArea(
                child: landscape && box.maxHeight < 560
                    ? const _ShortLayout()
                    : _TallLayout(wide: box.maxWidth >= 700),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Phones in portrait, tablets and desktops.
class _TallLayout extends StatelessWidget {
  const _TallLayout({required this.wide});

  /// The choices sit side by side.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(Gap.m, Gap.s, Gap.m, 0),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _ProfileChip(),
                ),
              ),
              SizedBox(width: Gap.m),
              _SettingsButton(),
            ],
          ),
        ),
        const Expanded(flex: 5, child: _Wordmark()),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: Gap.l),
          child: _ContinueButton(),
        ),
        Expanded(
          flex: wide ? 7 : 11,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.l),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide ? 920 : 460,
                  maxHeight: wide ? 360 : 520,
                ),
                child: _Modes(
                  axis: wide ? Axis.horizontal : Axis.vertical,
                  gap: wide ? Gap.xl : Gap.l,
                ),
              ),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: Gap.m),
          child: _Links(),
        ),
      ],
    );
  }
}

/// Phones held sideways.
class _ShortLayout extends StatelessWidget {
  const _ShortLayout();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Gap.l, Gap.s, Gap.l, Gap.s),
    child: Row(
      children: [
        const Expanded(
          flex: 5,
          child: Column(
            children: [
              Align(alignment: Alignment.centerLeft, child: _ProfileChip()),
              Expanded(child: _Wordmark()),
              _ContinueButton(),
              _Links(withSettings: true),
            ],
          ),
        ),
        const SizedBox(width: Gap.l),
        const Expanded(
          flex: 8,
          child: _Modes(axis: Axis.horizontal, gap: Gap.m),
        ),
      ],
    ),
  );
}

/// Back to the single player game that was left, if there is one.
class _ContinueButton extends StatelessWidget {
  const _ContinueButton();

  void _continue(BuildContext context) {
    final saved = context.read<SavedGame>();
    final host = saved.restore();
    if (host == null) return;
    final me = context.read<Profile>().info;
    context.push(TableScreen(TableGame.continued(host, me, saved)));
  }

  @override
  Widget build(BuildContext context) {
    final view = context.watch<SavedGame>().view;
    if (view == null) return const SizedBox.shrink();
    final game = view.config.formatLabel.toLowerCase();
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.m),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: AppButton(
          'Continue $game, hand ${view.handNumber}',
          icon: Icons.play_arrow_rounded,
          kind: ButtonKind.primary,
          expand: true,
          onTap: () => _continue(context),
        ),
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      header: true,
      label: 'War House, poker, blackjack and The Truce',
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 230),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FittedBox(
              child: AssetPicture(
                Brand.isDark
                    ? 'assets/brand/wordmark.webp'
                    : 'assets/brand/wordmark_light.webp',
                width: 480,
                height: 144,
                fallback: FittedBox(
                  child: Text(
                    'War House',
                    style: Theme.of(context).textTheme.displayLarge!
                        .copyWith(color: Brand.brassHi),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Modes extends StatelessWidget {
  const _Modes({required this.axis, required this.gap});
  final Axis axis;
  final double gap;

  @override
  Widget build(BuildContext context) => Flex(
    direction: axis,
    spacing: gap,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: PosterCard(
          title: 'Single player',
          picture: 'assets/ui/mode_single.webp',
          icon: Icons.person_rounded,
          onTap: () => context.push(const GamesScreen.single()),
        ),
      ),
      Expanded(
        child: PosterCard(
          title: 'Multiplayer',
          picture: 'assets/ui/mode_multi.webp',
          icon: Icons.groups_rounded,
          onTap: () => context.push(const GamesScreen.multiplayer()),
        ),
      ),
    ],
  );
}

class _ProfileChip extends StatelessWidget {
  const _ProfileChip();

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<Profile>();
    return Pressable(
      onTap: () => context.push(const ProfileScreen()),
      label: 'Profile, ${profile.name}',
      focusRadius: 28,
      builder: (context, state) => Container(
        padding: const EdgeInsets.fromLTRB(5, 5, 16, 5),
        decoration: BoxDecoration(
          color: Brand.slate.withValues(alpha: state.active ? 1 : 0.8),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Brand.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Avatar(profile.avatar, size: 40, ring: Brand.brass),
            const SizedBox(width: Gap.s),
            Flexible(
              child: Text(
                profile.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsButton extends StatelessWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context) => AppIconButton(
    Icons.settings_rounded,
    label: 'Settings',
    filled: true,
    onTap: () => context.push(const SettingsScreen()),
  );
}

class _Links extends StatelessWidget {
  const _Links({this.withSettings = false});
  final bool withSettings;

  @override
  Widget build(BuildContext context) {
    final links = [
      (
        Icons.menu_book_rounded,
        'How to play',
        () => context.push(const HowToPlayScreen()),
      ),
      (
        Icons.bar_chart_rounded,
        'Stats',
        () => context.push(const StatsScreen()),
      ),
      if (withSettings)
        (
          Icons.settings_rounded,
          'Settings',
          () => context.push(const SettingsScreen()),
        ),
    ];
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (icon, label, open) in links)
            AppButton(
              label,
              icon: icon,
              kind: ButtonKind.quiet,
              height: kTouchTarget,
              onTap: open,
            ),
        ],
      ),
    );
  }
}
