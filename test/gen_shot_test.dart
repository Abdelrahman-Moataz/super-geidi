import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<void> shot(WidgetTester tester, int land, int index, String name) async {
  tester.view.physicalSize = const Size(780, 360);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  addTearDown(() => app.GamePage.homeEnabled = true);
  await tester.pumpWidget(MaterialApp(
      home: app.GamePage(startLand: land, startLevelIndex: index)));
  await frames(tester, 6);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  final g = st.game as app.GeidiGame;
  g.invuln = 999;
  g.hx = 420;
  g.hy = 560;
  g.lastSafeX = 420;
  g.facingRight = true;
  await frames(tester, 20);
  g.invuln = 0;
  await frames(tester, 2);
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  testWidgets('field 11', (t) => shot(t, 0, 10, 'gen_field11'));
  testWidgets('canal 12', (t) => shot(t, 1, 11, 'gen_canal12'));
  testWidgets('nakhl 14', (t) => shot(t, 3, 13, 'gen_nakhl14'));
}
