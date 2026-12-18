import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  testWidgets('level card through the home route starts its own level', (t) async {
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
    final st = t.state(find.byType(GamePage).last);
    print('BEFORE ${(st as dynamic).game.levelIndex}');
    await t.tap(find.text('2'), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    print('AFTER ${(st as dynamic).game.levelIndex} "${(st as dynamic).game.level.label}"');
  });
}
