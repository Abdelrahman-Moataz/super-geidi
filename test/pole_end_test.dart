import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// The end of a level is a move, not a cut: he runs to the pole, takes it,
// slides down it and drops into the hole at its foot, and only then does the
// level card come up. This drives a level to its flag and watches each beat.
void main() {
  test('the level ends on the pole and the drop, not on the flag', () {
    GeidiGame.audioEnabled = false;
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.land = 0;
    g.startLevel(0);
    g.demo = false;
    g.demoRequested = false;
    g.touchId = 1;
    g.touchStart = const Offset(400, 300);
    g.touchPos = const Offset(458, 300);
    // the walk to the flag is the playthrough test's job; this one is about
    // what happens when he gets there, so he starts a few steps short of it
    g.hx = g.level.flagX - 60;
    g.lastSafeX = g.hx;
    g.camX = g.hx - 400;

    var frames = 0;
    var startedAt = -1;
    final phases = <int>{};
    var yAtGrip = 0.0;
    var maxY = 0.0;
    while (!g.finished && frames < 60 * 60) {
      g.touchPos = const Offset(458, 300);
      g.update(1 / 60);
      frames++;
      if (g.endPhase > 0) {
        if (startedAt < 0) startedAt = frames;
        phases.add(g.endPhase);
        if (g.endPhase == 3 && yAtGrip == 0) yAtGrip = g.hy;
        // once he has the pole, the thumb is off the screen: nothing he does
        // should move him again
        g.touchPos = const Offset(400, 300);
      }
      if (g.hy > maxY) maxY = g.hy;
      if (g.hearts <= 0) break;
    }

    final took = (frames - startedAt) / 60;
    // ignore: avoid_print
    print('END phases=$phases took=${took.toStringAsFixed(2)}s '
        'hx=${g.hx.toStringAsFixed(0)} flag=${g.level.flagX.toStringAsFixed(0)} '
        'yAtGrip=${yAtGrip.toStringAsFixed(0)} maxY=${maxY.toStringAsFixed(0)} '
        'finished=${g.finished}');

    expect(g.finished, isTrue, reason: 'the level never finished');
    expect(phases.containsAll([1, 2, 3, 4]), isTrue,
        reason: 'a beat is missing: $phases');
    expect(took, greaterThan(0.75),
        reason: 'the sequence is too quick to read: ${took}s');
    expect(took, lessThan(1.6), reason: 'the sequence drags: ${took}s');
    expect(g.hx, closeTo(g.level.flagX, 1.0),
        reason: 'he did not end at the pole');
    expect(maxY, greaterThan(560.0 + 60.0),
        reason: 'he never went down into the hole');
  });
}
