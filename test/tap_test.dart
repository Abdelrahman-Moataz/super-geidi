import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  testWidgets('start button leaves the front door', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    await tester.pumpWidget(const app.GeidiApp());
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('ابدأ اللعبة'), findsOneWidget);
    await tester.tap(find.text('ابدأ اللعبة'));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('ابدأ اللعبة'), findsNothing);
  });
}
