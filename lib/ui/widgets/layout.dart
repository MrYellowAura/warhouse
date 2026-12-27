import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'buttons.dart';

/// Frame of every screen except home and the table: a title bar with a back
/// button, content no wider than [maxWidth], and an optional fixed footer.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.footer,
    this.maxWidth = 720,
    this.scrollable = true,
    this.onBack,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? footer;
  final double maxWidth;

  /// False when [child] scrolls by itself.
  final bool scrollable;

  /// Replaces simply leaving the screen.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 480;
    final side = MediaQuery.sizeOf(context).width < 400 ? Gap.m : Gap.l;
    Widget centred(Widget child) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -1.1),
            radius: 1.3,
            colors: [Color(0xFF13262C), Brand.night],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.topCenter,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(4, compact ? 0 : 4, 8, 0),
                    child: Row(
                      children: [
                        if (Navigator.of(context).canPop() || onBack != null)
                          AppIconButton(
                            Icons.arrow_back_rounded,
                            label: 'Back',
                            onTap:
                                onBack ??
                                () => Navigator.of(context).maybePop(),
                          )
                        else
                          const SizedBox(width: Gap.m),
                        const SizedBox(width: Gap.xs),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ),
                        ),
                        ...actions,
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: scrollable
                    ? SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(side, Gap.s, side, Gap.xl),
                        child: centred(child),
                      )
                    : centred(
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: side),
                          child: child,
                        ),
                      ),
              ),
              if (footer != null)
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: Brand.nightDeep,
                    border: Border(top: BorderSide(color: Brand.slateHi)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: side,
                      vertical: compact ? Gap.s : Gap.m,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: maxWidth),
                            child: footer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A raised group of related content.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.l),
    this.color = Brand.slate,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Brand.slateHi),
    ),
    child: child,
  );
}

/// The heading above a [Panel] or group.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, Gap.xl, 4, Gap.s),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(text, style: Type.overline.copyWith(fontSize: 15)),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A line of explanation with an icon.
class Note extends StatelessWidget {
  const Note(
    this.text, {
    super.key,
    this.icon = Icons.info_outline_rounded,
    this.color = Brand.mist,
  });

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 18, color: color),
      ),
      const SizedBox(width: Gap.s),
      Expanded(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall!
              .copyWith(color: color, fontSize: 14),
        ),
      ),
    ],
  );
}
