import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  test('startLevel switches the level', () {
    final g = GeidiGame();
    for (final i in [0, 1, 2]) {
      g.startLevel(i);
      print('START $i -> index ${g.levelIndex} label "${g.level.label}" canals ${g.level.water.length}');
    }
  });
}
