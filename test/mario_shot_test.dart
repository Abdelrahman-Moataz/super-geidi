import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<dynamic> start(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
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
  return st.game as app.GeidiGame;
}

void main() {
  testWidgets('blocks and the grown hero', (tester) async {
    final g = await start(tester, const Size(1280, 590));
    g.invuln = 0.0;
    g.camX = 1500.0;
    g.hx = 1800.0;
    g.hy = 560.0;
    g.lastSafeX = g.hx;
    await tester.pump(const Duration(milliseconds: 16));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/m_blocks.png'));
    g.big = true;
    g.flower = true;
    await tester.pump(const Duration(milliseconds: 16));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/m_big.png'));
    tester.takeException();
  });

  testWidgets('the phone tray with three buttons', (tester) async {
    final g = await start(tester, const Size(844, 390));
    g.invuln = 0.0;
    await tester.pump(const Duration(milliseconds: 16));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/m_phone.png'));
    tester.takeException();
  });
}
