import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// Three stills of the 1.0.44 feel pass: the new controls, a stomp landing on a
// bug, and where he comes back after a death.

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<app.GeidiGame> open(WidgetTester tester, {int index = 2}) async {
  tester.view.physicalSize = const Size(1600, 738);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  addTearDown(() => app.GamePage.homeEnabled = true);
  await tester.pumpWidget(MaterialApp(
      home: app.GamePage(startLand: 0, startLevelIndex: index)));
  await frames(tester, 6);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  return st.game as app.GeidiGame;
}

void main() {
  testWidgets('feel demo', (tester) async {
    final g = await open(tester, index: 0);
    g.demo = true;
    g.demoT = 0;
    // run until the demonstration is showing the swipe up, so the still is a
    // frame with the finger mid-gesture and its label on screen
    var shot = false;
    for (var i = 0; i < 600 && !shot; i++) {
      await frames(tester, 1);
      if (g.demoPhase == 1 && g.demoPhaseT > 0.9) shot = true;
    }
    // ignore: avoid_print
    print('DEMOSHOT phase=${g.demoPhase} t=${g.demoPhaseT.toStringAsFixed(2)} '
        'demo=${g.demo} hx=${g.hx.toStringAsFixed(0)} jumped=${g.demoJumped}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/feel_demo.png'));
  });

  testWidgets('feel controls', (tester) async {
    final g = await open(tester);
    g.invuln = 999;
    g.hx = 1060;
    g.hy = 560;
    g.lastSafeX = g.hx;
    await frames(tester, 20);
    g.invuln = 0;
    await frames(tester, 2);
    // ignore: avoid_print
    print('CONTROLS demo=${g.demo} analog=${g.analog}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/feel_controls.png'));
  });

  testWidgets('feel stomp', (tester) async {
    final g = await open(tester);
    g.invuln = 999;
    g.hx = 900;
    g.hy = 560;
    await frames(tester, 20);
    // one walking bug of our own, with him coming down on to it
    g.level.insects
      ..clear()
      ..add(const Offset(1000, 542));
    g.level.insectKind
      ..clear()
      ..add(0);
    g.invuln = 0;
    g.hx = 1000;
    g.hy = 470;
    g.vy = 420;
    await frames(tester, 3);
    // ignore: avoid_print
    print('STOMP killed=${g.killed} dead=${g.dead} lives=${g.lives}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/feel_stomp.png'));
  });

  testWidgets('feel respawn', (tester) async {
    final g = await open(tester);
    g.invuln = 999;
    g.hx = 900;
    g.hy = 560;
    await frames(tester, 20);
    g.invuln = 0;
    g.debugDie();
    await frames(tester, 80); // through the death beat and back
    // ignore: avoid_print
    print('RESPAWN hx=${g.hx.toStringAsFixed(0)} dead=${g.dead} '
        'flash=${g.invuln.toStringAsFixed(2)}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/feel_respawn.png'));
  });
}
