import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/table_view.dart';
import '../format.dart';
import '../widgets/asset_image.dart';
import '../widgets/buttons.dart';
import '../widgets/layout.dart';
import 'table_controller.dart';

/// The result of the game, on top of the table.
class Finale extends StatelessWidget {
  const Finale({
    super.key,
    required this.controller,
    required this.onLeave,
    required this.onPlayAgain,
  });

  final TableController controller;
  final VoidCallback onLeave;

  /// Null for guests, who have to wait for the host.
  final VoidCallback? onPlayAgain;

  @override
  Widget build(BuildContext context) {
    final view = controller.view;
    final session = controller.session;
    final place = controller.heroPlace;
    final won = place == 1;
    final text = Theme.of(context).textTheme;
    final leader = view.standings.firstOrNull;

    final headline = switch (place) {
      1 when controller.isTournament => 'You won the tournament',
      1 => 'You won the game',
      final p? => 'You finished ${ordinal(p)}',
      null => 'Game over',
    };
    final detail = switch (place) {
      1 => 'Every chip on the table is yours.',
      _ when view.gameOver && leader != null =>
        '${leader.player.name} takes it all.',
      _ => 'The others are still playing.',
    };
    // Starting over would throw the remaining friends out of their game.
    final canPlayAgain =
        onPlayAgain != null && (view.gameOver || !session.isMultiplayer);

    final buttons = [
      if (canPlayAgain)
        AppButton(
          'Play again',
          key: const Key('play-again'),
          kind: ButtonKind.primary,
          expand: true,
          onTap: onPlayAgain,
        )
      else if (view.gameOver)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.s),
          child: Text(
            'Waiting for the host to start another game.',
            textAlign: TextAlign.center,
            style: text.labelLarge,
          ),
        ),
      if (!view.gameOver)
        AppButton(
          'Keep watching',
          kind: canPlayAgain ? ButtonKind.secondary : ButtonKind.primary,
          expand: true,
          onTap: controller.dismissFinale,
        ),
      AppButton('Back to menu', expand: true, onTap: onLeave),
    ];

    final summary = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (won)
          const AssetPicture(
            'assets/ui/trophy.webp',
            width: 150,
            height: 150,
            fallback: Icon(
              Icons.emoji_events_rounded,
              size: 110,
              color: Brand.brass,
            ),
          )
        else if (view.hero case final hero?)
          Avatar(hero.player.avatar, size: 92, ring: Brand.brass, ringWidth: 3),
        const SizedBox(height: Gap.m),
        Semantics(
          liveRegion: true,
          child: Text(
            headline,
            textAlign: TextAlign.center,
            style: text.headlineLarge!.copyWith(color: Brand.brassHi),
          ),
        ),
        const SizedBox(height: Gap.xs),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: text.bodyMedium!.copyWith(color: Brand.mist),
        ),
        const SizedBox(height: Gap.l),
        for (final (i, b) in buttons.indexed) ...[
          if (i > 0) const SizedBox(height: Gap.s),
          b,
        ],
      ],
    );

    return ColoredBox(
      color: const Color(0xEB081013),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth > box.maxHeight && box.maxWidth >= 600;
            final standings = _Standings(view.standings, hero: view.hero);
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Gap.l),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 820 : 420),
                  child: wide
                      ? Row(
                          children: [
                            Expanded(child: summary),
                            const SizedBox(width: Gap.xxl),
                            Expanded(child: standings),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            summary,
                            const SizedBox(height: Gap.xl),
                            standings,
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Standings extends StatelessWidget {
  const _Standings(this.standings, {required this.hero});
  final List<Standing> standings;
  final SeatView? hero;

  @override
  Widget build(BuildContext context) {
    if (standings.isEmpty) return const SizedBox.shrink();
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: Gap.s),
      child: Column(
        children: [
          for (final s in standings)
            Container(
              color: s.player.id == hero?.player.id
                  ? const Color(0xFF26352F)
                  : null,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 42,
                    child: Text(
                      ordinal(s.place),
                      style: Type.number.copyWith(
                        fontSize: 18,
                        color: s.place == 1 ? Brand.brassHi : Brand.mist,
                      ),
                    ),
                  ),
                  Avatar(
                    s.player.avatar,
                    size: 38,
                    ring: s.place == 1 ? Brand.brass : Brand.line,
                  ),
                  const SizedBox(width: Gap.m),
                  Expanded(
                    child: Text(
                      s.player.id == hero?.player.id
                          ? '${s.player.name} (you)'
                          : s.player.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
