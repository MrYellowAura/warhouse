import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/app/app.dart';
import 'package:velvet_river/app/services.dart';
import 'package:velvet_river/services/store.dart';
import 'package:velvet_river/ui/screens/home_screen.dart';

/// Every shape the app must fit, in logical pixels.
const screenSizes = [
  Size(360, 640),
  Size(640, 360),
  Size(390, 844),
  Size(768, 1024),
  Size(1440, 900),
];

const textScales = [1.0, 1.3];

String sizeName(Size size) => '${size.width.toInt()}x${size.height.toInt()}';

/// Runs [body] once for every screen size and text scale.
void testEveryShape(
  String description,
  Future<void> Function(WidgetTester tester) body,
) {
  for (final size in screenSizes) {
    for (final scale in textScales) {
      testWidgets('$description, ${sizeName(size)}, text x$scale', (
        tester,
      ) async {
        useShape(tester, size, textScale: scale);
        await body(tester);
      });
    }
  }
}

void useShape(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

/// Starts the app as a player would, with [store] as the device's memory, and
/// opens [screen] on top of the home screen. Returns the app's services.
Future<AppServices> pumpApp(
  WidgetTester tester, {
  Widget? screen,
  Store? store,
  void Function(AppServices services)? prepare,
  String? joinCode,
}) async {
  final services = AppServices(store ?? Store.memory());
  prepare?.call(services);
  await tester.pumpWidget(
    VelvetRiverApp(services: services, joinCode: joinCode),
  );
  if (screen != null) {
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => screen))
        .ignore();
    await settleFrames(tester);
    expect(find.byType(HomeScreen), findsNothing, reason: 'covered');
  }
  await settleFrames(tester);
  return services;
}

/// Lets transitions finish. `pumpAndSettle` would wait forever for spinners
/// and clocks.
Future<void> settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Scrolls through everything on the screen, so that a fault further down
/// shows itself too.
Future<void> scrollThrough(WidgetTester tester) async {
  final page = find.byWidgetPredicate(
    (w) =>
        w is Scrollable &&
        axisDirectionToAxis(w.axisDirection) == Axis.vertical,
  );
  if (page.evaluate().isEmpty) return;
  final position = tester.state<ScrollableState>(page.first).position;
  final step = position.viewportDimension * 0.8;
  for (var at = 0.0; at < position.maxScrollExtent; at += step) {
    position.jumpTo(at);
    await tester.pump(const Duration(milliseconds: 50));
  }
  position.jumpTo(position.maxScrollExtent);
  await tester.pump(const Duration(milliseconds: 50));
}

/// The button, card or switch that a screen reader calls [label].
Finder control(Pattern label) => find.bySemanticsLabel(label);

/// Brings [target] into view and taps it.
Future<void> tapOn(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await settleFrames(tester);
}

/// Takes the app off the screen, which has to stop everything it started: the
/// test fails if a timer is still running afterwards.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  // Leaving a session waits for a subscription to end, which never happens on
  // the virtual clock alone.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  // A host says goodbye to its guests before it hangs up.
  await tester.pump(const Duration(seconds: 1));
}
