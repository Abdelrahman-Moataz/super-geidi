import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  test('three levels, each its own layout', () {
    for (var i = 0; i < 3; i++) {
      final lv = buildLevel(i);
      final gaps = lv.water.map((w) => '${w[0].toInt()}-${w[1].toInt()}').join(' ');
      final kinds = <int, int>{};
      for (final k in lv.insectKind) {
        kinds[k] = (kinds[k] ?? 0) + 1;
      }
      print('LEVEL ${i + 1}: len ${lv.endX.toInt()} banks ${lv.ground.length} '
          'canals ${lv.water.length} [$gaps] platforms ${lv.platforms.length} '
          'crates ${lv.crates.length} insects ${lv.insects.length} kinds $kinds '
          'coins ${lv.coins.length} label "${lv.label}"');
    }
  });
}
