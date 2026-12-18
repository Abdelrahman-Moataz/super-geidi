import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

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
  GeidiGame.audioEnabled = false;
  GeidiApp.loadFonts = false;
  testWidgets('level card through the home route starts its own level', (t) async {
    // the levels are locked behind a fresh save; unlock so the tap can route
    Save.doneMask = 0x7;
    Save.done2Mask = 0x7;
    addTearDown(() {
      Save.doneMask = 0;
      Save.done2Mask = 0;
    });
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: HomePage()));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('المراحل'));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    final pages = find.byType(GamePage).evaluate().length;
    print('GAMEPAGES $pages');
    print('BEFORE ${(t.state(find.byType(GamePage).last) as dynamic).game.levelIndex}');
    await t.tap(find.text('2'));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final st = t.state(find.byType(GamePage).last);
    print('AFTER ${(st as dynamic).game.levelIndex} "${(st as dynamic).game.level.label}"');
    expect((st as dynamic).game.levelIndex as int, 1);
    await settle(t);
  });
}
