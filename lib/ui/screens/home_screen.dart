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
import '../widgets/pressable.dart';
import 'how_to_play_screen.dart';
import 'multiplayer_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';
import 'single_player_screen.dart';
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
              AssetPicture(
                landscape
                    ? 'assets/ui/home_landscape.webp'
                    : 'assets/ui/home_portrait.webp',
                fit: BoxFit.cover,
                fallback: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.4),
                      radius: 1.1,
                      colors: [Color(0xFF15353A), Brand.night],
                    ),
                  ),
                ),
              ),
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

  /// The two modes sit side by side.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final cards = [
      Expanded(child: _ModeCard.single(context, tall: wide)),
      SizedBox(width: wide ? Gap.l : 0, height: Gap.m),
      Expanded(child: _ModeCard.multi(context, tall: wide)),
    ];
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
          flex: wide ? 7 : 8,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.l),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide ? 820 : 460,
                  maxHeight: wide ? 380 : 420,
                ),
                child: wide ? Row(children: cards) : Column(children: cards),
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
        Expanded(
          flex: 6,
          child: Column(
            children: [
              Expanded(child: _ModeCard.single(context)),
              const SizedBox(height: Gap.m),
              Expanded(child: _ModeCard.multi(context)),
            ],
          ),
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
      label: "Velvet River, Texas Hold'em",
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 230),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FittedBox(
              child: AssetPicture(
                'assets/brand/wordmark.webp',
                width: 480,
                height: 144,
                fallback: FittedBox(
                  child: Text(
                    'Velvet River',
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

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.detail,
    required this.image,
    required this.icon,
    required this.onTap,
    required this.tall,
  });

  _ModeCard.single(BuildContext context, {bool tall = false})
    : this(
        title: 'Single player',
        detail: 'Pick your opponents and make your own rules',
        image: 'assets/ui/mode_single.webp',
        icon: Icons.person_rounded,
        tall: tall,
        onTap: () => context.push(const SinglePlayerScreen()),
      );

  _ModeCard.multi(BuildContext context, {bool tall = false})
    : this(
        title: 'Multiplayer',
        detail: 'Host or join friends, nearby or far away',
        image: 'assets/ui/mode_multi.webp',
        icon: Icons.groups_rounded,
        tall: tall,
        onTap: () => context.push(const MultiplayerScreen()),
      );

  final String title;
  final String detail;
  final String image;
  final IconData icon;
  final VoidCallback onTap;

  /// Picture above the text instead of beside it.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final picture = AssetPicture(
      image,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      fallback: Center(child: Icon(icon, size: 56, color: Brand.brass)),
    );
    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(title, style: text.headlineMedium),
              ),
            ),
            const SizedBox(width: Gap.xs),
            const Icon(
              Icons.chevron_right_rounded,
              color: Brand.brass,
              size: 28,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Flexible(
          child: Text(
            detail,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: text.bodyMedium!.copyWith(
              color: const Color(0xFFB9C7C8),
              height: 1.3,
            ),
          ),
        ),
      ],
    );
    return Pressable(
      onTap: onTap,
      label: '$title. $detail',
      focusRadius: 20,
      builder: (context, state) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xF0142228),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: state.active
                ? Brand.brass
                : Brand.brass.withValues(alpha: 0.35),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: state.active ? 0.6 : 0.45),
              blurRadius: state.active ? 26 : 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: tall
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: picture),
                  Padding(padding: const EdgeInsets.all(Gap.l), child: caption),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 9, child: picture),
                  Expanded(
                    flex: 11,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Gap.l,
                        vertical: Gap.s,
                      ),
                      child: caption,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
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
