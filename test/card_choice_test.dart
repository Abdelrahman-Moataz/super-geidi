import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The two card shapes, each at phone size, for him to choose between.
Future<void> shot(WidgetTester tester, int style, String name) async {
  tester.view.physicalSize = const Size(844, 390);
  tester.view.devicePixelRatio = 1.0;
  app.GeidiGame.audioEnabled = false;
  app.Save.straw = 999;
  app.Save.ownedMask = 0xFFFF;
  app.Save.charIndex = 0;
  app.shopCardStyle = style;
  await tester.pumpWidget(const app.GeidiApp());
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  final shop = find.text('الدكان');
  if (shop.evaluate().isNotEmpty) {
    await tester.tap(shop.first);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }
  // no scroll: the first card sits at the top of the sheet, whole
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(name));
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 16));
    tester.takeException();
  }
  addTearDown(tester.view.reset);
}

// a thrower, scrolled into view: the weapon line has to read as a throw
Future<void> shotThrower(WidgetTester tester, String name) async {
  tester.view.physicalSize = const Size(844, 390);
  tester.view.devicePixelRatio = 1.0;
  app.GeidiGame.audioEnabled = false;
  app.Save.straw = 999;
  app.Save.ownedMask = 0xFFFF;
  app.Save.charIndex = 7;
  app.shopCardStyle = 1;
  await tester.pumpWidget(const app.GeidiApp());
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  final shop = find.text('الدكان');
  if (shop.evaluate().isNotEmpty) {
    await tester.tap(shop.first);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }
  await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -2050));
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(name));
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 16));
    tester.takeException();
  }
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('card A, collectible', (tester) async {
    await shot(tester, 1, 'shots/card_a.png');
  });
  testWidgets('card B, player card', (tester) async {
    await shot(tester, 2, 'shots/card_b.png');
  });
  testWidgets('card A on a thrower', (tester) async {
    await shotThrower(tester, 'shots/card_a_thrower.png');
  });
}
