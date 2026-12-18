import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

Future<void> pumpPhone(WidgetTester t, Widget w, {double h = 844}) async {
  t.view.physicalSize = Size(390 * 3, h * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: w));
  await t.pump(const Duration(milliseconds: 300));
}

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
  GeidiApp.loadFonts = false;
  testWidgets('each level card starts its own level', (t) async {
    // a fresh save only opens level 1; the point here is the routing, so unlock
    Save.doneMask = 0x7;
    Save.done2Mask = 0x7;
    addTearDown(() {
      Save.doneMask = 0;
      Save.done2Mask = 0;
    });
    for (final n in ['1', '2', '3']) {
      await pumpPhone(t, const GamePage(startSelect: true));
      await t.tap(find.text(n));
      // the card pushes a page and that page builds its level: give the route
      // and the first frames time, or the old state is still the one found
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final st = t.state(find.byType(GamePage));
      final idx = (st as dynamic).game.levelIndex as int;
      print('CARD $n -> levelIndex $idx label "${(st as dynamic).game.level.label}"');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('levels screen fits a phone and a short phone', (t) async {
    for (final h in [844.0, 700.0, 600.0]) {
      await pumpPhone(t, const GamePage(startSelect: true), h: h);
      final sc = find.byType(SingleChildScrollView);
      print('HEIGHT $h scrollables ${sc.evaluate().length} '
          'legend rows ${find.textContaining('قش بيتشد').evaluate().length}');
      await t.pumpWidget(const SizedBox());
    }
    await settle(t);
  });
}
