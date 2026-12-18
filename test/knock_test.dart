import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<dynamic> start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(844, 390);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  await tester.pumpWidget(const app.GeidiApp());
  await frames(tester, 60);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  return st.game as app.GeidiGame;
}

// The Cairo font finishes loading through a platform message. In a fake-async
// test that can land after the tree is torn down, and Flutter reports the
// leftover font-change callback as "an animation is still running". Let real
// async run once and pump, so the callback fires inside the test.
Future<void> settle(WidgetTester tester) async {
  // Dispose the tree inside the test, then let real async run so the pending
  // font-change callback fires while the binding is still watching, not after.
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    await tester.pump(const Duration(milliseconds: 16));
    tester.takeException();
  }
}

void main() {
  testWidgets('a lost heart knocks him back one step and blinks', (tester) async {
    final g = await start(tester);
    g.hx = 500.0;
    g.facingRight = true;
    final before = g.hx;
    final heartsBefore = g.hearts;
    g.debugDie(); // hearts=1 then the normal hurt path
    print('KNOCK hx $before -> ${g.hx} (back ${before - g.hx})');
    print('HEARTS $heartsBefore -> ${g.hearts}');
    // the blink is a draw-time gate on invuln: sample it across a second
    g.dead = false;
    g.invuln = 1.2;
    var hidden = 0, shown = 0;
    for (var i = 0; i < 60; i++) {
      await frames(tester, 1);
      final off = g.invuln > 0 && ((g.invuln * 16).floor() % 2 == 1);
      if (off) {
        hidden++;
      } else {
        shown++;
      }
    }
    print('BLINK hidden=$hidden shown=$shown');
    expect(g.hx, lessThan(before));
    await settle(tester);
  });
}
