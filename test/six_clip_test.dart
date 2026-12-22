import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<dynamic> boot(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 590);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  addTearDown(() => app.GamePage.homeEnabled = true);
  await tester.pumpWidget(MaterialApp(
      home: app.GamePage(startLand: 0, startLevelIndex: 1)));
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  return st.game as app.GeidiGame;
}

Future<void> shot(WidgetTester tester, String dir, int n) async {
  await expectLater(find.byType(MaterialApp),
      matchesGoldenFile('shots/$dir/f${n.toString().padLeft(3, '0')}.png'));
}

void main() {
  testWidgets('A the block row', (tester) async {
    final g = await boot(tester);
    g.invuln = 0.0;
    g.level.insects.clear();
    g.level.insectKind.clear();
    g.hx = 960.0;
    g.hy = 560.0;
    g.camX = 420.0;
    g.lastSafeX = g.hx;
    for (var n = 0; n < 80; n++) {
      g.analog = 0.0;
      await tester.pump(const Duration(milliseconds: 16));
      await shot(tester, 'sixA', n);
    }
    print('A blocks=${g.level.blocks}');
    tester.takeException();
  });

  testWidgets('B the stomp', (tester) async {
    final g = await boot(tester);
    g.invuln = 0.0;
    final keep = g.level.insects[1];
    final keepKind = g.level.insectKind[1];
    g.level.insects
      ..clear()
      ..add(keep);
    g.level.insectKind
      ..clear()
      ..add(keepKind);
    final bx = g.debugInsectXs()[0];
    g.hx = bx;
    g.hy = g.level.insects[0].dy - 90;
    g.vy = 0.0;
    g.camX = bx - 520;
    g.lastSafeX = g.hx;
    for (var n = 0; n < 90; n++) {
      // stay over it while it walks, so the fall lands on its back
      if (!g.killed.contains(0)) g.hx = g.debugInsectXs()[0];
      g.analog = 0.0;
      await tester.pump(const Duration(milliseconds: 16));
      await shot(tester, 'sixB', n);
    }
    print('B killed=${g.killed} lives=${g.lives} dead=${g.dead} '
        'shells=${g.shells.length}');
    tester.takeException();
  });

  testWidgets('C the lost heart', (tester) async {
    final g = await boot(tester);
    g.invuln = 0.0;
    final keep = g.level.insects[1];
    final keepKind = g.level.insectKind[1];
    g.level.insects
      ..clear()
      ..add(keep);
    g.level.insectKind
      ..clear()
      ..add(keepKind);
    final bx = g.debugInsectXs()[0];
    g.hx = bx - 60;
    g.hy = 560.0;
    g.camX = bx - 700;
    g.lastSafeX = g.hx;
    var once = false;
    for (var n = 0; n < 200; n++) {
      // walk into it once, then let go: the level has to carry on by itself
      if (g.dead) once = true;
      g.analog = once ? 0.0 : 1.0;
      await tester.pump(const Duration(milliseconds: 16));
      await shot(tester, 'sixC', n);
    }
    print('C dead=${g.dead} lives=${g.lives} blink=${g.heartBlink}');
    tester.takeException();
  });
}
