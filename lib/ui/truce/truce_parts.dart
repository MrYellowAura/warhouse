import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/truce/truce.dart';
import '../../core/truce/truce_view.dart';
import '../widgets/asset_image.dart';

/// Colours of the two cards on dark ground.
const shareColour = Color(0xFF8CC49A);
const betrayColour = Felt.garnetHi;

/// A player's face. The enemies have pictures of their own.
class TruceFace extends StatelessWidget {
  const TruceFace(this.id, {super.key, required this.size, this.ring});
  final String id;
  final double size;
  final Color? ring;

  static const _enemies = {
    'stranger', 'mirror', 'widow', 'snake', 'gambler', 'general', //
  };

  @override
  Widget build(BuildContext context) => _enemies.contains(id)
      ? Container(
          width: size,
          height: size,
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(shape: BoxShape.circle),
          foregroundDecoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ring ?? Felt.brassDeep, width: 2),
          ),
          child: AssetPicture('assets/truce/$id.webp', fit: BoxFit.cover),
        )
      : Avatar(id, size: size, ring: ring ?? Felt.brassDeep, ringWidth: 2);
}

/// What somebody played in one round: a leaf, a cross, or a line for a rest.
class ChoiceMark extends StatelessWidget {
  const ChoiceMark(this.choice, {super.key, this.size = 18, this.dark = true});
  final TruceChoice? choice;
  final double size;

  /// On dark ground, whatever the theme is.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final deep = !dark && !Brand.isDark;
    return Icon(
      switch (choice) {
        TruceChoice.share => Icons.eco_rounded,
        TruceChoice.betray => Icons.close_rounded,
        null => Icons.remove_rounded,
      },
      size: size,
      color: switch (choice) {
        TruceChoice.share => deep ? const Color(0xFF2E7A47) : shareColour,
        TruceChoice.betray => deep ? Felt.garnet : betrayColour,
        null => deep ? Brand.mist : Felt.mist,
      },
      semanticLabel: switch (choice) {
        TruceChoice.share => 'shared',
        TruceChoice.betray => 'betrayed',
        null => 'rested',
      },
    );
  }
}

/// Everybody's chips and past, most chips first. In a War Council nothing is
/// forgotten.
class CouncilList extends StatelessWidget {
  const CouncilList({super.key, required this.view, required this.rounds});
  final TruceView view;
  final List<TruceRound> rounds;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final order = [for (var i = 0; i < view.seats.length; i++) i]
      ..sort((a, b) {
        final by = chipsOf(b, rounds).compareTo(chipsOf(a, rounds));
        return by != 0 ? by : a.compareTo(b);
      });
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(Gap.m),
      children: [
        for (final seat in order)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TruceFace(
                    view.seats[seat].player.avatar,
                    size: 38,
                    ring: seat == view.opponent ? Felt.garnet : null,
                  ),
                  const SizedBox(width: Gap.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          seat == view.hero
                              ? '${view.seats[seat].player.name} (you)'
                              : view.seats[seat].player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall,
                        ),
                        if (view.seats[seat].hasLeft)
                          Text('Left', style: text.bodySmall)
                        else
                          Text(_record(seat), style: text.bodySmall),
                        Wrap(
                          children: [
                            for (final r in rounds)
                              ExcludeSemantics(
                                child: ChoiceMark(
                                  r.choices[seat],
                                  size: 16,
                                  dark: false,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.s),
                  Text(
                    '${chipsOf(seat, rounds)}',
                    style: Type.figure.copyWith(fontSize: 22),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _record(int seat) {
    final cards = [for (final r in rounds) ?r.choices[seat]];
    final betrayals = cards.where((c) => c == TruceChoice.betray).length;
    return cards.isEmpty
        ? 'No rounds yet'
        : 'Betrayed $betrayals of ${cards.length}';
  }
}
