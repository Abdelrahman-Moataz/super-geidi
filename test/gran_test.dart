import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<dynamic> startGran(WidgetTester tester) async {
  tester.view.physicalSize = const Size(844, 390);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiApp.loadFonts = true;
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  await tester.pumpWidget(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: app.GamePage(startLevelIndex: 0, startLand: 2)));
  await frames(tester, 40);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  return st.game;
}

// the three beats of the fire cycle, as the game reads them
const double smokeAt = 0.5; // q = 0.5, still smoking
const double flameAt = 1.6; // q = 1.6, burning
const double ashAt = 3.0; // q = 3.0, ash

// The Cairo font finishes loading through a platform message. In a fake-async
// test that can land after the tree is torn down, and Flutter reports the
// leftover font-change callback as "an animation is still running".
Future<void> settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)));
    await tester.pump(const Duration(milliseconds: 16));
    tester.takeException();
  }
}

void main() {
  testWidgets('a burning fire costs a heart, the smoke and the ash do not',
      (tester) async {
    final g = await startGran(tester);
    g.hx = 780.0; // the first fire of الجرن's first level
    g.hy = 560.0;
    g.invuln = 0.0;
    final start = g.hearts as int;

    g.t = smokeAt;
    await frames(tester, 1);
    print('SMOKE hearts $start -> ${g.hearts}');
    expect(g.hearts, start, reason: 'smoke is the warning, not the hazard');

    g.t = ashAt;
    await frames(tester, 1);
    print('ASH hearts $start -> ${g.hearts}');
    expect(g.hearts, start, reason: 'ash is the floor he crosses on');

    g.t = flameAt;
    g.hy = 500.0; // over it, not in it
    g.invuln = 0.0;
    await frames(tester, 1);
    print('OVER hearts $start -> ${g.hearts}');
    expect(g.hearts, start, reason: 'a jump clears the flame');

    g.hy = 560.0;
    g.hx = 780.0;
    g.invuln = 0.0;
    g.t = flameAt;
    await frames(tester, 1);
    print('FLAME hearts $start -> ${g.hearts}');
    expect(g.hearts, start - 1, reason: 'the burning beat is the hazard');

    await settle(tester);
  });

  testWidgets('الجرن opens only when الترعة is finished', (tester) async {
    app.Save.loaded = true;
    app.Save.done2Mask = 0x3;
    expect(app.Save.granOpen, isFalse, reason: 'two of three done is not done');
    app.Save.done2Mask = 0xFFFFF; // every level of the land before
    expect(app.Save.granOpen, isTrue, reason: 'all three of الترعة opens الجرن');
    app.Save.done2Mask = 0;
    app.Save.loaded = false;
  });
}
