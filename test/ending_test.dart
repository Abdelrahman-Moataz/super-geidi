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
  testWidgets('the last level of the last land ends the story',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    app.GeidiApp.loadFonts = false;
    await tester.pumpWidget(const app.GeidiApp());
    await frames(tester, 40);
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    // stand on the last level of the desert, then reach its flag
    g.land = 4;
    g.levelIndex = app.fieldLevelCount - 1;
    g.startLevel(app.fieldLevelCount - 1);
    await frames(tester, 10);
    expect(find.text('خلصت الحكاية'), findsNothing);
    // the desert ends with the lizard king, and the flag only counts once it
    // is down
    g.bossDown = true;
    g.bossHp = 0;
    g.hx = g.level.flagX + 10;
    await frames(tester, 200);
    expect(find.text('خلصت الحكاية'), findsOneWidget);
    // take the ending down before the test ends: its scene animates forever,
    // and a live controller outliving the tree is an error in the framework
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    tester.takeException();
  });

  testWidgets('the ending screen', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    await tester.pumpWidget(const app.GeidiApp());
    await frames(tester, 30);
    await tester.pumpWidget(const MaterialApp(home: app.GamePage(startEnding: true)));
    await frames(tester, 60);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('goldens/ending.png'));
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    tester.takeException();
  });
}
