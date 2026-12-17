import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  test('coin yield per level', () {
    for (var i = 0; i < 3; i++) {
      final lv = app.buildLevel(i);
      final total = lv.coins.length;
      final fromStart = lv.coins.where((c) => c.dx >= 120).length;
      final onScreenAhead = lv.coins.where((c) => c.dx >= 120 && c.dx <= lv.endX).length;
      // ignore: avoid_print
      print('LEVEL ${i + 1}: total=$total fromStart=$fromStart uptoEnd=$onScreenAhead endX=${lv.endX.toStringAsFixed(0)} flagX=${lv.flagX.toStringAsFixed(0)} gaps=${lv.water.length} platforms=${lv.platforms.length} insects=${lv.insects.length}');
    }
  });
}
