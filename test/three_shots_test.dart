import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The two things he reported, captured as they render in the game itself.
void main() {
  testWidgets('the shop card as it ships', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    app.GeidiGame.audioEnabled = false;
    app.Save.straw = 999;
    app.Save.ownedMask = 0xFFFF;
    app.Save.charIndex = 0;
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
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/card_live.png'));
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 16));
      tester.takeException();
    }
    addTearDown(tester.view.reset);
  });

  testWidgets('walking up to a bug and past it', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    app.GeidiGame.audioEnabled = false;
    app.Save.straw = 0;
    final g = app.GeidiGame();
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: g)));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    g.startLevel(0);
    g.demo = false;
    g.demoRequested = false;
    await tester.pump(const Duration(milliseconds: 16));
    final bugX = g.debugInsectXs()[0];
    g.camX = bugX - 430;
    g.hx = bugX - 60;
    g.hy = g.debugInsectYs()[0] + 18;
    g.facingRight = true;
    for (var i = 0; i < 22; i++) {
      g.analog = 1.0;
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('PROXIMITY hx=${g.hx.toStringAsFixed(0)} '
        'bug=${g.debugInsectXs()[0].toStringAsFixed(0)} '
        'killed=${g.killed.length} hearts=${g.hearts} dead=${g.dead}');
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/proximity.png'));
    await tester.pumpWidget(const SizedBox());
    addTearDown(tester.view.reset);
  });
}
