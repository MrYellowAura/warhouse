import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../services/settings.dart';
import '../table/table_surface.dart';
import '../widgets/buttons.dart';
import '../widgets/controls.dart';
import '../widgets/layout.dart';
import '../widgets/playing_card.dart';
import '../widgets/pressable.dart';
import 'about_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    return PageFrame(
      title: 'Settings',
      child: Column(
        children: [
          const SectionTitle('Theme'),
          Panel(
            child: Column(
              children: [
                SettingRow(
                  title: 'Colour',
                  below: true,
                  control: _Choices(
                    children: [
                      for (final colour in ThemeColour.values)
                        _Choice(
                          label: colour.label,
                          spoken: '${colour.label} theme',
                          selected: s.colour == colour,
                          onTap: () => s.colour = colour,
                          child: _ThemeSample(colour),
                        ),
                    ],
                  ),
                ),
                SettingRow(
                  title: 'Brightness',
                  below: true,
                  control: ChoiceBar(
                    values: ThemeShade.values,
                    selected: s.shade,
                    labelOf: (v) => v.label,
                    onChanged: (v) => s.shade = v,
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle('Sound and touch'),
          Panel(
            child: Column(
              children: [
                ToggleRow(
                  title: 'Sound effects',
                  value: s.sound,
                  onChanged: (v) => s.sound = v,
                ),
                ToggleRow(
                  title: 'Music',
                  detail: 'Quiet lounge music in the background',
                  value: s.music,
                  onChanged: (v) => s.music = v,
                ),
                ToggleRow(
                  title: 'Vibration',
                  detail: 'On devices that support it',
                  value: s.haptics,
                  onChanged: (v) => s.haptics = v,
                ),
              ],
            ),
          ),
          const SectionTitle('Cards and table'),
          Panel(
            child: Column(
              children: [
                SettingRow(
                  title: 'Card back',
                  below: true,
                  control: _Choices(
                    children: [
                      for (final back in CardBack.values)
                        _Choice(
                          label: back.label,
                          spoken: '${back.label} card back',
                          selected: s.cardBack == back,
                          onTap: () => s.cardBack = back,
                          child: CardBackView(width: 52, style: back),
                        ),
                    ],
                  ),
                ),
                SettingRow(
                  title: 'Table',
                  below: true,
                  control: _Choices(
                    children: [
                      for (final theme in TableTheme.values)
                        _Choice(
                          label: theme.label,
                          spoken: '${theme.label} table',
                          selected: s.tableTheme == theme,
                          onTap: () => s.tableTheme = theme,
                          child: _FeltSample(theme),
                        ),
                    ],
                  ),
                ),
                ToggleRow(
                  title: 'Four-colour deck',
                  detail: 'Blue diamonds and green clubs',
                  value: s.fourColour,
                  onChanged: (v) => s.fourColour = v,
                ),
              ],
            ),
          ),
          const SectionTitle('Play'),
          Panel(
            child: Column(
              children: [
                SettingRow(
                  title: 'Animations',
                  below: true,
                  control: ChoiceBar(
                    values: AnimationPace.values,
                    selected: s.pace,
                    labelOf: (p) => p.label,
                    onChanged: (p) => s.pace = p,
                  ),
                ),
                ToggleRow(
                  title: 'Light graphics',
                  detail: 'Fewer shadows and textures, for slow devices',
                  value: s.lite,
                  onChanged: (v) => s.lite = v,
                ),
                ToggleRow(
                  title: 'Confirm all-in',
                  detail: 'Ask before your whole stack goes in',
                  value: s.confirmAllIn,
                  onChanged: (v) => s.confirmAllIn = v,
                ),
              ],
            ),
          ),
          const SectionTitle('Advanced'),
          const Panel(child: _ServerField()),
          const SizedBox(height: Gap.xl),
          AppButton(
            'About War House',
            icon: Icons.info_outline_rounded,
            expand: true,
            onTap: () => context.push(const AboutScreen()),
          ),
        ],
      ),
    );
  }
}

/// Tiles of equal width, as many in a row as fit.
class _Choices extends StatelessWidget {
  const _Choices({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = children.length;
      final fit = ((box.maxWidth + Gap.s) / (78 + Gap.s)).floor();
      // No row with a single tile left over.
      final columns = fit >= n ? n : (n / (n / fit.clamp(2, n)).ceil()).ceil();
      final width = (box.maxWidth - Gap.s * (columns - 1)) / columns;
      return Wrap(
        spacing: Gap.s,
        runSpacing: Gap.s,
        children: [
          for (final child in children)
            SizedBox(width: width.floorToDouble(), child: child),
        ],
      );
    },
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.spoken,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String label;

  /// Themes, card backs and tables share some names, so this says which it is.
  final String spoken;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: spoken,
    selected: selected,
    builder: (context, state) => AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(vertical: Gap.m, horizontal: 4),
      decoration: BoxDecoration(
        color: state.active || selected ? Brand.slateHi : Brand.nightDeep,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? Brand.brass : Brand.slateHi,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: Column(
        children: [
          SizedBox(height: 74, child: Center(child: child)),
          const SizedBox(height: Gap.s),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected)
                  Padding(
                    padding: EdgeInsets.only(right: 3),
                    child: Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: Brand.brass,
                    ),
                  ),
                Text(label, style: Theme.of(context).textTheme.labelMedium),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// A page with a panel on it, in the dark or light version now in use.
class _ThemeSample extends StatelessWidget {
  const _ThemeSample(this.colour);
  final ThemeColour colour;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(colour, dark: Brand.palette.isDark);
    Widget bar(double width, Color color) => Container(
      width: width,
      height: 5,
      margin: const EdgeInsets.only(bottom: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    return Container(
      width: 56,
      height: 66,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: p.night,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.line, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(22, p.accent),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: RadialGradient(colors: [p.felt.light, p.felt.dark]),
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 5),
          bar(34, p.text),
        ],
      ),
    );
  }
}

class _FeltSample extends StatelessWidget {
  const _FeltSample(this.theme);
  final TableTheme theme;

  @override
  Widget build(BuildContext context) {
    final colors = feltColors(theme);
    return Container(
      width: 62,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: RadialGradient(colors: [colors.light, colors.dark]),
        border: Border.all(color: const Color(0xFF2A1E18), width: 4),
        boxShadow: [BoxShadow(color: Brand.brassDeep, spreadRadius: 1)],
      ),
    );
  }
}

/// The signaling server address, for people who run their own.
class _ServerField extends StatefulWidget {
  const _ServerField();

  @override
  State<_ServerField> createState() => _ServerFieldState();
}

class _ServerFieldState extends State<_ServerField> {
  late final _text = TextEditingController(
    text: context.read<Settings>().customSignalingUrl,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed(String value) {
    if (Settings.signalingUrlProblem(value) == null) {
      context.read<Settings>().customSignalingUrl = value;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => SettingRow(
    title: 'Matchmaking server',
    detail:
        'Only introduces players to each other for internet games. '
        'Leave empty to use the standard one.',
    below: true,
    control: Semantics(
      label: 'Matchmaking server',
      child: TextField(
        controller: _text,
        onChanged: _changed,
        keyboardType: TextInputType.url,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          hintText: 'wss://example.com/peerjs',
          errorText: Settings.signalingUrlProblem(_text.text),
        ),
      ),
    ),
  );
}
