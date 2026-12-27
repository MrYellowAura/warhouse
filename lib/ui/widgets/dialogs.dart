import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../services/settings.dart';
import 'buttons.dart';

Duration _length(BuildContext context, int ms) {
  final factor = MediaQuery.disableAnimationsOf(context)
      ? 0.0
      : context.read<Settings>().pace.factor;
  return Duration(milliseconds: (ms * factor).round());
}

/// Shows [child] in the app's dialog frame.
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required String title,
  required Widget child,
  List<Widget> Function(BuildContext context)? actions,
  double maxWidth = 420,
  bool dismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: 'Close',
    barrierColor: const Color(0xB3050A0C),
    transitionDuration: _length(context, 180),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
    ),
    pageBuilder: (context, _, _) => SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(Gap.l),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Material(
                color: Brand.slate,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: const BorderSide(color: Brand.line),
                ),
                clipBehavior: Clip.antiAlias,
                child: Semantics(
                  scopesRoute: true,
                  namesRoute: true,
                  label: title,
                  explicitChildNodes: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                          child: child,
                        ),
                      ),
                      if (actions != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
                          child: Row(
                            children: [
                              for (final (i, a) in actions(
                                context,
                              ).indexed) ...[
                                if (i > 0) const SizedBox(width: Gap.m),
                                Expanded(child: a),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Asks a yes/no question. Dismissing counts as no.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String yes,
  String no = 'Cancel',
  bool danger = false,
}) async {
  final answer = await showAppDialog<bool>(
    context,
    title: title,
    child: Text(
      message,
      style: Theme.of(context).textTheme.bodyMedium!
          .copyWith(color: Brand.mist),
    ),
    actions: (context) => [
      AppButton(no, onTap: () => Navigator.of(context).pop(false)),
      AppButton(
        yes,
        kind: danger ? ButtonKind.danger : ButtonKind.primary,
        onTap: () => Navigator.of(context).pop(true),
      ),
    ],
  );
  return answer ?? false;
}

/// A panel that slides in: from the bottom on phones, from the right on wide
/// screens.
Future<T?> showSidePanel<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x99050A0C),
    transitionDuration: _length(context, 240),
    transitionBuilder: (context, animation, _, child) => SlideTransition(
      position:
          Tween(
            begin: _isWide(context) ? const Offset(1, 0) : const Offset(0, 1),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            ),
          ),
      child: child,
    ),
    pageBuilder: (context, _, _) {
      final size = MediaQuery.sizeOf(context);
      final wide = _isWide(context);
      const corner = Radius.circular(22);
      return Align(
        alignment: wide ? Alignment.centerRight : Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: wide
              ? BoxConstraints.tightFor(
                  width: (size.width * 0.5).clamp(320.0, 420.0),
                  height: size.height,
                )
              : BoxConstraints(
                  maxHeight: size.height * 0.78,
                  minWidth: size.width,
                ),
          child: Material(
            color: Brand.slate,
            shape: RoundedRectangleBorder(
              borderRadius: wide
                  ? const BorderRadius.horizontal(left: corner)
                  : const BorderRadius.vertical(top: corner),
              side: const BorderSide(color: Brand.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: wide,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ),
                        AppIconButton(
                          Icons.close_rounded,
                          label: 'Close',
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  Flexible(child: builder(context)),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

bool _isWide(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width > size.height && size.width >= 560;
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, textAlign: TextAlign.center),
        width: MediaQuery.sizeOf(context).width < 460 ? null : 420,
        duration: const Duration(seconds: 3),
      ),
    );
}
