import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../core/truce/enemies.dart';
import '../../core/truce/truce_config.dart';
import '../../services/game_setup.dart';
import '../truce/truce_parts.dart';
import '../truce/truce_screen.dart';
import '../widgets/buttons.dart';
import '../widgets/layout.dart';
import '../widgets/truce_config_editor.dart';

/// Before a match against an unknown enemy.
class TruceSetupScreen extends StatefulWidget {
  const TruceSetupScreen({super.key});

  @override
  State<TruceSetupScreen> createState() => _TruceSetupScreenState();
}

class _TruceSetupScreenState extends State<TruceSetupScreen> {
  late TruceConfig _config = context.read<SetupStore>().truce;

  void _start() {
    context.read<SetupStore>().truce = _config;
    context.replaceWith(TruceScreen.alone(_config));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PageFrame(
      title: 'The Truce',
      maxWidth: 640,
      footer: AppButton(
        'Sit down',
        key: const Key('truce-start'),
        kind: ButtonKind.primary,
        expand: true,
        onTap: _start,
      ),
      child: Column(
        children: [
          const SizedBox(height: Gap.s),
          Panel(
            child: TruceConfigEditor(
              config: _config,
              alone: true,
              onChanged: (c) => setState(() => _config = c),
            ),
          ),
          const SectionTitle('One of them is waiting'),
          Panel(
            child: Column(
              children: [
                for (final enemy in Enemy.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        TruceFace(enemy.name, size: 48),
                        const SizedBox(width: Gap.m),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(enemy.label, style: text.titleSmall),
                              Text(enemy.rule, style: text.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: Gap.s),
                const Note(
                  'You learn who it was when the match is over. What they say '
                  'is no hint.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
