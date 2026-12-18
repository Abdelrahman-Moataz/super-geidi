import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The Cairo font finishes loading through a platform message. In a fake-async
// test that can land after the tree is torn down, and Flutter reports the
// leftover font-change callback as "an animation is still running". Dispose the
// tree inside the test, then let real async run so the callback fires while the
// binding is still watching.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    await tester.pump(const Duration(milliseconds: 16));
    tester.takeException();
  }
}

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
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('ابدأ اللعبة'), findsNothing);
    await settle(tester);
  });
}
