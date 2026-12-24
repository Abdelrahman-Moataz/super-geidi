import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// Every character strikes with something, and the shop card, the idle pose and
// the swing all draw that same thing.

void main() {
  test('every character in the shop has a weapon of its own', () {
    for (var i = 0; i < cast.length; i++) {
      final me = cast[i];
      // ignore: avoid_print
      print('${me.name}: weapon=${me.weapon} carry=${me.carry}');
      expect(me.weapon, inInclusiveRange(0, 12), reason: '${me.name} has none');
    }
    // and they are not all the same one: the shop has to read as a choice
    // ten characters, ten weapons: no two read the same in the shop
    final kinds = cast.map((c) => c.weapon).toSet();
    expect(kinds.length, cast.length,
        reason: 'two characters still hold the same weapon');
  });

  testWidgets('a strip of all ten, standing and mid-swing', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    GeidiGame.audioEnabled = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            backgroundColor: const Color(0xFF8CC0F0),
            body: CustomPaint(painter: _StripPainter()))));
    await tester.pump(const Duration(milliseconds: 32));
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/weapons_strip.png'));
  });
}

class _StripPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < cast.length; i++) {
      final col = i % 5, row = i ~/ 5;
      final x = 160.0 + col * 300;
      final y = 300.0 + row * 400;
      // standing
      drawHeroStyle(canvas,
          me: cast[i], at: Offset(x - 70, y), t: 0.4, vx: 0, scale: 1.7, style: 3);
      // and mid-swing, so the weapon is seen doing its job
      drawHeroStyle(canvas,
          me: cast[i],
          at: Offset(x + 70, y),
          t: 0.4,
          vx: 0,
          scale: 1.7,
          style: 3,
          swing: 0.17);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
