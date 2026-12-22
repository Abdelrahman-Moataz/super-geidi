import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

// The Cairo font finishes loading through a platform message. In a fake-async
// test that can land after the tree is torn down, and Flutter reports the
// leftover font-change callback as "an animation is still running". Let real
// async run once and pump, so the callback fires inside the test.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)));
    await tester.pump(const Duration(milliseconds: 16));
    tester.takeException();
  }
}

Future<dynamic> open(WidgetTester tester, int land, int index) async {
  tester.view.physicalSize = const Size(780, 360);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  addTearDown(() => app.GamePage.homeEnabled = true);
  await tester.pumpWidget(MaterialApp(
      home: app.GamePage(startLand: land, startLevelIndex: index)));
  await frames(tester, 4);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  return st.game as app.GeidiGame;
}

void main() {
  testWidgets('finishing a level goes on to the next one, not back to level one',
      (t) async {
    final g = await open(t, 0, 0);
    expect(g.levelIndex, 0);
    g.nextLevel();
    expect(g.levelIndex, 1);
    g.nextLevel();
    expect(g.levelIndex, 2);
    g.nextLevel();
    expect(g.levelIndex, 3, reason: 'level four must be reachable by playing');
    expect(g.land, 0);
    await frames(t, 2);
    await settle(t);
  });

  testWidgets('the end of a land leads into the next land', (t) async {
    final g = await open(t, 0, app.fieldLevelCount - 1);
    expect(g.levelIndex, 19);
    expect(g.isFinalLevel, isFalse);
    g.nextLevel();
    expect(g.land, 1);
    expect(g.levelIndex, 0);
    await frames(t, 2);
    await settle(t);
  });

  testWidgets('the hundredth level is the last one', (t) async {
    final g = await open(t, 4, app.fieldLevelCount - 1);
    expect(g.isFinalLevel, isTrue);
    g.nextLevel();
    expect(g.land, 4, reason: 'there is nothing after the last level');
    expect(g.levelIndex, 19);
    await frames(t, 2);
    await settle(t);
  });

  testWidgets('the level-select card opens the level it names', (t) async {
    final g = await open(t, 2, 7);
    expect(g.levelIndex, 7);
    expect(g.level.label, 'الجرن — مرحلة 8');
    await frames(t, 2);
    await settle(t);
  });
}
