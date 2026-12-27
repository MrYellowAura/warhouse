import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/bots/bot_profile.dart';
import 'asset_image.dart';
import 'pressable.dart';

/// Difficulty as filled and empty stars.
class Stars extends StatelessWidget {
  const Stars(this.count, {super.key, this.size = 14});
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 5; i++)
        Icon(
          i < count ? Icons.star_rounded : Icons.star_outline_rounded,
          size: size,
          color: i < count ? Brand.brass : Brand.line,
        ),
    ],
  );
}

/// A bot in the opponent picker.
class BotCard extends StatelessWidget {
  const BotCard({
    super.key,
    required this.bot,
    required this.selected,
    required this.onTap,
  });

  final BotProfile bot;
  final bool selected;

  /// Null when this bot cannot be added.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      selected: selected,
      label:
          '${bot.name} the ${bot.animal}. ${bot.title}. ${bot.bio} '
          'Difficulty ${bot.stars} of 5.',
      focusRadius: 16,
      builder: (context, state) => AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: state.enabled ? 1 : 0.45,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(Gap.m),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF26352F)
                : state.active
                ? Brand.slateHi
                : Brand.slate,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? Brand.brass : Brand.slateHi,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Avatar(
                bot.id,
                size: 60,
                ring: selected ? Brand.brass : Brand.line,
                ringWidth: 2,
              ),
              const SizedBox(width: Gap.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(bot.name, style: text.titleMedium),
                        ),
                        const SizedBox(width: Gap.s),
                        Stars(bot.stars),
                      ],
                    ),
                    Text(
                      bot.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelMedium!.copyWith(color: Brand.brassHi),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      bot.bio,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall!.copyWith(height: 1.25),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Gap.s),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.add_circle_outline_rounded,
                color: selected ? Brand.brass : Brand.mist,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
