import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/cards.dart';
import '../../core/hand_evaluator.dart';
import '../../core/room_rules.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/playing_card.dart';

/// Best hand first. The leading cards make the hand, the rest are kickers.
const _rankings = [
  (HandCategory.royalFlush, 'As Ks Qs Js Ts', 'Ten to ace in one suit'),
  (HandCategory.straightFlush, '9h 8h 7h 6h 5h', 'Five in a row, one suit'),
  (HandCategory.fourOfAKind, 'Qc Qd Qh Qs 4d', 'All four of one rank'),
  (HandCategory.fullHouse, 'Kh Ks Kd 7c 7h', 'Three of a kind and a pair'),
  (HandCategory.flush, 'Ad Jd 8d 5d 2d', 'Five of one suit'),
  (HandCategory.straight, '8c 7d 6s 5h 4c', 'Five in a row, any suits'),
  (HandCategory.threeOfAKind, '9s 9d 9c Kh 3d', 'Three of one rank'),
  (HandCategory.twoPair, 'Jh Jc 6d 6s Ac', 'Two different pairs'),
  (HandCategory.pair, 'Th Td As 8c 4h', 'Two of one rank'),
  (HandCategory.highCard, 'Ah Qd 9s 6c 3h', 'None of the above'),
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

const _blackjackSteps = [
  (
    'The goal',
    'Get closer to twenty-one than the dealer without going over. You play '
        'against the house, never against the cards of others.',
  ),
  (
    'What cards count',
    'Number cards count what they show, and jacks, queens and kings ten. An '
        'ace counts eleven, or one when eleven would be too much. A hand '
        'whose ace still counts eleven is called soft.',
  ),
  (
    'The deal',
    'Place your bet, and you and the dealer get two cards each. One of the '
        "dealer's stays face down until you are done.",
  ),
  (
    'Your turn',
    'Hit to take another card, or stand to keep what you have. Over '
        'twenty-one your hand is bust and the bet is lost at once.',
  ),
  (
    'Double and split',
    'On your first two cards you may double the bet for exactly one more '
        'card. Two cards of the same value can be split into two hands with '
        'a bet each, up to four hands. Split aces get one card each.',
  ),
  (
    'The dealer',
    'Then the dealer turns over the hidden card and draws until reaching '
        'seventeen. If the dealer goes bust, every hand still standing wins.',
  ),
  (
    'Getting paid',
    'A win pays your bet, and equal totals give it back. An ace with a '
        'ten-value card is a blackjack and pays 3 to 2.',
  ),
  (
    'Insurance',
    'When the dealer shows an ace you may bet half as much again that a '
        'blackjack is coming. If so it pays 2 to 1, otherwise it is lost.',
  ),
  (
    'Duels',
    'Two players begin with the same chips and face the same dealer. You bet '
        'in secret and play at the same time. After the last round the one '
        'with more chips wins. There is no insurance.',
  ),
];

const _truceSteps = [
  (
    'The goal',
    'Two players, two cards each: Share and Betray. Both choose in secret and '
        'turn their cards together. Most chips at the end wins.',
  ),
  (
    'What it pays',
    'Both share: 3 chips each. One betrays: 5 for the traitor, nothing for '
        'the other. Both betray: 1 chip each.',
  ),
  (
    'One message',
    'Before you choose you may send one message of up to 80 characters. '
        'Nobody has to tell the truth.',
  ),
  (
    'How long it lasts',
    'Either 5, 10 or 15 rounds, or a random length: at least 3 rounds, and '
        'then a 20% chance of ending after every round.',
  ),
  (
    'Alone',
    'One of five enemies sits across the table. It locks its card before you '
        'choose, and shows its face when the match is over. The Old General '
        'learns from the matches you played on this device.',
  ),
  (
    'War Council',
    'Four to eight players with a new opponent every round. Everybody can see '
        'who betrayed how often. With an odd number one player rests and gets '
        '2 chips. Messages are only for your opponent, until the match is '
        'over.',
  ),
  (
    'Nobody can cheat unseen',
    'Every card is locked with a code before the first one is shown, and '
        'checked afterwards. The end of a random match comes from numbers '
        'that all players locked. In a War Council, compare the match code at '
        'the end: when it is the same for all, everybody saw the same match.',
  ),
  (
    'Losing the connection',
    'The match waits for 60 seconds. After that a duel is lost, and a council '
        'goes on without the missing player.',
  ),
];

class HowToPlayScreen extends StatefulWidget {
  const HowToPlayScreen({super.key, this.game = GameKind.poker});

  /// The game to begin with.
  final GameKind game;

  @override
  State<HowToPlayScreen> createState() => _HowToPlayScreenState();
}

class _HowToPlayScreenState extends State<HowToPlayScreen> {
  late GameKind _game = widget.game;

  Widget _stepsPanel(List<(String, String)> steps) => Panel(
    child: Column(
      children: [
        for (final (i, (title, text)) in steps.indexed)
          _Step(number: i + 1, title: title, text: text),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final rules = Column(
      children: [
        const SectionTitle('How a hand works'),
        _stepsPanel(_steps),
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
                      style: TextStyle(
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
              for (final (category, cards, detail) in _rankings)
                _Ranking(
                  title: category.label,
                  detail: detail,
                  cards: PlayingCard.parseAll(cards),
                  made: category.cards,
                ),
            ],
          ),
        ),
      ],
    );
    final poker = _game == GameKind.poker;
    return PageFrame(
      title: 'How to play',
      maxWidth: wide && poker ? 1080 : 640,
      child: Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ChoiceBar(
              values: GameKind.values,
              selected: _game,
              labelOf: (g) => g.title,
              onChanged: (g) => setState(() => _game = g),
            ),
          ),
          if (!poker) ...[
            const SectionTitle('How a round works'),
            _stepsPanel(
              _game == GameKind.truce ? _truceSteps : _blackjackSteps,
            ),
          ] else if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: rules),
                const SizedBox(width: Gap.xl),
                Expanded(child: hands),
              ],
            )
          else ...[
            hands,
            rules,
          ],
        ],
      ),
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
              style: Type.figure.copyWith(fontSize: 26, color: Brand.brass),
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
                    color: Brand.text.withValues(alpha: 0.85),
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
