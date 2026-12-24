import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// Three frames of the throw at gameplay size: the prop in flight, the hit, and
// the prop arriving back. The throw is started through the same flag the double
// tap sets, so the frames show what a player sees.
void main() {
  testWidgets('three frames of the throw', (tester) async {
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
    g.hx = bugX + 150;
    // face right: a thumb on the right half is what does it in play, and the
    // field is set here so the capture does not depend on a touch that the
    // harness clears every frame
    g.facingRight = false;
    await tester.pump(const Duration(milliseconds: 16));

    // let the spawn grace expire: he blinks while it runs, and a capture that
    // lands on a blink frame shows an empty screen where he should be
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    g.hx = bugX + 150;
    g.facingRight = false;
    await tester.pump(const Duration(milliseconds: 16));
    g.strikeTap = true;
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    // ignore: avoid_print
    print('FLIGHT out=${g.propOut.toStringAsFixed(2)} '
        'prop=(${g.propX.toStringAsFixed(0)},${g.propY.toStringAsFixed(0)}) '
        'hx=${g.hx.toStringAsFixed(0)} facing=${g.facingRight}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/throw_flight.png'));

    // the hit
    for (var i = 0; i < 30 && g.killed.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    // ignore: avoid_print
    print('HIT hx=${g.hx.toStringAsFixed(0)} hy=${g.hy.toStringAsFixed(0)} cam=${g.camX.toStringAsFixed(0)} dead=${g.dead} '
        'kills=${g.killed.length} '
        'prop=(${g.propX.toStringAsFixed(0)},${g.propY.toStringAsFixed(0)}) '
        'bug=${g.debugInsectXs()[0].toStringAsFixed(0)}');
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/throw_hit.png'));

    // the return arriving
    for (var i = 0; i < 200 && !g.propBack; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    // ignore: avoid_print
    print('RETURN out=${g.propOut.toStringAsFixed(2)} '
        'prop=(${g.propX.toStringAsFixed(0)},${g.propY.toStringAsFixed(0)}) '
        'back=${g.propBack}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/throw_return.png'));

    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 16));
      tester.takeException();
    }
  });
}
