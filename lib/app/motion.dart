import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/settings.dart';

/// Animation lengths, following the player's setting and the system's
/// reduced-motion preference.
class Motion {
  const Motion(this.factor);

  static Motion of(BuildContext context) => Motion(
    MediaQuery.disableAnimationsOf(context)
        ? 0
        : context.select((Settings s) => s.pace.factor),
  );

  final double factor;
  bool get isOff => factor == 0;

  Duration ms(int milliseconds) =>
      Duration(microseconds: (milliseconds * 1000 * factor).round());
}

/// The transition between screens: a short fade with a slight rise.
class AppRoute<T> extends PageRouteBuilder<T> {
  AppRoute(WidgetBuilder builder, {super.settings, bool animated = true})
    : super(
        pageBuilder: (context, _, _) => builder(context),
        transitionDuration: Duration(milliseconds: animated ? 260 : 0),
        reverseTransitionDuration: Duration(milliseconds: animated ? 200 : 0),
        transitionsBuilder: (context, animation, _, child) {
          final eased = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: eased,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.025),
                end: Offset.zero,
              ).animate(eased),
              child: child,
            ),
          );
        },
      );
}

extension Navigation on BuildContext {
  bool get _animated =>
      !MediaQuery.disableAnimationsOf(this) &&
      read<Settings>().pace != AnimationPace.off;

  Future<T?> push<T>(Widget screen) =>
      Navigator.of(this).push<T>(AppRoute((_) => screen, animated: _animated));

  Future<T?> replaceWith<T>(Widget screen) => Navigator.of(this)
      .pushReplacement<T, void>(AppRoute((_) => screen, animated: _animated));

  void popToHome() => Navigator.of(this).popUntil((route) => route.isFirst);
}
