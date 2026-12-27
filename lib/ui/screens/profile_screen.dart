import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../services/profile.dart';
import '../widgets/asset_image.dart';
import '../widgets/buttons.dart';
import '../widgets/layout.dart';
import '../widgets/pressable.dart';
import 'stats_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _name = TextEditingController(text: context.read<Profile>().name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<Profile>();
    final empty = Profile.cleanName(_name.text).isEmpty;
    return PageFrame(
      title: 'Profile',
      maxWidth: 520,
      child: Column(
        children: [
          const SizedBox(height: Gap.s),
          Avatar(profile.avatar, size: 128, ring: Brand.brass, ringWidth: 3),
          const SizedBox(height: Gap.l),
          TextField(
            controller: _name,
            maxLength: Profile.maxNameLength,
            textCapitalization: TextCapitalization.words,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
            onChanged: (value) {
              profile.rename(value);
              setState(() {});
            },
            decoration: InputDecoration(
              labelText: 'Your name at the table',
              errorText: empty ? 'Enter at least one character.' : null,
            ),
          ),
          const SectionTitle('Avatar'),
          Panel(
            child: GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 4,
              mainAxisSpacing: Gap.m,
              crossAxisSpacing: Gap.m,
              children: [
                for (final id in Profile.avatars)
                  _AvatarChoice(
                    id,
                    selected: id == profile.avatar,
                    onTap: () => profile.chooseAvatar(id),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Gap.l),
          AppButton(
            'Your statistics',
            icon: Icons.bar_chart_rounded,
            expand: true,
            onTap: () => context.push(const StatsScreen()),
          ),
        ],
      ),
    );
  }
}

class _AvatarChoice extends StatelessWidget {
  const _AvatarChoice(this.id, {required this.selected, required this.onTap});

  final String id;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: id,
    selected: selected,
    focusRadius: 60,
    builder: (context, state) => LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest.shortestSide;
        return Stack(
          alignment: Alignment.center,
          children: [
            Avatar(
              id,
              size: size,
              ring: selected
                  ? Brand.brass
                  : state.active
                  ? Brand.mist
                  : Brand.line,
              ringWidth: selected ? 3.5 : 1.5,
            ),
            if (selected)
              const Align(
                alignment: Alignment.bottomRight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Brand.slate,
                  ),
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: Brand.brass,
                    size: 24,
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
