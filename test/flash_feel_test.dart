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
  test('a fall onto a bug kills it, walking into one does not', () {
    for (var kind = 0; kind < 3; kind++) {
      // coming down on it: killed
      final a = fresh(kind: kind);
      a.update(1 / 60);
      final bx = a.debugInsectXs()[0];
      final iy = a.debugInsectYs()[0];
      a.hx = bx;
      a.hy = iy - 34;
      a.vy = 300;
      var killed = false;
      for (var i = 0; i < 40 && !killed; i++) {
        a.update(1 / 60);
        killed = a.killed.contains(0);
      }
      // ignore: avoid_print
      print('FALL kind=$kind killed=$killed dead=${a.dead} lives=${a.lives}');
      expect(killed, isTrue, reason: 'kind $kind was not killed by a fall');
      expect(a.dead, isFalse, reason: 'kind $kind killed him on the way down');

      // level with it, no fall, nothing pressed: it lives and he is hurt,
      // which is the rule that used to kill bugs just for him being close
      final b = fresh(kind: kind);
      b.update(1 / 60);
      final bx2 = b.debugInsectXs()[0];
      final iy2 = b.debugInsectYs()[0];
      b.hx = bx2;
      b.hy = iy2 + 14;
      b.vy = 0;
      for (var i = 0; i < 20; i++) {
        b.update(1 / 60);
      }
      // ignore: avoid_print
      print('LEVEL kind=$kind killed=${b.killed.contains(0)} '
          'dead=${b.dead} lives=${b.lives}');
      expect(b.killed.contains(0), isFalse,
          reason: 'kind $kind died from him being level with it');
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

  test('the thumb is a stick: drag left or right and he walks that way', () {
    final g = fresh();
    // put the thumb down anywhere, then drag it left by a full tilt
    g.onPointer({1: const Offset(500, 300)}, true);
    g.onPointer({1: const Offset(442, 300)}, true);
    for (var i = 0; i < 6; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('LEFT analog=${g.analog} vx=${g.vx.toStringAsFixed(0)}');
    expect(g.analog, -1);
    expect(g.vx, lessThan(-120));
    g.onPointer({}, false);
    // and a drag the other way turns him round
    g.onPointer({}, false);
    g.onPointer({2: const Offset(500, 300)}, true);
    g.onPointer({2: const Offset(558, 300)}, true);
    for (var i = 0; i < 12; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('RIGHT analog=${g.analog} vx=${g.vx.toStringAsFixed(0)}');
    expect(g.analog, 1);
    expect(g.vx, greaterThan(200));
    g.onPointer({}, false);
  });

  test('a tap moves him nowhere', () {
    final g = fresh();
    final x0 = g.hx;
    g.onPointer({1: const Offset(1000, 300)}, true);
    g.onPointer({}, false); // straight back up, well under the hold
    for (var i = 0; i < 20; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('TAP moved=${(g.hx - x0).abs().toStringAsFixed(1)} vx=${g.vx}');
    expect((g.hx - x0).abs(), lessThan(1.0));
  });

  test('a swipe up jumps and does not drag him sideways', () {
    final g = fresh();
    final y0 = g.hy;
    final x0 = g.hx;
    g.onPointer({1: const Offset(1000, 400)}, true);
    g.update(1 / 60);
    g.onPointer({1: const Offset(1004, 320)}, false); // 80 px up, 4 px across
    g.update(1 / 60);
    final airborne = g.hy < y0 - 2;
    // ignore: avoid_print
    print('SWIPE vy=${g.vy.toStringAsFixed(0)} hy=${g.hy.toStringAsFixed(0)} '
        'analog=${g.analog} dx=${(g.hx - x0).abs().toStringAsFixed(1)}');
    expect(airborne, isTrue, reason: 'the swipe did not jump');
    expect(g.analog, 0, reason: 'the swipe started a walk');
    expect((g.hx - x0).abs(), lessThan(2.0), reason: 'the swipe moved him');
    g.onPointer({}, false);
  });

  test('a double tap swings, and never moves him or makes him jump', () {
    final g = fresh();
    final x0 = g.hx;
    final y0 = g.hy;
    g.onPointer({1: const Offset(1000, 400)}, true);
    g.onPointer({}, false);
    for (var i = 0; i < 6; i++) {
      g.update(1 / 60);
    }
    g.onPointer({1: const Offset(1002, 402)}, true);
    g.onPointer({}, false);
    g.update(1 / 60);
    // ignore: avoid_print
    print('DOUBLE swing=${g.swing.toStringAsFixed(2)} vx=${g.vx} vy=${g.vy} '
        'dx=${(g.hx - x0).abs().toStringAsFixed(1)} '
        'dy=${(g.hy - y0).abs().toStringAsFixed(1)}');
    expect(g.swing, greaterThan(0), reason: 'the double tap did not swing');
    expect(g.vx, 0, reason: 'the double tap moved him');
    expect((g.hx - x0).abs(), lessThan(1.0));
    expect((g.hy - y0).abs(), lessThan(1.0), reason: 'it made him jump');
  });

  test('the demonstration plays itself once, teaches, and hands over', () {
    Save.seenDemo = false; // another test in this file may have used it
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.demoRequested = true;
    g.demo = true; // what onLoad does on the first entry
    final x0 = g.hx;
    var jumped = false;
    var struck = false;
    var sawHint = false;
    // the demonstration runs four beats, about 8.8 s at 60 fps
    for (var i = 0; i < 700; i++) {
      g.update(1 / 60);
      if (g.vy < -300) jumped = true;
      if (g.swing > 0) struck = true;
      if (g.demoHint.isNotEmpty) sawHint = true;
      // nothing may kill him while it plays
      expect(g.lives, 3, reason: 'the demonstration cost him a life');
    }
    // ignore: avoid_print
    print('DEMO moved=${(g.hx - x0).toStringAsFixed(0)} jumped=$jumped '
        'struck=$struck hint=$sawHint demo=${g.demo} lives=${g.lives}');
    expect(jumped, isTrue, reason: 'it never showed the jump');
    expect(struck, isTrue, reason: 'it never showed the swing');
    expect(sawHint, isTrue, reason: 'it never showed a gesture label');
    // the demonstration walks left and then right, so its NET movement is
    // small on purpose; what matters is that it moved at all under its own hand
    expect(g.hx - x0, greaterThan(80), reason: 'it barely moved');
    expect(g.demo, isFalse, reason: 'it never handed over');
  });

  test('a touch hands over on the spot, and شوف إزاي plays it again', () {
    Save.seenDemo = false;
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.demo = true;
    for (var i = 0; i < 60; i++) {
      g.update(1 / 60);
    }
    final stoppedAt = g.hx;
    g.onPointer({1: const Offset(900, 300)}, true);
    // ignore: avoid_print
    print('HANDOVER demo=${g.demo} hx=${g.hx.toStringAsFixed(0)} '
        'stoppedAt=${stoppedAt.toStringAsFixed(0)}');
    expect(g.demo, isFalse, reason: 'a touch did not end it');
    expect((g.hx - stoppedAt).abs(), lessThan(2.0),
        reason: 'it moved him somewhere else on handover');
    // and the replay starts it again from the top of the first level
    g.replayDemo();
    // ignore: avoid_print
    print('REPLAY demo=${g.demo} hx=${g.hx.toStringAsFixed(0)}');
    expect(g.demo, isTrue, reason: 'شوف إزاي did not replay it');
    expect(g.hx, lessThan(200));
  });

  test('playing a stretch of the level with gestures only', () {
    final g = fresh();
    g.level.insects.clear();
    g.level.insectKind.clear();
    final x0 = g.hx;
    var far = x0;
    // down, then dragged right to a full tilt, and held there
    g.onPointer({1: const Offset(500, 400)}, true);
    g.onPointer({1: const Offset(560, 400)}, true);
    for (var i = 0; i < 180; i++) {
      g.update(1 / 60);
      if (g.hx > far) far = g.hx;
    }
    // ignore: avoid_print
    print('PLAY far=${far.toStringAsFixed(0)} from=$x0 dead=${g.dead} '
        'lives=${g.lives}');
    expect(far - x0, greaterThan(180),
        reason: 'three seconds of holding the right half barely moved him');
    g.onPointer({}, false);
  });

}
