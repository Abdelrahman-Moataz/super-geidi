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
  for (var land = 0; land < 5; land++) {
    testWidgets('land $land shot', (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      app.GeidiGame.audioEnabled = false;
      app.GamePage.homeEnabled = false;
      await tester.pumpWidget(const app.GeidiApp());
      await frames(tester, 60);
      final st = tester.state(find.byType(app.GamePage)) as dynamic;
      final g = st.game as app.GeidiGame;
      g.land = land;
      g.startLevel(0);
      await frames(tester, 30);
      await expectLater(
          find.byType(MaterialApp), matchesGoldenFile('landshots/land$land.png'));
    });
  }
}
