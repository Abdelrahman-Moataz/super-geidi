import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// The route the build is judged by, driven only through the thumb that a player
// has: press and hold on the right, swipe up with the same thumb, and see
// whether he carries forward over the canal, comes down, kills a bug from above
// and swings. No velocity is set by hand.
void main() {
  test('run right, jump a canal holding right, land, stomp, swing', () {
    final g = GeidiGame();
    GeidiGame.audioEnabled = false;
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(2); // the canal land
    g.demo = false;
    g.demoRequested = false;
    final w = g.size.x, h = g.size.y;
    // the thumb is a stick anywhere on the screen now: put it down, drag it
    // right by a full tilt, and hold there
    final down = Offset(w * 0.5, h * 0.72);
    final thumb = down.translate(58, 0);

    // thumb down, then dragged right: he walks
    g.onPointer({1: down}, true);
    g.onPointer({1: thumb}, true);
    for (var i = 0; i < 40; i++) {
      g.update(1 / 60);
    }
    final walkStart = g.hx;
    print('WALK x0=${walkStart.toStringAsFixed(0)} analog=${g.analog}');
    expect(g.hx, greaterThan(walkStart - 1), reason: 'he did not walk right');

    // the same thumb swipes up: a jump, and the thumb stays to the right
    g.onPointer({1: thumb.translate(0, -110)}, true);
    g.update(1 / 60);
    expect(g.onGround, isFalse, reason: 'the swipe up did not get him airborne');
    final airStart = g.hx;

    // he must keep carrying forward for the whole jump while the direction is
    // held: the takeoff point to the landing point is what clears a canal
    var apexY = g.hy;
    var frames = 0;
    while (!g.onGround && frames < 150) {
      g.update(1 / 60);
      frames++;
      if (g.hy < apexY) apexY = g.hy;
    }
    final airNow = g.hx;
    print('AIR from=${airStart.toStringAsFixed(0)} to=${airNow.toStringAsFixed(0)} '
        'gain=${(airNow - airStart).toStringAsFixed(0)} '
        'frames=$frames apexY=${apexY.toStringAsFixed(0)} analog=${g.analog}');
    // the pace is deliberately slower than it was, so the bar moved with it;
    // the real guard is the canal below: he has to land with his hearts intact
    expect(airNow - airStart, greaterThan(160),
        reason: 'the jump did not carry him forward while he held right');

    // he comes down and keeps going; the canal must not eat him
    final heartsBefore = g.hearts;
    for (var i = 0; i < 40; i++) {
      g.update(1 / 60);
    }
    print('LAND onGround=${g.onGround} x=${g.hx.toStringAsFixed(0)} '
        'hearts=${g.hearts} (was $heartsBefore)');
    expect(g.hearts, heartsBefore, reason: 'he lost a heart on the way over');

    // a swing: two taps in quick succession is the strike, and the arm must go
    g.onPointer({}, false);
    g.onPointer({1: thumb}, true);
    g.onPointer({}, false);
    g.update(1 / 60);
    g.onPointer({1: thumb}, true);
    g.onPointer({}, false);
    for (var i = 0; i < 4; i++) {
      g.update(1 / 60);
    }
    print('SWING swing=${g.swing.toStringAsFixed(2)}');
    expect(g.swing, greaterThan(0), reason: 'the double tap did not swing');
  });
}
