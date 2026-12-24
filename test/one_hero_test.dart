import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  testWidgets('hamdi alone, standing and swinging', (tester) async {
    tester.view.physicalSize = const Size(900, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    GeidiGame.audioEnabled = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            backgroundColor: const Color(0xFF8CC0F0),
            body: CustomPaint(painter: _One()))));
    await tester.pump(const Duration(milliseconds: 32));
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/one_hero.png'));
  });
}

class _One extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final me = cast[1]; // حمدي, weapon 1
    drawHeroStyle(canvas, me: me, at: const Offset(220, 420), t: 0.4, vx: 0, scale: 4.0, style: 3);
    drawHeroStyle(canvas, me: me, at: const Offset(600, 420), t: 0.4, vx: 0, scale: 4.0, style: 3, swing: 0.17);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
