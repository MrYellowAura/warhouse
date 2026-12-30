import 'package:flutter/material.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../games.dart';
import '../widgets/buttons.dart';
import '../widgets/layout.dart';
import '../widgets/poster_card.dart';
import 'multiplayer_screen.dart';

/// The games to choose from, alone or with others.
class GamesScreen extends StatelessWidget {
  const GamesScreen.single({super.key}) : multiplayer = false;
  const GamesScreen.multiplayer({super.key}) : multiplayer = true;

  final bool multiplayer;

  @override
  Widget build(BuildContext context) {
    final games = [
      for (final game in GameUi.all)
        if ((multiplayer ? game.players : game.single) != null) game,
    ];
    return PageFrame(
      title: multiplayer ? 'Multiplayer' : 'Single player',
      maxWidth: 1080,
      footer: multiplayer
          ? AppButton(
              'Join with a code',
              key: const Key('join-any'),
              icon: Icons.vpn_key_rounded,
              kind: ButtonKind.primary,
              expand: true,
              onTap: () => context.push(const MultiplayerScreen()),
            )
          : null,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          final columns = width >= 900 && games.length > 2
              ? 3
              : width >= 520 || games.length > 3
              ? 2
              : 1;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: Gap.s),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: Gap.l,
              crossAxisSpacing: Gap.l,
              childAspectRatio: columns == 1 ? 1.45 : 1.3,
            ),
            itemCount: games.length,
            itemBuilder: (context, i) => PosterCard(
              title: games[i].title,
              picture: games[i].picture,
              badge: multiplayer ? games[i].players : null,
              onTap: () => context.push(
                multiplayer
                    ? MultiplayerScreen(game: games[i].kind)
                    : games[i].single!,
              ),
            ),
          );
        },
      ),
    );
  }
}
