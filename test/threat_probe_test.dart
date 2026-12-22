import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// How much there is to get past in each level, per thousand pixels of level.
// This is the measure the retune is judged on: a level with nothing in it is a
// walkover, whatever the jump does.
void main() {
  test('threat per level', () {
    for (var land = 0; land < 5; land++) {
      for (var i = 0; i < fieldLevelCount; i++) {
        final lv = buildLevel(i, land);
        final hazards =
            lv.fires.length + lv.drops.length + lv.sink.length;
        final threats = lv.insects.length + hazards + lv.obstacles.length;
        final len = lv.endX;
        final density = threats / (len / 1000);
        // ignore: avoid_print
        print('T land=$land level=${i + 1} len=${len.toInt()} '
            'bugs=${lv.insects.length} hazards=$hazards '
            'obstacles=${lv.obstacles.length} blocks=${lv.blocks.length} '
            'threats=$threats per1000=${density.toStringAsFixed(1)} '
            'boss=${lv.boss}');
      }
    }
  });
}
