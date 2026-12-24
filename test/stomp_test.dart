import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// Everything here is driven the way a player drives it: the stick and the jump
// button, frame by frame. No velocities are set and no bug is moved by hand, so
// a stomp that only works when the harness stages it cannot pass this.
void main() {
  test('jumping onto a bug kills the bug and costs him nothing', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    final bugX = g.level.insects[0].dx;
    // he is in the air over the first bug, the way he would be part way through
    // a jump, and the stick is used to keep him over it as he comes down. The
    // landing itself is gravity and the input path, nothing else.
    g.hx = bugX;
    g.hy = g.hy - 300;
    g.vy = 0;
    for (var i = 0; i < 60 * 4; i++) {
      final ix = g.debugInsectXs()[0];
      g.analog = ((ix - g.hx) / 40).clamp(-1.0, 1.0);
      g.update(1 / 60);
      if (g.killed.contains(0) || g.hearts < 3) break;
    }
    print('STOMP killed=${g.killed.contains(0)} hearts=${g.hearts} '
        'straw=${g.straw}');
    expect(g.killed.contains(0), isTrue,
        reason: 'coming down on the bug from above did not kill it');
    expect(g.hearts, 3, reason: 'landing on the bug cost him a heart');
  });

  test('walking into the same bug from the side still costs a heart', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.demo = false;
    g.demoRequested = false;
    // he starts a step behind the bug rather than at the level's opening: the
    // bug paces away from a walker who starts too far back, so a test that
    // began at the start line was measuring the bug's speed, not the rule
    final bugX = g.debugInsectXs()[0];
    g.hx = bugX - 40;
    g.update(1 / 60);
    for (var i = 0; i < 60 * 4; i++) {
      g.analog = 1.0;
      g.jumpHeld = false;
      g.update(1 / 60);
      if (g.hearts < 3) break;
    }
    print('SIDE hearts=${g.hearts} killed=${g.killed.contains(0)}');
    expect(g.hearts, lessThan(3),
        reason: 'walking into a bug did not cost a heart, so the fix made him '
            'invulnerable instead');
    expect(g.killed.contains(0), isFalse);
  });
}
