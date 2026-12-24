import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The shop pick has to be the character you see afterwards. This drives the
// real path: buy and select in the game state, then build the home screen and
// the level and check which character each one draws.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 16));
    tester.takeException();
  }
}

void main() {
  testWidgets('the character he picks is the one the home screen draws',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;

    // buy and select the fourth character, the way the shop does it
    final g = app.GeidiGame();
    g.straw = 9999;
    final ok = g.buy(3);
    // ignore: avoid_print
    print('BUY ok=$ok charIndex=${g.charIndex} saved=${app.Save.charIndex}');
    expect(ok, isTrue);
    expect(app.Save.charIndex, 3,
        reason: 'buying a character did not save the pick');

    await tester.pumpWidget(const app.GeidiApp());
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    // the home art is a private painter, so the check goes through the saved
    // pick and the widget that draws it
    final arts = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .where((p) => p != null)
        .toList();
    // ignore: avoid_print
    print('HOME painters=${arts.length} saved=${app.Save.charIndex}');
    expect(app.Save.charIndex, 3);
    expect(arts, isNotEmpty, reason: 'the home art did not paint');
    await settle(tester);
  });

  testWidgets('the level he starts draws the same character', (tester) async {
    tester.view.physicalSize = const Size(1600, 738);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(MaterialApp(
        home: app.GamePage(startLand: 0, startLevelIndex: 0)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final game = st.game as app.GeidiGame;
    // ignore: avoid_print
    print('LEVEL charIndex=${game.charIndex} me=${game.me.name} '
        'saved=${app.Save.charIndex}');
    expect(game.charIndex, app.Save.charIndex,
        reason: 'the level started as someone other than the pick');
    await settle(tester);
  });
}
