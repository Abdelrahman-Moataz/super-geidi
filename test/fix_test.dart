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
  testWidgets('a dragged thumb walks him, and dragging it up jumps him',
      (tester) async {
    final g = await start(tester);
    final x0 = g.hx;
    // a thumb put down anywhere, then dragged right: he walks that way. The
    // drag goes through the game's own pointer entry point because a widget
    // test's synthesized move carries buttons == 0, and the game rightly
    // ignores a hovering mouse.
    g.onPointer({1: const Offset(640, 200)}, true);
    g.onPointer({1: const Offset(698, 200)}, true);
    await frames(tester, 8);
    final walked = g.analog;
    await frames(tester, 10);
    final moved = g.hx - x0;
    // and a swipe up from the same thumb
    g.onPointer({1: const Offset(698, 110)}, true);
    await frames(tester, 3);
    final jumped = g.vy < 0 || g.hy < 560;
    g.onPointer(<int, Offset>{}, false);
    await frames(tester, 2);
    // ignore: avoid_print
    print('GESTURE analog=$walked moved=${moved.toStringAsFixed(0)} '
        'jumped=$jumped analogAfter=${g.analog}');
    expect(walked, greaterThan(0.9), reason: 'the drag did not walk him');
    expect(moved, greaterThan(30), reason: 'the walk did not carry him');
    expect(jumped, isTrue, reason: 'the swipe up did not jump');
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

  // He asked for this: losing a life must not wait for a tap. The level stops
  // for a beat, the heart blinks, and it carries on by itself.
  testWidgets('death stops him for a beat, then carries on by itself',
      (tester) async {
    final g = await start(tester);
    g.debugDie();
    await frames(tester, 6);
    print('DEAD=${g.dead} FINISHED=${g.finished} LIVES=${g.lives}');
    expect(g.dead, isTrue);
    expect(g.lives, 2);
    // the corner does not blink: he does
    expect(g.heartBlink, 0);
    expect(g.invuln, greaterThan(0));
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/dead.png'));
    // two seconds of the level running, with no input at all
    await frames(tester, 120);
    print('AFTER dead=${g.dead} lives=${g.lives} finished=${g.finished} '
        'hx=${g.hx.toStringAsFixed(0)}');
    expect(g.dead, isFalse, reason: 'it waited for a tap');
    expect(g.lives, 2);
    expect(g.finished, isFalse);
  });
}
