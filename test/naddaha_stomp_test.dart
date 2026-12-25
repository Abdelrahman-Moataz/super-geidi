import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// Landing on the canal land's boss. It is the first thing anyone tries, so it
// must never cost a heart: he bounces off her head whether she is calling or
// silent, and it only counts as a hit when the fight says she is open.
void main() {
  GeidiGame make() {
    GeidiGame.audioEnabled = false;
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.land = 1;
    g.startLevel(19); // the boss level of the canal land
    g.demo = false;
    g.demoRequested = false;
    return g;
  }

  test('landing on her while she calls costs nothing', () {
    final g = make();
    // put him at her feet so the fight starts, then let it run a beat
    g.hx = g.level.bossX - 120;
    // the fight starts after the warning (1.9 s) and the break-out (0.95 s)
    for (var i = 0; i < 230; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('BOSS kind=${g.level.bossKind} phase=${g.bossPhase} '
        'x=${g.bossX.toStringAsFixed(0)} arose=${g.bossArose} '
        'levelX=${g.level.bossX.toStringAsFixed(0)} hearts=${g.hearts}');
    final before = g.hearts;
    g.hx = g.level.bossX;
    g.hy = 380;
    g.vy = 400;
    g.invuln = 0;
    var bounced = false;
    for (var i = 0; i < 40; i++) {
      g.update(1 / 60);
      if (g.vy < -100) bounced = true;
    }
    // ignore: avoid_print
    print('LANDED hearts=${g.hearts} before=$before bounced=$bounced '
        'phase=${g.bossPhase} bossHp=${g.bossHp}');
    expect(g.hearts, before, reason: 'landing on her cost him a heart');
    expect(bounced, isTrue, reason: 'he did not bounce off her head');
  });

  test('landing on her while she is silent hurts her', () {
    final g = make();
    g.hx = g.level.bossX - 120;
    for (var i = 0; i < 230; i++) {
      g.update(1 / 60);
    }
    // wait for the silence: that is the open window
    var guard = 0;
    while (g.bossPhase != 1 && guard < 400) {
      g.update(1 / 60);
      guard++;
    }
    // ignore: avoid_print
    print('OPEN phase=${g.bossPhase} hp=${g.bossHp}');
    final hpBefore = g.bossHp;
    g.hx = g.level.bossX;
    g.hy = 380;
    g.vy = 400;
    g.invuln = 0;
    for (var i = 0; i < 40; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('HIT hp=${g.bossHp} before=$hpBefore hearts=${g.hearts}');
    expect(g.bossHp, lessThan(hpBefore),
        reason: 'a landing in the open window did not hurt her');
  });
}
