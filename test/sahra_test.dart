import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<dynamic> startSahra(WidgetTester tester) async {
  tester.view.physicalSize = const Size(844, 390);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiApp.loadFonts = true;
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = false;
  await tester.pumpWidget(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: app.GamePage(startLevelIndex: 0, startLand: 4)));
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
  testWidgets('standing still in the soft sand costs a heart, running across '
      'it does not', (tester) async {
    final g = await startSahra(tester);
    // the second patch of مرحلة 1, well clear of the bugs on either side
    g.hx = 1720.0;
    g.camX = 1560.0;
    g.hy = 560.0;
    g.vx = 0.0;
    g.sinkT = 0.0;
    g.invuln = 0.0;
    final start = g.hearts as int;
    await frames(tester, 1);
    print('IDLE-IN hearts $start -> ${g.hearts} sinkT=${g.sinkT}');
    expect(g.hearts, start, reason: 'a beat of standing is not a hit');

    // about 1.4 s of standing still: the pit fills up and it costs a heart
    for (var i = 0; i < 90; i++) {
      g.vx = 0.0;
      await tester.pump(const Duration(milliseconds: 16));
    }
    tester.takeException();
    print('STILL hearts $start -> ${g.hearts} hx=${g.hx}');
    expect(g.hearts, start - 1, reason: 'standing still is what sinks him');
    expect(g.hx, lessThan(1720.0), reason: 'and it pushes him back out');

    await settle(tester);
  });

  testWidgets('crossing the patch at a run keeps every heart', (tester) async {
    final g = await startSahra(tester);
    g.hx = 1660.0;
    g.camX = 1500.0;
    g.hy = 560.0;
    g.sinkT = 0.0;
    g.invuln = 0.0;
    final start = g.hearts as int;
    // drive him with the same velocity the stick produces, frame by frame
    for (var i = 0; i < 40; i++) {
      g.vx = 300.0;
      g.hx = (g.hx as double) + 4.8;
      g.camX = (g.camX as double) + 4.8;
      await tester.pump(const Duration(milliseconds: 16));
    }
    tester.takeException();
    print('RUN hearts $start -> ${g.hearts} hx=${g.hx} sinkT=${g.sinkT}');
    expect(g.hx, greaterThan(1800.0), reason: 'he got across the patch');
    expect(g.hearts, start, reason: 'a run is the answer to the sand');

    await settle(tester);
  });

  testWidgets('الصحراوي opens only when النخل is finished', (tester) async {
    app.Save.loaded = true;
    app.Save.done4Mask = 0xFFFFE;
    expect(app.Save.sahraOpen, isFalse);
    app.Save.done4Mask = 0xFFFFF; // every level of the land before
    expect(app.Save.sahraOpen, isTrue);
    app.Save.done4Mask = 0;
    app.Save.loaded = false;
  });
}
