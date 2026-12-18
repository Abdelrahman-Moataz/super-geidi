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
  testWidgets('level', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    await tester.pumpWidget(const app.GeidiApp());
    await frames(tester, 90);
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    g.analog = 0.9;
    g.stickKnob = const Offset(50, 0);
    await frames(tester, 14);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/level.png'));
  });

  testWidgets('shop', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    // the level shot above turns the front door off; statics are shared per file
    app.GamePage.homeEnabled = true;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(const app.GeidiApp());
    await frames(tester, 60);
    await tester.tap(find.text('الدكان'));
    await frames(tester, 30);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/shop.png'));
  });

  testWidgets('roster', (tester) async {
    tester.view.physicalSize = const Size(430, 1560);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: app.RosterPage())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await frames(tester, 10);
    await expectLater(find.byType(app.RosterPage), matchesGoldenFile('shots/roster.png'));
  });
}
