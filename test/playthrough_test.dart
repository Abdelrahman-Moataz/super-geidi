import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// Plays every level from 21 to 100 with the same thumb a player has: hold the
// stick right, jump what has to be jumped, wait for the fires to lie down,
// swing at what is in the way. Not a test of the rules - a run of the game,
// level by level, watching what happens.
// the same cycles the game runs, spelled out here because they are private to
// it: 3.8 s of smoke, flame, ash; 3.6 s of shake, fall, heap, gone
double _toBurn(double t, double off) {
  final q = (t + off) % 3.8;
  if (q < 1.1) return 1.1 - q;
  if (q < 2.1) return 0.0;
  return 3.8 - q + 1.1;
}

int _fire(double t, double off) {
  final q = (t + off) % 3.8;
  if (q < 1.1) return 0;
  if (q < 2.1) return 1;
  return 2;
}

int _drop(double t, double off) {
  final q = (t + off) % 3.6;
  if (q < 1.3) return 0;
  if (q < 1.6) return 1;
  if (q < 2.65) return 2;
  return 3;
}

class Bot {
  Bot(this.g) {
    g.demo = false;
    g.demoRequested = false;
    g.touchId = 1;
    g.touchStart = const Offset(400, 300);
    g.touchPos = const Offset(458, 300);
  }
  final GeidiGame g;
  void drive(double a) => g.touchPos = Offset(400 + 58 * a, 300);

  void step() {
    drive(1);
    final ahead = g.hx + 40;
    var jump = false;

    // canals: a planked canal is walked, the planks are the floor
    for (final w in g.level.water) {
      final planked = g.level.planks.any((p) =>
          p[0] - p[2] / 2 < w[0] + 40 && p[0] + p[2] / 2 > w[1] - 40);
      if (!planked && ahead > w[0] - 30 && g.hx < w[1] - 10) jump = true;
    }
    // soft sand punishes standing still, so it is never a place to wait
    for (final s in g.level.sink) {
      if (ahead > s[0] - 30 && g.hx < s[1]) jump = true;
    }
    // the straw fires: only the flame hurts, and the ash is 1.7 s of floor. He
    // waits out a fire that is burning and walks across it once it lies down.
    for (final f in g.level.fires) {
      final left = f[0] - f[1] / 2;
      final right = f[0] + f[1] / 2;
      if (right < g.hx - 13) continue; // already behind him
      final dist = left - 13 - g.hx;
      if (dist > 130) continue; // not the next one
      if (dist < 0) continue; // he is on it: keep running out
      // the ash is the only beat that is floor, so he waits at the edge for it
      // only on the ground: stopping in the air over a canal is how he fell in
      if (_fire(g.t, f[2]) != 2 && g.onGround) drive(0.0);
    }
    // date clusters: only the falling beat hurts, so he crosses between drops
    for (final d in g.level.drops) {
      if ((d[0] - g.hx).abs() > 160) continue;
      if (_drop(g.t, d[1]) == 1 && g.onGround) drive(0.0);
    }
    // a shell on the ground: it is kicked, not walked into, so he goes over it
    for (final sh in g.shells) {
      if (sh.dead) continue;
      if ((sh.x - g.hx).abs() < 70 && (sh.y - g.hy).abs() < 90) jump = true;
    }
    // a bug in the way: swing at it as soon as it is in reach
    for (var b = 0; b < g.level.insects.length; b++) {
      if (g.killed.contains(b)) continue;
      final bx = g.level.insects[b].dx + (g.insOff[b] ?? 0.0);
      final by = g.level.insects[b].dy - (g.insLift[b] ?? 0.0);
      if ((bx - g.hx).abs() < 90 && (by - g.hy).abs() < 110) g.strikeTap = true;
    }
    if (g.level.boss && !g.bossDown) _fight();
    if (jump && g.onGround) g.jumpTap = true;
  }

  // the fight: it can only be hurt in the beat after it has spent itself, so
  // he keeps out of its way while it works and steps in when it is quiet
  void _fight() {
    final bdx = g.bossX - g.hx;
    final near = bdx.abs();
    final kind = g.level.bossKind;
    final towards = bdx > 0 ? 1.0 : -1.0;
    if (g.bossOpen) {
      // the window closes on a timer, and standing inside its reach when it
      // does costs a heart: leave before it shuts, the way a player does
      final leave = kind == 3 ? 0.75 : 0.6;
      if (g.bossT > leave) {
        drive(-towards);
        return;
      }
      g.strikeTap = true;
      if (kind == 3) {
        // the bat is down on the ground only while it is spent, and it hangs
        // too high for the naboot: he has to land on it, and early, before it
        // gets its breath back and lifts off again
        drive(near > 26 ? towards : 0.0);
        if (near < 60 && g.onGround && g.bossT < 0.5) g.jumpTap = true;
      } else {
        drive(near > 34 ? towards : 0.0);
      }
      return;
    }
    // it is working: keep out of the way it hits, and get over what comes at
    // him rather than trying to outrun it
    final safe = kind == 2 ? 190.0 : (kind == 4 ? 200.0 : 160.0);
    if (near < safe) drive(-towards);
    if (kind == 4 && g.bossPhase == 2 && near < 110 && g.onGround) {
      g.jumpTap = true; // the charge is cleared over the top
    }
    if (near >= safe) drive(towards); // still on his way to it
  }
}

void main() {
  test('every level from 21 to 100 played through', () {
    GeidiGame.audioEnabled = false;
    final failures = <String>[];
    for (var i = 20; i < 100; i++) {
      final g = GeidiGame();
      g.onGameResize(Vector2(1280, 720));
      g.land = i ~/ 20;
      g.startLevel(i % 20);
      final bot = Bot(g);
      var frames = 0;
      var deaths = 0;
      while (!g.finished && frames < 60 * 90) {
        bot.step();
        g.update(1 / 60);
        frames++;
        if (g.dead) deaths++;
        if (g.hearts <= 0) break;
      }
      final ok = g.finished;
      final row = 'LEVEL $i land=${i ~/ 20} n=${i % 20 + 1} '
          'finished=$ok t=${(frames / 60).toStringAsFixed(1)}s '
          'deaths=$deaths hearts=${g.hearts} killed=${g.killed.length} '
          'hp=${g.bossHp} x=${g.hx.toStringAsFixed(0)}';
      // ignore: avoid_print
      print(row);
      if (!ok) failures.add(row);
    }
    // ignore: avoid_print
    print('FAILURES ${failures.length}');
    for (final f in failures) {
      // ignore: avoid_print
      print('FAILED $f');
    }
  });
}
