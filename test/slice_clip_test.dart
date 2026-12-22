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
      home: app.GamePage(startLand: 0, startLevelIndex: 0)));
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  return st.game as app.GeidiGame;
}

void main() {
  testWidgets('the shell', (tester) async {
    final g = await boot(tester);
    g.invuln = 0.0;
    g.big = true; // a hit only shrinks him, so the clip can show the kick
    final bx = g.debugInsectXs()[1]; // the one on the clear bank
    g.hx = bx;
    g.hy = g.level.insects[1].dy - 10;
    g.camX = bx - 600.0;
    g.lastSafeX = g.hx;
    g.vy = 400.0;
    g.analog = 0.0;
    for (var n = 0; n < 112; n++) {
      // land, then walk into the shell from its right side and kick it away
      g.attackHeld = false;
      if (n > 40 && g.shells.isNotEmpty) {
        final sh = g.shells.first;
        if (sh.vx.abs() < 1 && (g.hx - sh.x).abs() < 34) {
          // kick it with the stick, the way he opens a crate
          g.attackHeld = n % 20 < 2;
        }
      }
      await tester.pump(const Duration(milliseconds: 16));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('shots/shclip/f${n.toString().padLeft(3, '0')}.png'));
    }
    print('SHELL dead=${g.dead} ground=${g.onGround} hitStop=${g.hitStop.toStringAsFixed(2)} vx=${g.vx.toStringAsFixed(0)} analog=${g.analog} hx=${g.hx.toStringAsFixed(0)} shellx=${g.shells.isEmpty ? "-" : g.shells.first.x.toStringAsFixed(0)} shells=${g.shells.length} '
        'vx=${g.shells.isEmpty ? '-' : g.shells.first.vx} killed=${g.killed} '
        'lives=${g.lives}');
    tester.takeException();
  });

  testWidgets('the flower', (tester) async {
    final g = await boot(tester);
    g.invuln = 0.0;
    g.big = true;
    g.flower = true;
    g.hx = 1150.0;
    g.hy = 560.0;
    g.camX = 900.0;
    g.lastSafeX = g.hx;
    g.facingRight = true;
    var threw = 0;
    for (var n = 0; n < 180; n++) {
      final xs = g.debugInsectXs();
      var target = 9999.0;
      for (var i = 0; i < xs.length; i++) {
        if (g.killed.contains(i)) continue;
        final d = xs[i] - g.hx;
        if (d > 40 && d < target) target = d;
      }
      g.analog = 0.0;
      g.attackHeld = n % 24 < 2 && threw < 3;
      if (n % 24 == 0 && threw < 3 && target < 400) threw++;
      await tester.pump(const Duration(milliseconds: 16));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('shots/flclip/f${n.toString().padLeft(3, '0')}.png'));
    }
    print('FLOWER killed=${g.killed} shots=${g.shots.length} threw=$threw');
    tester.takeException();
  });
}
