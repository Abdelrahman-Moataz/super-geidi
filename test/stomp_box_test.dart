import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// What the stomp box is worth: a real landing kills a bug, and a jump that
// sails over one - at any height, beside it or directly above it - leaves it
// alive. The bug's dome is 40 wide and 26 tall, so its top is iy-13.
void main() {
  GeidiGame make() {
    GeidiGame.audioEnabled = false;
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.demo = false;
    g.demoRequested = false;
    return g;
  }

  test('a long jump over a bug, landing beside it, leaves it alive', () {
    for (final offset in [0.0, 12.0, 20.0, 34.0, 50.0]) {
      final g = make();
      g.update(1 / 60);
      final bx = g.debugInsectXs()[0];
      final iy = g.debugInsectYs()[0];
      // start him 40 px to the left of the bug, on the ground, moving right
      g.hx = bx - 40 + offset;
      g.hy = GeidiGame.groundY;
      g.onGround = true;
      g.vy = 0;
      g.facingRight = true;
      g.touchId = 1;
      g.touchStart = const Offset(400, 300);
      g.touchPos = const Offset(458, 300);
      g.jumpTap = true;
      // and fly: whatever the arc does, nothing here lands on the bug
      for (var i = 0; i < 90; i++) {
        g.update(1 / 60);
      }
      // ignore: avoid_print
      print('OVER offset=$offset killed=${g.killed.contains(0)} '
          'hearts=${g.hearts} hx=${g.hx.toStringAsFixed(0)} '
          'bug=${bx.toStringAsFixed(0)} bugTop=${(iy - 13).toStringAsFixed(0)}');
      expect(g.killed.contains(0), isFalse,
          reason: 'a jump over the bug killed it from $offset px away');
    }
  });

  test('a jump straight over the bug at height leaves it alive', () {
    final g = make();
    g.update(1 / 60);
    final bx = g.debugInsectXs()[0];
    final iy = g.debugInsectYs()[0];
    // drop him through the bug's column from 120 px up, but too high to touch
    g.hx = bx;
    g.hy = iy - 120;
    g.vy = 200;
    for (var i = 0; i < 4; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('ABOVE killed=${g.killed.contains(0)} hy=${g.hy.toStringAsFixed(0)} '
        'bugTop=${(iy - 13).toStringAsFixed(0)}');
    expect(g.killed.contains(0), isFalse,
        reason: 'the bug died while he was still well above it');
  });

  test('a real landing on it still kills it', () {
    for (final drop in [10.0, 24.0, 40.0, 70.0]) {
      final g = make();
      g.update(1 / 60);
      final bx = g.debugInsectXs()[0];
      final iy = g.debugInsectYs()[0];
      g.hx = bx;
      g.hy = iy - 13 - drop;
      g.vy = 250;
      var killed = false;
      for (var i = 0; i < 40 && !killed; i++) {
        g.update(1 / 60);
        killed = g.killed.contains(0);
      }
      // ignore: avoid_print
      print('LAND drop=$drop killed=$killed dead=${g.dead} lives=${g.lives}');
      expect(killed, isTrue, reason: 'a landing from $drop px did not kill it');
      expect(g.dead, isFalse);
    }
  });
}
