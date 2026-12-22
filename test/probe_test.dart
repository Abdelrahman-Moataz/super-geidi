import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  test('probe stuck at 1815', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.camX = 1400.0;
    g.hx = 1815.0;
    g.hy = 560.0;
    print('OBST=${g.level.obstacles} PLAT=${g.level.platforms}');
    g.analog = 1.0;
    g.runHeld = true;
    for (var i = 0; i < 10; i++) {
      g.update(1 / 60);
      print('i=$i hx=${g.hx.toStringAsFixed(1)} vx=${g.vx.toStringAsFixed(1)} '
          'hy=${g.hy.toStringAsFixed(1)} vy=${g.vy.toStringAsFixed(1)} '
          'ground=${g.onGround} frozen=${g.frozen} dead=${g.dead} camX=${g.camX.toStringAsFixed(0)} wade=${g.wadeT.toStringAsFixed(2)}');
    }
  });
}
