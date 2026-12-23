import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// The feel pass he asked for after 1.0.43: the old Flash-game controls, a jump
// that lands on a bug every time, two steps back on death, and the character
// carrying the flash instead of a heart in the corner.

GeidiGame fresh({int kind = 0, double bugX = 900}) {
  final g = GeidiGame();
  g.onGameResize(Vector2(1280, 720));
  g.startLevel(0);
  g.level.insects
    ..clear()
    ..add(Offset(bugX, 542));
  g.level.insectKind
    ..clear()
    ..add(kind);
  g.invuln = 0;
  return g;
}

void main() {
  test('any contact from above is a stomp, at every height and speed', () {
    for (var kind = 0; kind < 3; kind++) {
      for (final dy in [-60.0, -40.0, -20.0, -4.0, 1.0]) {
        for (final vy in [0.0, 120.0, 400.0, 900.0]) {
          final g = fresh(kind: kind);
          // one frame first, so the bug's own height for this frame is known
          // (a hopper lifts itself, a flyer hangs well off the ground)
          g.update(1 / 60);
          final bx = g.debugInsectXs()[0];
          final iy = g.debugInsectYs()[0];
          g.hx = bx;
          g.hy = iy + dy;
          g.vy = vy;
          var killed = false;
          for (var i = 0; i < 30 && !killed; i++) {
            g.update(1 / 60);
            killed = g.killed.contains(0);
          }
          // ignore: avoid_print
          print('STOMP kind=$kind dy=$dy vy=$vy killed=$killed dead=${g.dead} '
              'lives=${g.lives}');
          expect(killed, isTrue,
              reason: 'kind $kind dy $dy vy $vy was not stomped');
          expect(g.dead, isFalse,
              reason: 'kind $kind dy $dy vy $vy killed him');
          expect(g.lives, 3);
        }
      }
    }
  });

  test('walking into a bug still costs him a life', () {
    final g = fresh();
    final bx = g.debugInsectXs()[0];
    g.hx = bx - 8;
    g.hy = g.level.insects[0].dy + 40; // his feet well below its middle
    g.vy = 0;
    g.update(1 / 60);
    // ignore: avoid_print
    print('SIDE dead=${g.dead} lives=${g.lives}');
    expect(g.dead, isTrue, reason: 'a bug he walks into cannot be harmless');
    expect(g.lives, 2);
  });

  test('death puts him back two steps, not at the top of the level', () {
    final g = fresh();
    g.hx = 1000;
    g.hy = 560;
    g.debugDie();
    expect(g.dead, isTrue);
    final want = 1000 - 130;
    for (var i = 0; i < 120; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('RESPAWN hx=${g.hx.toStringAsFixed(0)} want=$want dead=${g.dead} '
        'flash=${g.invuln}');
    expect(g.dead, isFalse);
    expect(g.hx, closeTo(want, 1.0),
        reason: 'he did not come back two steps behind where he fell');
    expect(g.invuln, greaterThan(0), reason: 'no flash and no grace on return');
  });

  test('the arrows and the buttons are where a thumb expects them', () {
    final g = fresh();
    final layout = g.debugControls();
    // ignore: avoid_print
    print('CONTROLS $layout');
    final left = layout.firstWhere((c) => c.startsWith('left:'));
    final right = layout.firstWhere((c) => c.startsWith('right:'));
    final jump = layout.firstWhere((c) => c.startsWith('jump:'));
    double x(String s) => double.parse(s.split(':')[1].split(',')[0]);
    expect(x(left), lessThan(200), reason: 'left arrow is not on the left');
    expect(x(right), lessThan(400), reason: 'right arrow is not on the left');
    expect(x(jump), greaterThan(1080), reason: 'jump is not under the right thumb');
  });

  test('holding right moves him and the jump button lifts him', () {
    final g = fresh();
    final layout = g.debugControls();
    List<double> at(String kind) {
      final s = layout.firstWhere((c) => c.startsWith('$kind:'));
      final p = s.split(':')[1].split(',');
      return [double.parse(p[0]), double.parse(p[1])];
    }

    final r = at('right');
    final j = at('jump');
    g.onPointer({1: Offset(r[0], r[1])}, true);
    for (var i = 0; i < 20; i++) {
      g.update(1 / 60);
    }
    final moved = g.vx;
    g.onPointer({}, false);
    // ignore: avoid_print
    print('MOVE vx=${g.vx.toStringAsFixed(0)} moved=${moved.toStringAsFixed(0)}');
    expect(moved, greaterThan(250), reason: 'the arrow did not move him');

    final startY = g.hy;
    g.onPointer({2: Offset(j[0], j[1])}, true);
    g.update(1 / 60);
    final airborne = g.hy < startY - 2;
    g.onPointer({}, false);
    // ignore: avoid_print
    print('JUMP hy=${g.hy.toStringAsFixed(1)} from=$startY airborne=$airborne');
    expect(airborne, isTrue, reason: 'the jump button did not lift him');
  });

  test('one press reaches full speed on the next frame', () {
    final g = fresh();
    final layout = g.debugControls();
    final s = layout.firstWhere((c) => c.startsWith('right:'));
    final p = s.split(':')[1].split(',');
    g.onPointer({1: Offset(double.parse(p[0]), double.parse(p[1]))}, true);
    for (var i = 0; i < 4; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('SNAP vx=${g.vx.toStringAsFixed(0)}');
    expect(g.vx, greaterThan(300),
        reason: 'the controls still lean into a run instead of answering');
  });
}
