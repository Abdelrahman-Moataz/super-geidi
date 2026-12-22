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
  testWidgets('the boss level is a fight, start to finish', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(MaterialApp(
        home: app.GamePage(startLand: 0, startLevelIndex: app.fieldLevelCount - 1)));
    await frames(tester, 4);
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    g.invuln = 999;
    // the arena: one flat floor and nothing else on it
    expect(g.level.boss, true);
    expect(g.level.insects, isEmpty);
    expect(g.level.water, isEmpty);
    expect(g.level.coins, isEmpty);
    expect(g.level.crates, isEmpty);
    expect(g.level.platforms, isEmpty);
    expect(g.level.obstacles, isEmpty);
    expect(g.level.ground.length, 1);
    // put both of them in frame instead of walking the length of the level
    g.hx = 700;
    g.lastSafeX = 700;
    g.hy = 560;
    g.level.bossX = 960;
    g.bossX = 960;
    g.level.bossMin = 800;
    g.level.bossMax = 1030;
    g.facingRight = true;
    // 1) the red warning, while it is still underground
    await frames(tester, 24);
    expect(g.bossArose, false);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/boss_warn.png'));
    // 2) it breaks out of the ground
    while (!g.bossArose && g.bossIntroT < 1.9) {
      g.invuln = 999;
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 16));
    // ignore: avoid_print
    print('RISE entry=${g.bossEntryT} arose=${g.bossArose} phase=${g.bossPhase}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/boss_rise.png'));
    // 3) standing, three pips over its head, the hint line still up
    while (!g.bossArose) {
      g.invuln = 999;
      await tester.pump(const Duration(milliseconds: 16));
    }
    await frames(tester, 20);
    // ignore: avoid_print
    print('STAND phase=${g.bossPhase} hp=${g.bossHp}/${g.bossMaxHp} '
        'hint=${g.bossHintT} x=${g.bossX} hx=${g.hx} cam=${g.camX}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/boss.png'));
    // 4) the charge
    for (var i = 0; i < 400 && g.bossPhase != 2; i++) {
      g.invuln = 999;
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 100));
    g.invuln = 0.01;
    await tester.pump(const Duration(milliseconds: 16));
    // ignore: avoid_print
    print('CHARGE phase=${g.bossPhase} bossX=${g.bossX} hx=${g.hx} hearts=${g.hearts}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/boss_charge.png'));
    // 5) spent and quiet: the pulse says this is the hit window
    for (var i = 0; i < 400 && g.bossPhase != 3; i++) {
      g.invuln = 999;
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 120));
    g.invuln = 999;
    await tester.pump(const Duration(milliseconds: 16));
    // ignore: avoid_print
    print('SPENT phase=${g.bossPhase} hp=${g.bossHp}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/boss_spent.png'));
    // 6) one hit landed: the pips drop by one
    g.bossHp = 2;
    await tester.pump(const Duration(milliseconds: 16));
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/boss_hits.png'));
  });
}
