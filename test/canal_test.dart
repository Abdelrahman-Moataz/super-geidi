import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  test('a held stick at the canal costs one heart, not the level', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.right = true;
    g.analog = 1.0;
    var t = 0.0;
    var last = g.hearts;
    final log = <String>[];
    for (var i = 0; i < 60 * 8; i++) {
      // the thumb stays on the stick, held toward the canal
      g.right = true;
      g.analog = 1.0;
      g.update(1 / 60);
      t += 1 / 60;
      if (g.hearts != last) {
        log.add('t=${t.toStringAsFixed(2)}s hearts ${last}->${g.hearts} x=${g.hx.toStringAsFixed(0)}');
        last = g.hearts;
      }
      if (i % 120 == 0) {
        log.add('t=${t.toStringAsFixed(1)}s hearts ${g.hearts} x=${g.hx.toStringAsFixed(0)} invuln=${g.invuln.toStringAsFixed(2)} dead=${g.dead}');
      }
    }
    for (final l in log) {
      print('CANAL $l');
    }
    print('FINAL hearts ${g.hearts} dead ${g.dead} x ${g.hx.toStringAsFixed(0)}');
  });
}
