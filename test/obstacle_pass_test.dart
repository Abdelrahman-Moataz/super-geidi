import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  test('every obstacle can be jumped from a run-up', () {
    for (var land = 0; land < 2; land++) {
      for (var i = 0; i < fieldLevelCount; i++) {
        final lv = buildLevel(i, land);
        for (final ob in lv.obstacles) {
          final g = GeidiGame();
          g.onGameResize(Vector2(1280, 720));
          g.land = land;
          g.startLevel(i);
          // he stands a run-up short of it, on the ground, and then runs and
          // holds jump the way a thumb would
          // start him on the last clear ground before the obstacle, never over
          // a canal, with as much run-up as the level gives him
          var startX = ob[0] - 150;
          for (final c in lv.water) {
            if (startX < c[1] + 24 && startX > c[0] - 24) startX = c[1] + 24;
          }
          for (final g in lv.ground) {
            if (startX < g[0] + 24 && startX > g[0] - 200) startX = g[0] + 24;
          }
          if (startX > ob[0] - 100) {
            // no room for a run-up here, so this test cannot measure a jump:
            // the placement rule is what guards this case
            print('SKIP land=$land level=${i + 1} x=${ob[0].toInt()} '
                'runup=${(ob[0] - startX).toInt()}');
            continue;
          }
          g.hx = startX;
          // the camera has to be where a player's would be, or the frame clamp
          // drags him back to the left edge on the first frame
          g.camX = math.max(0.0, startX - 500.0);
          // this test is about the obstacle, not the bugs: clear them so a hit
          // and its knock-back cannot be mistaken for a blocked path
          for (var b = 0; b < g.level.insects.length; b++) {
            g.killed.add(b);
          }
          g.hy = 560;
          g.vx = 0;
          g.vy = 0;
          final hearts0 = g.hearts;
          var passed = false;
          for (var f = 0; f < 60 * 5; f++) {
            g.analog = 1.0;
            g.jumpHeld = f > 4 && f % 40 < 30;
            g.update(1 / 60);
            if (g.hx > ob[0] + 40) {
              passed = true;
              break;
            }
          }
          print('JUMPABLE land=$land level=${i + 1} x=${ob[0].toInt()} '
              'h=${ob[2].toInt()} passed=$passed hearts=$hearts0->${g.hearts}');
          expect(passed, isTrue,
              reason: 'land $land level ${i + 1}: the obstacle at '
                  '${ob[0].toInt()} could not be jumped from a run-up');
        }
      }
    }
  });
}
