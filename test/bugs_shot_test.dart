import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<void> shot(WidgetTester tester, int land, int index, double hx, String name,
    {Size size = const Size(780, 360)}) async {
  tester.view.physicalSize = size;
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
  g.hx = hx;
  g.hy = 560;
  g.lastSafeX = hx;
  g.facingRight = true;
  await frames(tester, 24);
  g.invuln = 0;
  await frames(tester, 2);
  // ignore: avoid_print
  print('$name bugs=${g.level.insects.length} kinds=${g.level.insectKind} at=${g.level.insects.map((o) => o.dx).toList()}');
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  testWidgets('field bugs', (t) => shot(t, 0, 2, 1060, 'bugs_field2'));
  testWidgets('canal bugs', (t) => shot(t, 1, 1, 700, 'bugs_canal2'));
  testWidgets('canal bugs wide',
      (t) => shot(t, 1, 1, 2300, 'bugs_canal_wide', size: const Size(1600, 738)));
  testWidgets('canal bugs wide2',
      (t) => shot(t, 1, 1, 900, 'bugs_canal_wide2', size: const Size(1600, 738)));
  for (final idx in [2, 3, 4, 5]) {
    testWidgets('canal scan $idx', (t) =>
        shot(t, 1, idx, 1500, 'canal_scan$idx', size: const Size(1600, 738)));
  }
}
