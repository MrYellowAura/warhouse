import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/bots/bot_profile.dart';
import '../../core/game_config.dart';
import '../../services/game_setup.dart';
import '../../services/profile.dart';
import '../../services/saved_game.dart';
import '../format.dart';
import '../table/table_screen.dart';
import '../widgets/asset_image.dart';
import '../widgets/bot_card.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/game_config_editor.dart';
import '../widgets/layout.dart';
import '../widgets/pressable.dart';

class _Preset {
  const _Preset(this.title, this.detail, this.icon, this.setup);
  final String title;
  final String detail;
  final IconData icon;
  final GameSetup setup;
}

const _presets = [
  _Preset(
    'Casual',
    'Five easy-going opponents, deep stacks',
    Icons.local_cafe_rounded,
    GameSetup(
      config: GameConfig(startingStack: 2000, turnSeconds: 0),
      bots: ['finn', 'tilly', 'biscuit', 'rocco', 'bruno'],
    ),
  ),
  _Preset(
    'Sit & Go',
    'Six-player tournament, blinds rise every 8 hands',
    Icons.emoji_events_rounded,
    GameSetup(
      config: GameConfig(
        format: GameFormat.tournament,
        startingStack: 1500,
        handsPerLevel: 8,
      ),
      bots: ['olive', 'rocco', 'vera', 'bruno', 'magnus'],
    ),
  ),
  _Preset(
    'High stakes',
    'Heads-up with the Duchess, no second chances',
    Icons.diamond_rounded,
    GameSetup(
      config: GameConfig(
        startingStack: 100000,
        smallBlind: 500,
        bigBlind: 1000,
        turnSeconds: 20,
        allowRebuy: false,
      ),
      bots: ['duchess'],
    ),
  ),
  _Preset(
    'Full ring',
    'Nine players, quick and unpredictable',
    Icons.groups_rounded,
    GameSetup(
      config: GameConfig(speed: GameSpeed.fast),
      bots: [
        'finn', 'olive', 'rocco', 'vera', //
        'bruno', 'magnus', 'silas', 'tilly',
      ],
    ),
  ),
];

class SinglePlayerScreen extends StatefulWidget {
  const SinglePlayerScreen({super.key});

  @override
  State<SinglePlayerScreen> createState() => _SinglePlayerScreenState();
}

class _SinglePlayerScreenState extends State<SinglePlayerScreen> {
  late GameSetup _setup = context.read<SetupStore>().single;

  void _update(GameSetup setup) => setState(() => _setup = setup);

  void _toggle(String id) {
    final bots = [..._setup.bots];
    if (!bots.remove(id)) bots.add(id);
    _update(_setup.copyWith(bots: bots));
  }

  Future<void> _start() async {
    final saved = context.read<SavedGame>();
    if (saved.view case final left?) {
      final sure = await confirm(
        context,
        title: 'Start a new game?',
        message:
            'It takes the place of the ${left.config.formatLabel.toLowerCase()} '
            'you left at hand ${left.handNumber}.',
        yes: 'New game',
      );
      if (!sure || !mounted) return;
    }
    context.read<SetupStore>().single = _setup;
    context.push(
      TableScreen.singlePlayer(
        setup: _setup,
        me: context.read<Profile>().info,
        saved: saved,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final rules = Column(
      children: [
        const SectionTitle('Rules'),
        Panel(
          child: GameConfigEditor(
            config: _setup.config,
            onChanged: (c) => _update(_setup.copyWith(config: c)),
          ),
        ),
      ],
    );
    final opponents = _Opponents(
      selected: _setup.bots,
      columns: wide || MediaQuery.sizeOf(context).width < 620 ? 1 : 2,
      onToggle: _toggle,
      onSurprise: () => _update(
        _setup.copyWith(
          bots: GameSetup.randomBots(
            _setup.bots.isEmpty ? 5 : _setup.bots.length,
          ),
        ),
      ),
    );
    return PageFrame(
      title: 'Single player',
      maxWidth: wide ? 1080 : 720,
      footer: _Footer(setup: _setup, onStart: _start),
      child: Column(
        children: [
          const SectionTitle('Quick start'),
          _Presets(current: _setup, onPick: _update),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: opponents),
                const SizedBox(width: Gap.xl),
                Expanded(child: rules),
              ],
            )
          else ...[
            opponents,
            rules,
          ],
        ],
      ),
    );
  }
}

class _Presets extends StatelessWidget {
  const _Presets({required this.current, required this.onPick});

  final GameSetup current;
  final ValueChanged<GameSetup> onPick;

  bool _matches(GameSetup preset) =>
      preset.config.copyWith(maxSeats: current.config.maxSeats) ==
          current.config &&
      preset.bots.toSet().containsAll(current.bots) &&
      preset.bots.length == current.bots.length;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 860 ? 4 : 2;
        return _Grid(
          columns: columns,
          children: [
            for (final preset in _presets)
              Pressable(
                onTap: () => onPick(preset.setup),
                selected: _matches(preset.setup),
                label: '${preset.title}. ${preset.detail}',
                focusRadius: 16,
                builder: (context, state) {
                  final on = _matches(preset.setup);
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(Gap.m),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: on
                          ? const Color(0xFF26352F)
                          : state.active
                          ? Brand.slateHi
                          : Brand.slate,
                      border: Border.all(
                        color: on ? Brand.brass : Brand.slateHi,
                        width: on ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(preset.icon, color: Brand.brass, size: 24),
                        const SizedBox(height: Gap.s),
                        Text(
                          preset.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          preset.detail,
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(height: 1.3),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _Opponents extends StatelessWidget {
  const _Opponents({
    required this.selected,
    required this.columns,
    required this.onToggle,
    required this.onSurprise,
  });

  final List<String> selected;
  final int columns;
  final ValueChanged<String> onToggle;
  final VoidCallback onSurprise;

  @override
  Widget build(BuildContext context) {
    final full = selected.length >= GameSetup.maxBots;
    return Column(
      children: [
        SectionTitle(
          'Opponents (${selected.length} of ${GameSetup.maxBots})',
          trailing: AppButton(
            'Surprise me',
            icon: Icons.casino_rounded,
            kind: ButtonKind.quiet,
            height: 44,
            onTap: onSurprise,
          ),
        ),
        _Grid(
          columns: columns,
          children: [
            for (final bot in BotProfile.all)
              BotCard(
                bot: bot,
                selected: selected.contains(bot.id),
                onTap: full && !selected.contains(bot.id)
                    ? null
                    : () => onToggle(bot.id),
              ),
          ],
        ),
      ],
    );
  }
}

/// Equal columns whose rows are as tall as their tallest cell.
class _Grid extends StatelessWidget {
  const _Grid({required this.columns, required this.children});
  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < children.length; i += columns)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : Gap.m),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: Gap.m),
                  Expanded(
                    child: i + c < children.length
                        ? children[i + c]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ),
    ],
  );
}

class _Footer extends StatelessWidget {
  const _Footer({required this.setup, required this.onStart});
  final GameSetup setup;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final problem = setup.problem;
    final text = Theme.of(context).textTheme;
    final config = setup.config;
    return Row(
      children: [
        Expanded(
          child: problem != null
              ? Note(
                  problem,
                  icon: Icons.error_outline_rounded,
                  color: Brand.garnetHi,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _FaceRow(setup.bots),
                    const SizedBox(height: 4),
                    Text(
                      '${config.formatLabel}, blinds ${config.blindsLabel}, '
                      '${Chips.short(config.startingStack)} chips',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  ],
                ),
        ),
        const SizedBox(width: Gap.m),
        AppButton(
          'Deal me in',
          kind: ButtonKind.primary,
          onTap: problem == null ? onStart : null,
        ),
      ],
    );
  }
}

class _FaceRow extends StatelessWidget {
  const _FaceRow(this.ids);
  final List<String> ids;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 28,
    child: Stack(
      children: [
        for (final (i, id) in ids.indexed)
          Positioned(left: i * 19.0, child: Avatar(id, size: 28)),
      ],
    ),
  );
}
