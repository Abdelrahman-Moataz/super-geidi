import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// Land 2 is about crossings, so the question the harness has to answer is
// whether a steady walk gets across the planks at all. It holds the stick
// right, steps the game frame by frame, and reports where he ended up.
void main() {
  for (var level = 0; level < 3; level++) {
    test('land 2 level ${level + 1}: a steady walk crosses the planks', () {
      final g = GeidiGame();
      g.onGameResize(Vector2(1280, 720));
      g.land = 1;
      g.startLevel(level);
      // the question is the crossing, not the bugs: clear them so a hit is not
      // counted as a fall
      g.level.insects.clear();
      g.level.insectKind.clear();
      var t = 0.0;
      var falls = 0;
      var last = g.hearts;
      var furthest = g.hx;
      for (var i = 0; i < 60 * 25; i++) {
        g.right = true;
        g.analog = 1.0;
        g.update(1 / 60);
        t += 1 / 60;
        if (g.hx > furthest) furthest = g.hx;
        if (false) {
          print('LAND2 trace t=${t.toStringAsFixed(2)} x=${g.hx.toStringAsFixed(0)} '
              'y=${g.hy.toStringAsFixed(0)} ground=${g.onGround} '
              'safe=${g.lastSafeX.toStringAsFixed(0)} hearts=${g.hearts} '
              'gone=${g.plankGone.length} '
              'vy=${g.vy.toStringAsFixed(0)}');
        }
        if (g.hearts < last) {
          falls++;
          last = g.hearts;
          print('LAND2 lvl${level + 1} fall at t=${t.toStringAsFixed(2)}s '
              'x=${g.hx.toStringAsFixed(0)} hearts=${g.hearts}');
        }
      }
      print('LAND2 lvl${level + 1} end x=${g.hx.toStringAsFixed(0)} '
          'furthest=${furthest.toStringAsFixed(0)} hearts=${g.hearts} '
          'falls=$falls dead=${g.dead} end=${g.level.endX.toStringAsFixed(0)}');
    });
  }
}
