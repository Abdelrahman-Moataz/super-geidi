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
    for (var i = 0; i < 90; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('BOSS kind=${g.level.bossKind} phase=${g.bossPhase} '
        'x=${g.bossX.toStringAsFixed(0)} hearts=${g.hearts}');
    final before = g.hearts;
    g.hx = g.bossX;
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
}
