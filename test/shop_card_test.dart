import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The card, at the size he sees it: a phone held sideways.
void main() {
  testWidgets('shop card at phone size', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.Save.straw = 999;
    app.Save.ownedMask = 0x3;
    app.Save.charIndex = 1;
    await tester.pumpWidget(const app.GeidiApp());
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    // open the shop the way the home screen does
    final btn = find.text('الدكان');
    if (btn.evaluate().isNotEmpty) {
      await tester.tap(btn.first);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }
    // one whole card in view: the sheet scrolls, and at 390 px the first card
    // starts under the header
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -70));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/shop_card.png'));
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 16));
      tester.takeException();
    }
  });
}
