import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> pumpFor(WidgetTester tester, int frames) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

void main() {
  testWidgets('home screen, portrait and landscape', (tester) async {
    app.GeidiGame.audioEnabled = false;
    for (final sz in const [Size(390, 844), Size(844, 390)]) {
      tester.view.physicalSize = sz;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const app.GeidiApp());
      await pumpFor(tester, 45);
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/home_${sz.width.toInt()}x${sz.height.toInt()}.png'));
    }
  });
}
