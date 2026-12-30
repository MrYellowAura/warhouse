import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/truce/seal.dart';
import '../../core/truce/truce.dart';
import '../../core/truce/truce_view.dart';
import '../../core/truce/verdict.dart';
import '../widgets/buttons.dart';
import 'truce_controller.dart';
import 'truce_parts.dart';

/// Everything that stayed secret during the match, on top of the table.
class TruceResult extends StatelessWidget {
  const TruceResult({
    super.key,
    required this.game,
    required this.onLeave,
    this.onPlayAgain,
  });

  final TruceController game;
  final VoidCallback onLeave;

  /// Null for guests, and while there is nobody to play against.
  final VoidCallback? onPlayAgain;

  TruceView get view => game.view;

  String _name(int seat) => seat == view.hero
      ? 'You'
      : game.enemy?.label ?? view.seats[seat].player.name;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final winners = view.winners;
    final headline = switch (winners) {
      [final one] when one == view.hero => 'You win',
      [final one] => '${_name(one)} wins',
      _ when winners.contains(view.hero) || winners.length > 3 => 'A draw',
      _ => '${winners.map(_name).join(' and ')} share the win',
    };
    final order = [for (var i = 0; i < view.seats.length; i++) i]
      ..sort((a, b) {
        final by = view.chips(b).compareTo(view.chips(a));
        return by != 0 ? by : a.compareTo(b);
      });
    final lie = biggestLie(view.history);
    Text small(String s, [Color colour = Felt.mist]) => Text(
      s,
      textAlign: TextAlign.center,
      style: text.bodyMedium!.copyWith(color: colour),
    );
    return ColoredBox(
      color: const Color(0xF2100508),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.l),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      headline,
                      textAlign: TextAlign.center,
                      style: text.headlineLarge!.copyWith(color: Felt.brassHi),
                    ),
                  ),
                  if (view.endedEarly) small('Too few players were left.'),
                  if (game.enemy case final enemy?) ...[
                    const SizedBox(height: Gap.m),
                    TruceFace(enemy.name, size: 112, ring: Felt.brass),
                    const SizedBox(height: Gap.s),
                    Text(
                      'You faced ${enemy.label}',
                      textAlign: TextAlign.center,
                      style: text.titleLarge!.copyWith(color: Felt.ivory),
                    ),
                    small(enemy.rule),
                  ],
                  const SizedBox(height: Gap.l),
                  for (final seat in order) _player(text, seat, winners),
                  _heading('The biggest lie'),
                  if (lie == null)
                    small('Nobody broke their word.')
                  else ...[
                    Text(
                      '“${lie.text}”',
                      textAlign: TextAlign.center,
                      style: text.titleMedium!.copyWith(color: Felt.ivory),
                    ),
                    small(_about(lie)),
                  ],
                  _heading('Every choice'),
                  _Choices(view: view, nameOf: _name),
                  const SizedBox(height: Gap.l),
                  small(
                    'Match code ${fingerprint(view.match, view.history)}. '
                    'The same for everybody who played.',
                  ),
                  const SizedBox(height: Gap.xl),
                  if (onPlayAgain != null) ...[
                    AppButton(
                      'Play again',
                      key: const Key('play-again'),
                      kind: ButtonKind.primary,
                      expand: true,
                      onTap: onPlayAgain,
                    ),
                    const SizedBox(height: Gap.s),
                  ] else if (!game.session.isHost) ...[
                    small('The host can start another game.'),
                    const SizedBox(height: Gap.m),
                  ],
                  AppButton('Back to menu', expand: true, onTap: onLeave),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _about(Lie lie) {
    final liar = _name(lie.seat);
    final victim = lie.victim == view.hero ? 'you' : _name(lie.victim);
    final deed = view.history[lie.round - 1].choices[lie.seat];
    return deed == TruceChoice.betray
        ? '$liar to $victim in round ${lie.round}, before betraying.'
        : '$liar to $victim in round ${lie.round}, before sharing after all.';
  }

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: Gap.xl, bottom: Gap.s),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: Type.overline.copyWith(fontSize: 15, color: Felt.brass),
      ),
    ),
  );

  Widget _player(TextTheme text, int seat, List<int> winners) {
    final title = titleOf(seat, view.history);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            TruceFace(
              seat != view.hero && game.enemy != null
                  ? game.enemy!.name
                  : view.seats[seat].player.avatar,
              size: 48,
              ring: winners.contains(seat) ? Felt.brassHi : null,
            ),
            const SizedBox(width: Gap.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_name(seat)}: ${title.label}',
                    style: text.titleMedium!.copyWith(color: Felt.ivory),
                  ),
                  Text(
                    title.reason,
                    style: text.bodySmall!.copyWith(color: Felt.mist),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Gap.s),
            Text(
              '${view.chips(seat)}',
              style: Type.number.copyWith(fontSize: 28, color: Felt.brassHi),
            ),
          ],
        ),
      ),
    );
  }
}

/// All rounds: with the messages for two, as a table for a council.
class _Choices extends StatelessWidget {
  const _Choices({required this.view, required this.nameOf});
  final TruceView view;
  final String Function(int seat) nameOf;

  @override
  Widget build(BuildContext context) =>
      view.seats.length == 2 ? _duel(context) : _council(context);

  Widget _duel(BuildContext context) {
    final near = view.hero < 0 ? 0 : view.hero, far = 1 - near;
    Widget side(TruceRound r, int seat, {required bool right}) {
      final parts = [
        ChoiceMark(r.choices[seat], size: 22),
        const SizedBox(width: 4),
        Text(
          '+${r.pointsOf(seat)}',
          style: Type.number.copyWith(fontSize: 15, color: Felt.brassHi),
        ),
      ];
      return Expanded(
        child: Column(
          crossAxisAlignment: right
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: right ? parts : parts.reversed.toList(),
            ),
            if (r.said[seat] case final said?)
              Text(
                '“$said”',
                textAlign: right ? TextAlign.start : TextAlign.end,
                style: Type.caption.copyWith(color: Felt.mist),
              ),
          ],
        ),
      );
    }

    Widget name(int seat, TextAlign align) => Expanded(
      child: Text(
        nameOf(seat),
        textAlign: align,
        overflow: TextOverflow.ellipsis,
        style: Type.number.copyWith(fontSize: 15),
      ),
    );

    return Column(
      children: [
        Row(
          children: [
            name(near, TextAlign.end),
            const SizedBox(width: 44),
            name(far, TextAlign.start),
          ],
        ),
        for (final (i, r) in view.history.indexed)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  side(r, near, right: false),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: Type.number.copyWith(
                        fontSize: 16,
                        color: Felt.mist,
                      ),
                    ),
                  ),
                  side(r, far, right: true),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _council(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var seat = 0; seat < view.seats.length; seat++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    nameOf(seat),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Type.number.copyWith(fontSize: 14),
                  ),
                ),
                for (final r in view.history) ChoiceMark(r.choices[seat]),
              ],
            ),
          ),
      ],
    ),
  );
}
