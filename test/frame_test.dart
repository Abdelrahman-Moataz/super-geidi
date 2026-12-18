import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> pumpFor(WidgetTester tester, int frames) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

void main() {
  testWidgets('frames', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    await tester.pumpWidget(const app.GeidiApp());
    await pumpFor(tester, 90);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/1_start.png'));

    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    // walk cycle driven through the thumbstick: stick pushed right, he walks
    g.analog = 0.9;
    g.stickKnob = const Offset(50, 0);
    await pumpFor(tester, 12);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/w1.png'));
    await pumpFor(tester, 6);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/w2.png'));
    await pumpFor(tester, 6);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/w3.png'));
    g.vy = -620;
    g.onGround = false;
    await pumpFor(tester, 5);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/w4.png'));
    g.analog = 0;
    g.stickKnob = Offset.zero;
    await pumpFor(tester, 30);

    g.debugHitCrate(0);
    await pumpFor(tester, 8);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/2_crate_open.png'));

    g.hx = 250;
    await pumpFor(tester, 45);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/3_power_hud.png'));

  });

  // The shop is reached from the front door now, not from a button in the game,
  // so this is its own test: home on, tap الدكان, buy one character end to end.
  testWidgets('shop through the front door', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    app.GeidiGame.audioEnabled = false;
    // the test above leaves this off, and tests in a file share statics
    app.GamePage.homeEnabled = true;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(const app.GeidiApp());
    await pumpFor(tester, 60);

    await tester.tap(find.text('الدكان'));
    await pumpFor(tester, 20);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/4_shop.png'));

    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    // a purchase end to end: 60 قش buys حمدي at 15, switches to him, keeps 45
    g.straw = 60;
    await pumpFor(tester, 2);
    await tester.tap(find.text('حمدي الشاطر'));
    await pumpFor(tester, 6);
    expect(g.charIndex, 1);
    expect(g.straw, 45);
    expect(g.owns(1), isTrue);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/5_bought.png'));
  });
}
