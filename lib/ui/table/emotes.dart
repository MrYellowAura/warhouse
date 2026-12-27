import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// The reactions a player can send. [name] travels over the network.
enum Emote {
  nice('Nice hand', Icons.thumb_up_rounded, Color(0xFF2E7A47)),
  luck('Good luck', Icons.spa_rounded, Color(0xFF2E7A47)),
  thanks('Thank you', Icons.favorite_rounded, Brand.garnet),
  haha('Ha ha!', Icons.sentiment_very_satisfied_rounded, Brand.brassDeep),
  wow('Wow!', Icons.auto_awesome_rounded, Brand.brassDeep),
  hmm('Hmm...', Icons.psychology_rounded, Color(0xFF2B63A8)),
  bluff('Bluffing?', Icons.visibility_rounded, Color(0xFF2B63A8)),
  ouch('Ouch', Icons.heart_broken_rounded, Brand.garnet);

  const Emote(this.text, this.icon, this.color);
  final String text;
  final IconData icon;
  final Color color;

  /// Null for reactions this version does not know.
  static Emote? byName(String name) => values.asNameMap()[name];
}

/// A reaction in a speech bubble.
class EmoteBubble extends StatelessWidget {
  const EmoteBubble(this.emote, {super.key, this.scale = 1});

  final Emote emote;
  final double scale;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(8 * scale, 5 * scale, 11 * scale, 5 * scale),
    decoration: ShapeDecoration(
      color: Brand.ivory,
      shape: const StadiumBorder(),
      shadows: [
        BoxShadow(
          color: const Color(0x80000000),
          blurRadius: 10 * scale,
          offset: Offset(0, 3 * scale),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(emote.icon, size: 18 * scale, color: emote.color),
        SizedBox(width: 5 * scale),
        Text(
          emote.text,
          textScaler: TextScaler.noScaling,
          style: Type.number.copyWith(
            fontSize: 14 * scale,
            color: const Color(0xFF1B2226),
          ),
        ),
      ],
    ),
  );
}
