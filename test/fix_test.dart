import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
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

void main() {
  testWidgets('the stick keeps its thumb outside the tray', (tester) async {
    final g = await start(tester);
    // landscape: the thumbstick sits in the bottom-left corner of a 844x390 screen
    final gesture = await tester.startGesture(const Offset(40, 336));
    await frames(tester, 4);
    await gesture.moveTo(const Offset(130, 276));
    await frames(tester, 4);
    print('ANALOG-OUTSIDE=${g.analog}');
    expect(g.analog, greaterThan(0.5));
    await gesture.up();
    await frames(tester, 3);
    print('ANALOG-RELEASED=${g.analog}');
    expect(g.analog, 0);
    await settle(tester);
  });

  // Bugs used to hunt him. They now pace their own stretch of ground, notice
  // him when he comes close, freeze for a beat and then back off - so the test
  // asks that one keeps its distance instead of closing in.
  testWidgets('insects keep to their own patch', (tester) async {
    final g = await start(tester);
    final before = g.debugInsectXs();
    final d0 = (before[0] - g.hx).abs();
    await frames(tester, 90); // ~1.5 s standing still
    final after = g.debugInsectXs();
    final d1 = (after[0] - g.hx).abs();
    print('INSECT dist ${d0.toStringAsFixed(1)} -> ${d1.toStringAsFixed(1)}');
    expect(d1, greaterThan(20));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/insects.png'));
    await settle(tester);
  });

  testWidgets('death stops him and does not pass the level', (tester) async {
    final g = await start(tester);
    g.debugDie();
    await frames(tester, 6);
    print('DEAD=${g.dead} FINISHED=${g.finished}');
    expect(g.dead, isTrue);
    final hxAt = g.hx;
    await frames(tester, 120); // two seconds of the level running
    print('FINISHED-LATER=${g.finished} MOVED=${(g.hx - hxAt).abs()}');
    expect(g.finished, isFalse);
    expect((g.hx - hxAt).abs(), lessThan(1.0));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/dead.png'));
  });
}
