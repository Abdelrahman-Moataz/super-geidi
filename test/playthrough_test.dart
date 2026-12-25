import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// Plays every level from 21 to 100 with the same thumb a player has: hold the
// stick right, jump what has to be jumped, swing at what is in the way. Not a
// test of the rules - a run of the game, level by level, watching what happens.
void main() {
  test('every level from 21 to 100 played through', () {
    GeidiGame.audioEnabled = false;
    final failures = <String>[];
    for (var i = 20; i < 100; i++) {
      final g = GeidiGame();
      g.onGameResize(Vector2(1280, 720));
      g.land = i ~/ 20;
      g.startLevel(i % 20);
      g.demo = false;
      g.demoRequested = false;
      g.touchId = 1;
      g.touchStart = const Offset(400, 300);
      g.touchPos = const Offset(458, 300);
      var frames = 0;
      var deaths = 0;
      final land = i ~/ 20;
      final num = i % 20 + 1;
      var heartsMin = g.hearts;
      while (!g.finished && frames < 60 * 90) {
        // hold right
        g.analog = 1.0;
        g.touchPos = const Offset(458, 300);
        // jump what is in front of him. A canal that has planks laid across it
        // is walked, not jumped: the planks are the floor.
        final ahead = g.hx + 40;
        var jump = false;
        for (final w in g.level.water) {
          final planked = g.level.planks.any((p) =>
              p[0] - p[2] / 2 < w[0] + 40 && p[0] + p[2] / 2 > w[1] - 40);
          if (!planked && ahead > w[0] - 30 && g.hx < w[1] - 10) jump = true;
        }
        for (final f in g.level.fires) {
          if (ahead > f[0] - 20 && g.hx < f[0] + f[1]) jump = true;
        }
        for (final s in g.level.sink) {
          if (ahead > s[0] - 30 && g.hx < s[1]) jump = true;
        }

        // a bug in the way: swing at it as soon as it is in reach, and again
        // while it is closing, because one swing has a cooldown
        for (var b = 0; b < g.level.insects.length; b++) {
          if (g.killed.contains(b)) continue;
          final bx = g.level.insects[b].dx + (g.insOff[b] ?? 0.0);
          final by = g.level.insects[b].dy - (g.insLift[b] ?? 0.0);
          if ((bx - g.hx).abs() < 78 && (by - g.hy).abs() < 90) {
            g.strikeTap = true;
            g.facingRight = bx > g.hx;
          }
        }
        // a boss: hit it when it is open, and keep away when it is not
        if (g.level.boss) {
          final open = g.bossPhase == (g.level.bossKind == 1 ? 1 : 3);
          if (open && (g.bossX - g.hx).abs() < 110) g.strikeTap = true;
          if (!open && (g.bossX - g.hx).abs() < 70) g.analog = -1.0;
        }
        if (jump && g.onGround) g.jumpTap = true;
        g.update(1 / 60);
        frames++;
        if (g.dead) deaths++;
        if (g.hearts < heartsMin) heartsMin = g.hearts;
        if (g.hearts <= 0) break;
      }
      final ok = g.finished;
      final row = 'LEVEL $i land=$land n=$num '
          'finished=$ok t=${(frames / 60).toStringAsFixed(1)}s '
          'deaths=$deaths hearts=${g.hearts} killed=${g.killed.length} '
          'insects=${g.level.insects.length} flag=${g.level.flagX.toStringAsFixed(0)} '
          'x=${g.hx.toStringAsFixed(0)}';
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
