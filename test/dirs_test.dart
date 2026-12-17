import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  for (final d in [1, 2, 3, 4, 5, 6, 7, 8, 0]) {
    testWidgets('dir $d', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          home: Directionality(
              textDirection: TextDirection.rtl, child: app.DirPage(dir: d))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump(const Duration(milliseconds: 40));
      await expectLater(find.byType(app.DirPage), matchesGoldenFile('dirs/d$d.png'));
    });
  }
}
