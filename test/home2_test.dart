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
  testWidgets('home, then start, then shop, then back', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    await tester.pumpWidget(const app.GeidiApp());
    await frames(tester, 40);
    expect(find.text('ابدأ اللعبة'), findsOneWidget);
    expect(find.text('الدكان'), findsOneWidget);
    expect(find.text('المراحل'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/home.png'));

    await tester.tap(find.text('ابدأ اللعبة'));
    await frames(tester, 30);
    expect(find.byType(app.GamePage), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/home_level.png'));
  });

  testWidgets('shop from home and back', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    await tester.pumpWidget(const app.GeidiApp());
    await frames(tester, 30);
    await tester.tap(find.text('الدكان'));
    await frames(tester, 30);
    expect(find.text('جعيدي'), findsWidgets);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/home_shop.png'));
    await tester.tap(find.text('رجوع'));
    await frames(tester, 20);
    expect(find.text('ابدأ اللعبة'), findsOneWidget);
  });
}
