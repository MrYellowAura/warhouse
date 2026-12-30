import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../core/hand_evaluator.dart';
import '../../services/stats.dart';
import '../format.dart';
import '../widgets/buttons.dart';
import '../widgets/dialogs.dart';
import '../widgets/layout.dart';
import '../widgets/playing_card.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  Future<void> _reset(BuildContext context) async {
    final stats = context.read<Stats>();
    final sure = await confirm(
      context,
      title: 'Reset statistics?',
      message: 'Everything on this page starts again from zero.',
      yes: 'Reset',
      danger: true,
    );
    if (sure) stats.reset();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Stats>();
    return PageFrame(
      title: 'Statistics',
      maxWidth: 640,
      child: Column(
        children: [
          const SectionTitle('Poker'),
          if (s.isEmpty) ...[
            const Panel(
              child: Note(
                'Play a hand or two and your results will show up here.',
                icon: Icons.bar_chart_rounded,
              ),
            ),
            const SizedBox(height: Gap.m),
          ],
          _BestHand(s.bestHand),
          const SizedBox(height: Gap.m),
          _Tiles([
            ('Hands played', Chips.full(s.handsPlayed)),
            ('Hands won', Chips.full(s.handsWon)),
            ('Win rate', '${(s.winRate * 100).toStringAsFixed(1)}%'),
            ('Biggest pot won', Chips.short(s.biggestPot)),
            ('Games played', Chips.full(s.gamesPlayed)),
            (
              'Tournaments won',
              '${Chips.full(s.tournamentsWon)} of '
                  '${Chips.full(s.tournamentsPlayed)}',
            ),
          ]),
          const SectionTitle('Blackjack'),
          _Tiles([
            ('Rounds played', Chips.full(s.blackjackRounds)),
            ('Rounds won', Chips.full(s.blackjackWins)),
            ('Blackjacks', Chips.full(s.blackjacks)),
            ('Biggest win', Chips.short(s.biggestBlackjackWin)),
            ('Duels played', Chips.full(s.duelsPlayed)),
            ('Duels won', Chips.full(s.duelsWon)),
          ]),
          const SectionTitle('The Truce'),
          _Tiles([
            ('Matches played', Chips.full(s.trucesPlayed)),
            ('Matches won', Chips.full(s.trucesWon)),
            ('Times shared', Chips.full(s.cardsShared)),
            ('Times betrayed', Chips.full(s.cardsBetrayed)),
          ]),
          const SizedBox(height: Gap.xl),
          AppButton(
            'Reset statistics',
            icon: Icons.restart_alt_rounded,
            kind: ButtonKind.quiet,
            onTap: s.isEmpty ? null : () => _reset(context),
          ),
        ],
      ),
    );
  }
}

class _BestHand extends StatelessWidget {
  const _BestHand(this.hand);
  final HandRank? hand;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Panel(
      child: Column(
        children: [
          Text('Best hand', style: Type.overline),
          const SizedBox(height: Gap.m),
          LayoutBuilder(
            builder: (context, box) {
              final width = (box.maxWidth / 5 - 8).clamp(30.0, 76.0);
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 5; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: hand == null
                          ? Opacity(
                              opacity: 0.35,
                              child: CardBackView(width: width),
                            )
                          : CardFace(hand!.best[i], width: width),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: Gap.m),
          Text(
            hand?.description ?? 'Nothing yet',
            textAlign: TextAlign.center,
            style: hand == null
                ? text.bodySmall
                : text.titleLarge!.copyWith(color: Brand.brassHi),
          ),
        ],
      ),
    );
  }
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.items);
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 520 ? 3 : 2;
      final width = (box.maxWidth - Gap.m * (columns - 1)) / columns;
      return Wrap(
        spacing: Gap.m,
        runSpacing: Gap.m,
        children: [
          for (final (label, value) in items)
            SizedBox(
              width: width,
              child: MergeSemantics(
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(label, style: Type.caption),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          value,
                          style: Type.figure.copyWith(fontSize: 26),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
