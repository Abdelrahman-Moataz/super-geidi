import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// One frame of the throw, at gameplay size, so the prop in the air can be
// looked at rather than only measured.
void main() {
  testWidgets('a frame of the throw', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    addTearDown(() => app.GamePage.homeEnabled = true);
    app.Save.charIndex = 7; // حسن البطيخ, the melon
    app.Save.ownedMask = 0xFFFF;
    await tester.pumpWidget(MaterialApp(
        home: app.GamePage(startLand: 0, startLevelIndex: 0)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    g.demo = false;
    g.demoRequested = false;
    final bugX = g.debugInsectXs()[0];
    g.hx = bugX - 150;
    await tester.pump(const Duration(milliseconds: 16));
    // walk right first, so he throws the way he is facing
    g.analog = 1.0;
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    g.analog = 0;
    // the double tap a player makes
    final size = tester.getSize(find.byType(app.GamePage));
    final o = Offset(size.width * 0.7, size.height * 0.7);
    await tester.tapAt(o);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(o);
    for (var i = 0; i < 22; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    // ignore: avoid_print
    print('SHOT out=${g.propOut.toStringAsFixed(2)} '
        'prop=(${g.propX.toStringAsFixed(0)},${g.propY.toStringAsFixed(0)}) '
        'kills=${g.killed.length} hx=${g.hx.toStringAsFixed(0)} hy=${g.hy.toStringAsFixed(0)} cam=${g.camX.toStringAsFixed(0)}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/throw_frame.png'));
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 16));
      tester.takeException();
    }
  });
}
