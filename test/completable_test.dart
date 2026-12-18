import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// How long he is in the air on one held jump, measured by running the real
// loop on flat ground. The reach is that airtime times his top speed, so a
// change to gravity, jump strength or a character's speed shows up here.
double airtimeFor(int charIndex) {
  final g = GeidiGame();
  g.onGameResize(Vector2(1280, 720));
  g.charIndex = charIndex;
  g.startLevel(0);
  g.analog = 0;
  g.jumpHeld = true;
  var frames = 0;
  // a frame to land him, then the jump fires off the ground he is standing on
  for (var i = 0; i < 3; i++) {
    g.update(1 / 60);
    frames++;
  }
  while (!g.onGround && frames < 600) {
    g.update(1 / 60);
    frames++;
  }
  return frames / 60;
}

void main() {
  test('every canal can be crossed by every character', () {
    final reach = <int, double>{};
    for (var i = 0; i < cast.length; i++) {
      final air = airtimeFor(i);
      reach[i] = 320.0 * cast[i].speedMul * air;
      print('REACH ${cast[i].name} airtime=${air.toStringAsFixed(3)}s '
          'reach=${reach[i]!.toStringAsFixed(0)}px');
    }
    final slowest = reach.values.reduce((a, b) => a < b ? a : b);
    print('REACH slowest=${slowest.toStringAsFixed(0)}px');

    for (var land = 0; land < 2; land++) {
      for (var i = 0; i < fieldLevelCount; i++) {
        final lv = buildLevel(i, land);
        for (final w in lv.water) {
          final gap = w[1] - w[0];
          // a gap is fair if every character can jump it, or if planks cover
          // it edge to edge with no hole he could fall through
          final spans = lv.planks
              .map((p) => [p[0] - p[2] / 2, p[0] + p[2] / 2])
              .where((s) => s[1] > w[0] && s[0] < w[1])
              .toList()
            ..sort((a, b) => a[0].compareTo(b[0]));
          var edge = w[0];
          for (final sp in spans) {
            if (sp[0] > edge + 4) break; // a hole wider than a step
            if (sp[1] > edge) edge = sp[1];
          }
          final bridged = edge >= w[1] - 4;
          print('GAP land=$land level=${i + 1} '
              '${w[0].toInt()}-${w[1].toInt()} width=${gap.toInt()} '
              'bridged=$bridged');
          expect(gap < slowest || bridged, isTrue,
              reason: 'land $land level ${i + 1}: a ${gap.toInt()} px canal '
                  'against a ${slowest.toInt()} px reach, with no planks');
        }
      }
    }
  });

  test('every crate can be reached from the ground', () {
    // he jumps 131 px and his head is 78 px over his feet
    const headroom = 131.0 + 78.0;
    for (var land = 0; land < 2; land++) {
      for (var i = 0; i < fieldLevelCount; i++) {
        final g = GeidiGame();
        g.onGameResize(Vector2(1280, 720));
        g.land = land;
        g.startLevel(i);
        final gy = g.hy; // where he stands, which is the ground line
        final lv = buildLevel(i, land);
        for (final cr in lv.crates) {
          // the floor under a crate is the ground or a platform near it
          var base = gy;
          for (final pf in lv.platforms) {
            if ((pf[0] - cr.dx).abs() < 220 && pf[1] > base - 400 && pf[1] < base) {
              base = pf[1];
            }
          }
          final above = base - cr.dy;
          print('CRATE land=$land level=${i + 1} '
              'x=${cr.dx.toInt()} above=${above.toInt()}');
          expect(above, lessThan(headroom),
              reason: 'a crate ${above.toInt()} px over the ground is above a '
                  '${headroom.toInt()} px reach');
        }
      }
    }
  });

  test('every obstacle can be jumped and none stands over water', () {
    // his jump clears 131 px; an obstacle taller than that is a wall
    for (var land = 0; land < 2; land++) {
      for (var i = 0; i < fieldLevelCount; i++) {
        final lv = buildLevel(i, land);
        for (final ob in lv.obstacles) {
          print('OBSTACLE land=$land level=${i + 1} x=${ob[0].toInt()} '
              'w=${ob[1].toInt()} h=${ob[2].toInt()} kind=${ob[3].toInt()}');
          expect(ob[2], lessThan(131),
              reason: 'an obstacle ${ob[2].toInt()} px tall cannot be jumped');
          for (final w in lv.water) {
            final left = ob[0] - ob[1] / 2;
            final right = ob[0] + ob[1] / 2;
            expect(right < w[0] || left > w[1], isTrue,
                reason: 'an obstacle stands over the canal at '
                    '${w[0].toInt()}-${w[1].toInt()}');
          }
        }
      }
    }
  });
}
