import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  testWidgets('the five weapon shapes, side by side', (tester) async {
    tester.view.physicalSize = const Size(1200, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    GeidiGame.audioEnabled = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            backgroundColor: const Color(0xFF8CC0F0),
            body: CustomPaint(painter: _Shapes()))));
    await tester.pump(const Duration(milliseconds: 32));
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/weapon_shapes.png'));
  });
}

class _Shapes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    for (var k = 0; k < 5; k++) {
      canvas.save();
      canvas.translate(140.0 + k * 200, 380);
      canvas.scale(3.0);
      final edge = Paint()..color = const Color(0xFF2A1A10);
      drawWeaponForTest(canvas, k, edge);
      canvas.restore();
      final tp = TextPainter(
          text: TextSpan(
              text: '$k', style: const TextStyle(color: Colors.black, fontSize: 24)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(130.0 + k * 200, 30));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
