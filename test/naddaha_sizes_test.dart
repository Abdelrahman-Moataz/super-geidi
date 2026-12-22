import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

// The two fights at the two sizes he plays on: the small phone in landscape
// and the wider one. Same beats, so the pictures can be compared side by side.
Future<void> shoot(WidgetTester tester, Size size, String prefix) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  addTearDown(() => app.GamePage.homeEnabled = true);
  await tester.pumpWidget(MaterialApp(
      home: app.GamePage(startLand: 1, startLevelIndex: 2)));
  await frames(tester, 4);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  final g = st.game as app.GeidiGame;
  g.invuln = 999;
  g.hx = 700;
  g.lastSafeX = 700;
  g.hy = 560;
  g.level.bossX = 980;
  g.bossX = 980;
  g.facingRight = true;
  await frames(tester, 18);
  g.invuln = 0;
  await frames(tester, 2);
  await expectLater(find.byType(MaterialApp),
      matchesGoldenFile('shots/${prefix}_warn.png'));
  while (!g.bossArose) {
    g.invuln = 999;
    await tester.pump(const Duration(milliseconds: 16));
  }
  await frames(tester, 26);
  g.invuln = 0;
  await frames(tester, 2);
  await expectLater(find.byType(MaterialApp),
      matchesGoldenFile('shots/${prefix}_call.png'));
  for (var i = 0; i < 400 && g.bossPhase != 1; i++) {
    g.invuln = 999;
    await tester.pump(const Duration(milliseconds: 16));
  }
  g.invuln = 0;
  await frames(tester, 2);
  await expectLater(find.byType(MaterialApp),
      matchesGoldenFile('shots/${prefix}_silent.png'));
}

void main() {
  testWidgets('النداهة at 640x360', (tester) async {
    await shoot(tester, const Size(640, 360), 'n640');
  });
  testWidgets('النداهة at 780x360', (tester) async {
    await shoot(tester, const Size(780, 360), 'n780');
  });
}
