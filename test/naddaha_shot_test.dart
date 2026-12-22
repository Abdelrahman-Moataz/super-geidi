import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

void main() {
  testWidgets('النداهة in the canal land', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(MaterialApp(
        home: app.GamePage(
            startLand: 1, startLevelIndex: app.fieldLevelCount - 1)));
    await frames(tester, 4);
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    expect(g.level.boss, true);
    expect(g.level.bossKind, 1);
    expect(g.level.water, isEmpty);
    expect(g.level.coins, isEmpty);
    expect(g.level.insects, isEmpty);
    expect(g.level.ground.length, 1);
    g.invuln = 999;
    g.hx = 700;
    g.lastSafeX = 700;
    g.hy = 560;
    g.level.bossX = 980;
    g.bossX = 980;
    g.facingRight = true;
    // the warning, while she is still underground
    await frames(tester, 20);
    expect(g.bossArose, false);
    g.invuln = 0;
    await frames(tester, 2);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/naddaha_warn.png'));
    // she comes up out of the ground
    while (!g.bossArose) {
      g.invuln = 999;
      await tester.pump(const Duration(milliseconds: 16));
    }
    await frames(tester, 12);
    g.invuln = 0;
    await frames(tester, 2);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/naddaha_rise.png'));
    await frames(tester, 20);
    // ignore: avoid_print
    print('CALL phase=${g.bossPhase} hp=${g.bossHp} hx=${g.hx} bossX=${g.bossX}');
    g.invuln = 0;
    await frames(tester, 2);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/naddaha_call.png'));
    // the call drags him in
    await frames(tester, 60);
    // ignore: avoid_print
    print('PULLED hx=${g.hx} bossX=${g.bossX}');
    // she goes quiet: the window
    for (var i = 0; i < 400 && g.bossPhase != 1; i++) {
      g.invuln = 999;
      await tester.pump(const Duration(milliseconds: 16));
    }
    g.invuln = 0;
    await frames(tester, 2);
    // ignore: avoid_print
    print('SILENT phase=${g.bossPhase} hx=${g.hx}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/naddaha_silent.png'));
  });
}
