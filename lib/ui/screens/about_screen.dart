import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../widgets/asset_image.dart';
import '../widgets/buttons.dart';
import '../widgets/layout.dart';

/// Matches the version in pubspec.yaml unless the build overrides it.
const appVersion = String.fromEnvironment(
  'FLUTTER_BUILD_NAME',
  defaultValue: '1.0.0',
);

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _mark = AssetPicture(
    'assets/brand/mark.webp',
    width: 112,
    height: 112,
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PageFrame(
      title: 'About',
      maxWidth: 520,
      child: Column(
        children: [
          const SizedBox(height: Gap.l),
          _mark,
          const SizedBox(height: Gap.m),
          Text('Velvet River', style: text.headlineLarge),
          Text('Version $appVersion', style: text.bodySmall),
          const SizedBox(height: Gap.xl),
          const Panel(
            child: Column(
              children: [
                Note(
                  'Play chips only. No real money, and nothing to buy.',
                  icon: Icons.savings_rounded,
                ),
                SizedBox(height: Gap.m),
                Note(
                  'No account and no tracking. Your profile and statistics '
                  'stay on this device.',
                  icon: Icons.lock_rounded,
                ),
                SizedBox(height: Gap.m),
                Note(
                  'Multiplayer games run directly between the players. For '
                  'internet games a small server introduces them to each '
                  'other, and never sees the cards.',
                  icon: Icons.hub_rounded,
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.l),
          AppButton(
            'Open source licences',
            expand: true,
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Velvet River',
              applicationVersion: appVersion,
              applicationIcon: const Padding(
                padding: EdgeInsets.all(Gap.l),
                child: _mark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
