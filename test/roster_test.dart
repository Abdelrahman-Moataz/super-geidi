import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  for (final size in const [Size(1280, 720), Size(390, 844), Size(844, 390)]) {
    testWidgets('roster at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: app.RosterPage()));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
              'roster/r_${size.width.toInt()}x${size.height.toInt()}.png'));
    });
  }
}
