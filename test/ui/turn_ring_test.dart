import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/ui/table/seat_pod.dart';
import 'package:war_house/ui/table/table_controller.dart';

void main() {
  var now = 0;
  TurnClock clockOf({
    int left = 10000,
    int total = 20000,
    bool paused = false,
  }) {
    final start = now;
    return TurnClock(
      seat: 0,
      leftMs: left,
      totalMs: total,
      paused: paused,
      elapsed: () => now - start,
    );
  }

  Future<void> show(WidgetTester tester, TurnClock clock) => tester.pumpWidget(
    MediaQuery(
      // Reduced motion must not hurry the clock.
      data: const MediaQueryData(disableAnimations: true),
      child: Center(child: TurnRing(clock: clock, size: 50)),
    ),
  );

  double shown(WidgetTester tester) => tester
      .widget<CustomPaint>(
        find.descendant(
          of: find.byType(TurnRing),
          matching: find.byType(CustomPaint),
        ),
      )
      .painter
      .let((p) => (p! as TurnRingPainter).left);

  testWidgets('empties in step with the clock', (tester) async {
    await show(tester, clockOf());
    expect(shown(tester), 0.5);
    now += 5000;
    await tester.pump(const Duration(seconds: 5));
    expect(shown(tester), 0.25);
    now += 6000;
    await tester.pump(const Duration(seconds: 6));
    expect(shown(tester), 0);
    // Nothing is left running once the time is up.
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('stands still while paused, and goes on after', (tester) async {
    await show(tester, clockOf(paused: true));
    now += 5000;
    await tester.pump(const Duration(seconds: 5));
    expect(shown(tester), 0.5);
    await show(tester, clockOf());
    now += 1000;
    await tester.pump(const Duration(seconds: 1));
    expect(shown(tester), 0.45);
  });

  testWidgets('stays full without a time limit', (tester) async {
    await show(tester, clockOf(left: 0, total: 0));
    now += 60000;
    await tester.pump(const Duration(minutes: 1));
    expect(shown(tester), 1);
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
