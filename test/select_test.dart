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

void main() {
  testWidgets('each level card starts its own level', (t) async {
    for (final n in ['1', '2', '3']) {
      await pumpPhone(t, const GamePage(startSelect: true));
      await t.tap(find.text(n), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 200));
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
  });
}
