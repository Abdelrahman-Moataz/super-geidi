import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// Records the insects moving in a real level, frame by frame, so the motion can
// be judged as motion: 3 seconds at 60 fps.
void main() {
  testWidgets('insect clip', (tester) async {
    tester.view.physicalSize = const Size(1280, 590);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(MaterialApp(
        home: app.GamePage(startLand: 0, startLevelIndex: 18)));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    g.invuln = 0;
    g.camX = 1400;
    g.hx = 1400 + 470;
    g.hy = 560;
    g.lastSafeX = g.hx;
    g.facingRight = true;
    // ignore: avoid_print
    print('clip kinds=${g.level.insectKind} at=${g.level.insects.map((o) => o.dx).toList()}');
    for (var n = 0; n < 480; n++) {
      await tester.pump(const Duration(milliseconds: 16));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('shots/clip/f${n.toString().padLeft(3, '0')}.png'));
    }
    tester.takeException();
  });
}
