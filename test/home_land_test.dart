import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  testWidgets('home landscape', (tester) async {
    tester.view.physicalSize = const Size(1600, 813);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: app.HomePage()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    tester.takeException();
    await expectLater(find.byType(app.HomePage), matchesGoldenFile('shots/home_land.png'));
  });
}
