import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/cards.dart';
import '../../core/hand_evaluator.dart';
import '../widgets/layout.dart';
import '../widgets/playing_card.dart';

/// Best hand first. The leading cards make the hand, the rest are kickers.
const _rankings = [
  (HandCategory.royalFlush, 'As Ks Qs Js Ts', 5, 'Ten to ace in one suit'),
  (HandCategory.straightFlush, '9h 8h 7h 6h 5h', 5, 'Five in a row, one suit'),
  (HandCategory.fourOfAKind, 'Qc Qd Qh Qs 4d', 4, 'All four of one rank'),
  (HandCategory.fullHouse, 'Kh Ks Kd 7c 7h', 5, 'Three of a kind and a pair'),
  (HandCategory.flush, 'Ad Jd 8d 5d 2d', 5, 'Five of one suit'),
  (HandCategory.straight, '8c 7d 6s 5h 4c', 5, 'Five in a row, any suits'),
  (HandCategory.threeOfAKind, '9s 9d 9c Kh 3d', 3, 'Three of one rank'),
  (HandCategory.twoPair, 'Jh Jc 6d 6s Ac', 4, 'Two different pairs'),
  (HandCategory.pair, 'Th Td As 8c 4h', 2, 'Two of one rank'),
  (HandCategory.highCard, 'Ah Qd 9s 6c 3h', 1, 'None of the above'),
];

const _steps = [
  (
    'The goal',
    'Win chips. Either hold the best five-card hand at the end, or bet so '
        'that everyone else folds.',
  ),
  (
    'The blinds',
    'The two players after the dealer button put in the small and big blind, '
        'so there is always something to play for. The button moves on after '
        'every hand.',
  ),
  (
    'Your cards',
    'Everyone gets two cards only they can see. Then up to five shared cards '
        'land on the table: three on the flop, one on the turn, one on the '
        'river.',
  ),
  (
    'Betting',
    'There is a round of betting before the flop and after each step. Fold to '
        'give up the hand, check to pass when there is nothing to call, call '
        'to match the bet, or raise to make it bigger.',
  ),
  (
    'All-in',
    'You can never lose more than the chips in front of you. If you cannot '
        'cover a bet you may still call with everything, and play for the '
        'part of the pot you matched.',
  ),
  (
    'The showdown',
    'After the last round the remaining players show their cards. The best '
        'five out of seven win. Equal hands share the pot, and suits never '
        'break a tie.',
  ),
];

const _terms = [
  ('Ante', 'A small bet everyone pays before the cards are dealt.'),
  ('Heads-up', 'A game or a pot between two players.'),
  ('Kicker', 'A side card that decides between otherwise equal hands.'),
  ('No limit', 'You may bet everything you have at any time.'),
  ('Pot limit', 'The most you may raise is the size of the pot.'),
  ('Fixed limit', 'Bets have a set size, which doubles on the turn.'),
];

class HowToPlayScreen extends StatelessWidget {
  const HowToPlayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final rules = Column(
      children: [
        const SectionTitle('How a hand works'),
        Panel(
          child: Column(
            children: [
              for (final (i, (title, text)) in _steps.indexed)
                _Step(number: i + 1, title: title, text: text),
            ],
          ),
        ),
        const SectionTitle('Words to know'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (term, meaning) in _terms)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text.rich(
                    TextSpan(
                      text: '$term.  ',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Brand.brassHi,
                      ),
                      children: [
                        TextSpan(
                          text: meaning,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    final hands = Column(
      children: [
        const SectionTitle('Hands, best first'),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: Gap.s),
          child: Column(
            children: [
              for (final (category, cards, made, detail) in _rankings)
                _Ranking(
                  title: category.label,
                  detail: detail,
                  cards: PlayingCard.parseAll(cards),
                  made: made,
                ),
            ],
          ),
        ),
      ],
    );
    return PageFrame(
      title: 'How to play',
      maxWidth: wide ? 1080 : 640,
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: rules),
                const SizedBox(width: Gap.xl),
                Expanded(child: hands),
              ],
            )
          : Column(children: [hands, rules]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.text});

  final int number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.s),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '$number',
              style: Type.number.copyWith(fontSize: 26, color: Brand.brass),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: theme.bodyMedium!.copyWith(
                    color: const Color(0xFFC3CFCF),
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

class _Ranking extends StatelessWidget {
  const _Ranking({
    required this.title,
    required this.detail,
    required this.cards,
    required this.made,
  });

  final String title;
  final String detail;
  final List<PlayingCard> cards;

  /// How many of [cards] make the hand.
  final int made;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: 7),
      child: Row(
        children: [
          Expanded(
            flex: 9,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleSmall),
                Text(detail, style: text.bodySmall!.copyWith(height: 1.25)),
              ],
            ),
          ),
          const SizedBox(width: Gap.s),
          Expanded(
            flex: 11,
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = (box.maxWidth / 5 - 3).clamp(20.0, 46.0);
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      for (final (i, card) in cards.indexed)
                        Padding(
                          padding: const EdgeInsets.only(left: 3),
                          child: Opacity(
                            opacity: i < made ? 1 : 0.38,
                            child: CardFace(card, width: width),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
