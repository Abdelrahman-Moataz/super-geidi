import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<dynamic> startNakhl(WidgetTester tester) async {
  tester.view.physicalSize = const Size(844, 390);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiApp.loadFonts = true;
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  await tester.pumpWidget(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: app.GamePage(startLevelIndex: 0, startLand: 3)));
  await frames(tester, 40);
  final st = tester.state(find.byType(app.GamePage)) as dynamic;
  return st.game;
}

Future<void> settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)));
    await tester.pump(const Duration(milliseconds: 16));
    tester.takeException();
  }
}

void main() {
  testWidgets('a falling cluster costs a heart, the shake and the heap do not',
      (tester) async {
    final g = await startNakhl(tester);
    g.hx = 880.0;
    g.hy = 560.0;
    g.invuln = 0.0;
    // this test is about the palms, not the bugs: clear them so a beetle
    // walking into him cannot cost a heart and hide the hazard being tested
    g.level.insects.clear();
    final start = g.hearts as int;

    g.t = 0.6;
    await frames(tester, 1);
    print('SHAKE hearts $start -> ${g.hearts}');
    expect(g.hearts, start, reason: 'a shaking palm is the warning');

    g.t = 2.2;
    await frames(tester, 1);
    print('HEAP hearts $start -> ${g.hearts}');
    expect(g.hearts, start, reason: 'the heap is flat and harmless');

    g.t = 1.45;
    g.invuln = 0.0;
    await frames(tester, 1);
    print('FALL hearts $start -> ${g.hearts}');
    expect(g.hearts, start - 1, reason: 'the falling cluster is the hazard');

    await settle(tester);
  });

  testWidgets('النخل opens only when الجرن is finished', (tester) async {
    app.Save.loaded = true;
    app.Save.done3Mask = 0x3;
    expect(app.Save.nakhlOpen, isFalse);
    app.Save.done3Mask = 0xFFFFF; // every level of the land before
    expect(app.Save.nakhlOpen, isTrue);
    app.Save.done3Mask = 0;
    app.Save.loaded = false;
  });
}
