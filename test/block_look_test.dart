import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The blocks as he will see them: play size, then a zoom on the row.
void main() {
  testWidgets('block look', (tester) async {
    tester.view.physicalSize = const Size(1280, 590);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(MaterialApp(
        home: app.GamePage(startLand: 0, startLevelIndex: 0)));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    g.invuln = 0.0;
    g.camX = 1620.0;
    g.hx = 1830.0;
    g.hy = 560.0;
    g.lastSafeX = g.hx;
    // the mushroom and the flower beside the row, so they can be judged with it
    g.debugSpawnPickup(4, 1640.0, 430.0);
    g.debugSpawnPickup(5, 1962.0, 430.0);
    await tester.pump(const Duration(milliseconds: 16));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/b_row.png'));
    tester.takeException();
  });
}
