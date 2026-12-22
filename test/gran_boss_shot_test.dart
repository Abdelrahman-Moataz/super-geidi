import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<void> boss(WidgetTester tester, int settle, String name,
    {int variant = 0}) async {
  tester.view.physicalSize = const Size(1600, 738);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  addTearDown(() => app.GamePage.homeEnabled = true);
  await tester.pumpWidget(MaterialApp(
      home: app.GamePage(startLand: 2, startLevelIndex: 19)));
  await frames(tester, 190);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  final g = st.game as app.GeidiGame;
  g.invuln = 999;
  g.camX = g.bossX - 700;
  g.hx = g.bossX - 230;
  g.hy = 560;
  g.lastSafeX = g.hx;
  g.facingRight = true;
  g.bossVariant = variant;
  await frames(tester, settle);
  // ignore: avoid_print
  print('$name boss=${g.level.boss} kind=${g.level.bossKind} '
      'bossX=${g.bossX.toStringAsFixed(0)} phase=${g.bossPhase} '
      't=${g.bossT.toStringAsFixed(2)} hp=${g.bossHp} arose=${g.bossArose}');
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  testWidgets('tell', (t) => boss(t, 70, 'boss_gran_tell'));
  testWidgets('slam', (t) => boss(t, 110, 'boss_gran_slam'));
  testWidgets('open', (t) => boss(t, 130, 'boss_gran_open'));
  testWidgets('form2', (t) => boss(t, 70, 'boss_gran_form2', variant: 1));
  testWidgets('form3', (t) => boss(t, 70, 'boss_gran_form3', variant: 2));
}
