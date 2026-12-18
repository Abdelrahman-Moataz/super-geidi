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

Future<void> done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 32));
  tester.takeException();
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
  testWidgets('walk, swing, death', (tester) async {
    final g = await start(tester);
    g.analog = 0.9;
    g.stickKnob = const Offset(40, 0);
    await frames(tester, 12);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/f_walk.png'));

    g.swing = 0.72;
    await frames(tester, 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/f_swing.png'));

    g.swing = 0.25;
    await frames(tester, 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/f_swing2.png'));

    g.analog = 0.0;
    g.debugDie();
    await frames(tester, 8);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/f_dead.png'));
    print('DEAD=${g.dead} FIN=${g.finished}');
  });

  testWidgets('crate above his head does not open from a ground swing', (tester) async {
    final g = await start(tester);
    // stand under the first crate and swing
    g.hx = 250.0;
    g.swing = 0.9;
    await frames(tester, 6);
    print('OPENED-BY-SWING=${g.opened.contains(0)}');
    expect(g.opened.contains(0), isFalse);
    // now jump into it
    g.vy = -700.0;
    g.onGround = false;
    await frames(tester, 20);
    print('OPENED-BY-JUMP=${g.opened.contains(0)}');
    await settle(tester);
  });

  testWidgets('insects close in', (tester) async {
    final g = await start(tester);
    final a = g.debugInsectXs();
    await frames(tester, 60);
    final b = g.debugInsectXs();
    print('INSECT0 ${a[0].toStringAsFixed(0)} -> ${b[0].toStringAsFixed(0)} hero=${g.hx.toStringAsFixed(0)}');
    await settle(tester);
  });
}
