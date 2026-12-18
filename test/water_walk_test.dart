import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  test('nothing that walks stands on the water', () {
    for (var land = 0; land < 2; land++) {
      for (var i = 0; i < fieldLevelCount; i++) {
        final g = GeidiGame();
        g.onGameResize(Vector2(1280, 720));
        g.land = land;
        g.startLevel(i);
        var worst = 0.0;
        for (var f = 0; f < 60 * 8; f++) {
          g.analog = 0;
          g.jumpHeld = false;
          g.update(1 / 60);
          final xs = g.debugInsectXs();
          for (var b = 0; b < xs.length; b++) {
            final kind =
                b < g.level.insectKind.length ? g.level.insectKind[b] : 0;
            if (kind == 2) continue; // the flyer is meant to be over water
            for (final w in g.level.water) {
              if (xs[b] > w[0] && xs[b] < w[1]) {
                final depth = (xs[b] - w[0]) < (w[1] - xs[b])
                    ? xs[b] - w[0]
                    : w[1] - xs[b];
                if (depth > worst) worst = depth;
              }
            }
          }
        }
        print('WATER land=$land level=${i + 1} deepest=${worst.toStringAsFixed(1)}');
        expect(worst, lessThan(14.0),
            reason: 'land $land level ${i + 1}: a walker is '
                '${worst.toStringAsFixed(0)} px out over the canal');
      }
    }
  });
}
