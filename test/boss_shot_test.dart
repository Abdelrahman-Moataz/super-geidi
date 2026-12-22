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
  testWidgets('the boss of the field', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(const MaterialApp(
        home: app.GamePage(startLand: 0, startLevelIndex: 2)));
    await frames(tester, 40);
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    // stand him just short of the boss so both are in frame
    g.invuln = 99;
    await frames(tester, 6);
    // put both of them on the same stretch of solid ground instead of walking
    // him the length of the level
    g.hx = 700;
    g.lastSafeX = 700;
    g.hy = 560;
    g.level.bossX = 960;
    g.bossX = 960;
    g.level.bossMin = 800;
    g.level.bossMax = 1030;
    g.facingRight = true;
    await frames(tester, 6);
    // ignore: avoid_print
    print('BOSSX=${g.level.bossX} FLAG=${g.level.flagX} HX=${g.hx} CAM=${g.camX} S=${g.size} BOSSHP=${g.bossHp} PHASE=${g.bossPhase}');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/boss.png'));
    // let it wind up and run at him, then catch it mid-charge
    for (var i = 0; i < 200 && g.bossPhase != 2; i++) {
      g.invuln = 100; // keep him untouchable while the beetle winds up
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 100));
    g.invuln = 0.01; // he blinks while invulnerable; this frame is the picture
    await tester.pump(const Duration(milliseconds: 16));
    // ignore: avoid_print
    print('CHARGE phase=${g.bossPhase} bossX=${g.bossX} hx=${g.hx} cam=${g.camX} '
        'dead=${g.dead} dieAt=${g.dieAt} hearts=${g.hearts} inv=${g.invuln} finished=${g.finished}');
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/boss_charge.png'));
  });
}
