import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

/// Frames one stretch of a level. [camX] is the world x at the left edge, so
/// the bugs can be placed deliberately instead of wherever the follow-camera
/// happens to land: the hero goes 470 world px into the view, which is inside
/// the camera's dead zone, so the view stays where it was put.
Future<void> shot(WidgetTester tester, int land, int index, double camX,
    String name,
    {Size size = const Size(1600, 738), double heroOff = 470}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  addTearDown(() => app.GamePage.homeEnabled = true);
  await tester.pumpWidget(MaterialApp(
      home: app.GamePage(startLand: land, startLevelIndex: index)));
  await frames(tester, 96);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  final g = st.game as app.GeidiGame;
  g.invuln = 999;
  g.camX = camX;
  g.hx = camX + heroOff;
  g.hy = 560;
  g.lastSafeX = g.hx;
  g.facingRight = true;
  await frames(tester, 20);
  final rows = <String>[];
  for (var i = 0; i < g.level.insects.length; i++) {
    final k = g.level.insectKind[i];
    final ox = g.level.insects[i].dx + (g.insOff[i] ?? 0.0);
    rows.add('k$k x=${(ox - camX).toStringAsFixed(0)}');
  }
  // ignore: avoid_print
  print('$name cam=${g.camX.toStringAsFixed(0)} hero=${(g.hx - camX).toStringAsFixed(0)} '
      '${rows.join(' ')}');
  g.invuln = 0;
  await frames(tester, 2);
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  testWidgets('field', (t) => shot(t, 0, 2, 520, 'bugs5_field'));
  testWidgets('canal', (t) => shot(t, 1, 3, 340, 'bugs5_canal'));
  testWidgets('canal frog', (t) => shot(t, 1, 5, 1050, 'bugs5_canal_frog', heroOff: 900));
  testWidgets('gran', (t) => shot(t, 2, 3, 663, 'bugs5_gran'));
  testWidgets('nakhl', (t) => shot(t, 3, 3, 663, 'bugs5_nakhl'));
  testWidgets('sahra', (t) => shot(t, 4, 3, 663, 'bugs5_sahra'));
  testWidgets('moth', (t) => shot(t, 2, 2, 800, 'c_moth'));
  testWidgets('bat', (t) => shot(t, 3, 2, 820, 'c_bat'));
  testWidgets('wasp', (t) => shot(t, 4, 2, 900, 'c_wasp'));
  testWidgets('spider', (t) => shot(t, 1, 1, 1300, 'c_spider'));
  testWidgets('bee', (t) => shot(t, 0, 2, 560, 'c_bee'));
  testWidgets('dragonfly', (t) => shot(t, 1, 3, 700, 'c_dragon'));
}
