import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The slice, recorded from the running game: he runs, stops for a bug and
// stomps it, jumps a canal, bumps a question block, and a hit shrinks him.
void main() {
  testWidgets('mario slice clip', (tester) async {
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
    final g = st.game as app.GeidiGame;
    g.invuln = 0.0;
    g.hx = 1150.0;
    g.hy = 560.0;
    g.camX = 850.0;
    g.lastSafeX = g.hx;
    g.facingRight = true;

    var hold = 0;
    var phase = 0;
    var phaseT = 0.0;
    for (var n = 0; n < 420; n++) {
      final dt = 1 / 60;
      phaseT += dt;
      // the nearest bug still alive, ahead of him
      var ahead = 9999.0;
      final xs = g.debugInsectXs();
      for (var i = 0; i < g.level.insects.length; i++) {
        if (g.killed.contains(i)) continue;
        final d = xs[i] - g.hx;
        if (d > -20 && d < ahead) ahead = d;
      }
      var move = 1.0;
      var run = true;
      switch (phase) {
        case 0: // run until the first bug is close
          if (ahead < 150) {
            phase = 1;
            phaseT = 0;
          }
          break;
        case 1: // stand still and let it come
          move = 0;
          if (ahead < 52 && g.onGround) {
            hold = 10;
            phase = 2;
            phaseT = 0;
          }
          break;
        case 2: // in the air over it
          move = 0;
          if (g.killed.isNotEmpty || phaseT > 1.6) {
            phase = 3;
            phaseT = 0;
          }
          break;
        case 3: // run for the canal and jump it
          if (g.onGround && g.hx > 1490 && g.hx < 1560) {
            hold = 16;
            phase = 4;
            phaseT = 0;
          }
          break;
        case 4: // land on the far bank, then set up under the mushroom block
          if (g.onGround && g.hx > 1700) {
            phase = 5;
            phaseT = 0;
          }
          break;
        case 5: // creep under the block that holds the mushroom and bump it
          move = ((1766 - g.hx) / 60).clamp(-1.0, 1.0);
          run = false;
          if ((g.hx - 1766).abs() < 14 && g.onGround) {
            hold = 12;
            phase = 6;
            phaseT = 0;
          }
          break;
        case 6: // take the mushroom
          move = 0;
          if (g.big || phaseT > 1.8) {
            phase = 7;
            phaseT = 0;
          }
          break;
        default: // grown: he stands there, big
          move = 0;
          run = false;
          break;
      }
      g.analog = move;
      g.runHeld = run;
      g.jumpHeld = hold > 0;
      if (hold > 0) hold--;
      await tester.pump(const Duration(milliseconds: 16));
      if (n % 60 == 0 || (n > 220 && n % 20 == 0)) {
        print('T$n ph=$phase hx=${g.hx.toStringAsFixed(0)} '
            'ground=${g.onGround} killed=${g.killed} blocks=${g.blockUsed} '
            'dead=${g.dead} straw=${g.straw} vx=${g.vx.toStringAsFixed(0)} hy=${g.hy.toStringAsFixed(0)} ph=$phase hitStop=${g.hitStop.toStringAsFixed(2)} frozen=${g.frozen} fin=${g.finished} paused=${g.paused}');
      }
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('shots/mclip/f${n.toString().padLeft(3, '0')}.png'));
    }
    print('END hx=${g.hx.toStringAsFixed(0)} blocks=${g.blockUsed} '
        'killed=${g.killed} straw=${g.straw} big=${g.big} lives=${g.lives}');
    tester.takeException();
  });

  testWidgets('the hit that shrinks him', (tester) async {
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
    final g = st.game as app.GeidiGame;
    g.invuln = 0.0;
    g.big = true; // he is wearing the mushroom
    g.hx = 760.0;
    g.hy = 560.0;
    g.camX = 420.0;
    g.lastSafeX = g.hx;
    g.facingRight = true;
    for (var n = 0; n < 200; n++) {
      g.analog = 1.0;
      g.runHeld = false;
      await tester.pump(const Duration(milliseconds: 16));
      if (n % 40 == 0) {
        print('S$n hx=${g.hx.toStringAsFixed(0)} big=${g.big} '
            'lives=${g.lives} dead=${g.dead}');
      }
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('shots/sclip/f${n.toString().padLeft(3, '0')}.png'));
    }
    print('SHEND big=${g.big} lives=${g.lives} dead=${g.dead}');
    tester.takeException();
  });
}
