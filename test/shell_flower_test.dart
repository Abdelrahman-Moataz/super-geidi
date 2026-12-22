import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// The shell and the flower, driven the way a player drives them.
void main() {
  test('a stomped beetle leaves a shell he can kick into another bug', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    // drop him onto the first beetle from above, the way a stomp happens
    final bx = g.debugInsectXs()[0];
    g.hx = bx;
    g.hy = g.level.insects[0].dy - 10;
    g.vy = 400;
    g.update(1 / 60);
    print('STOMP killed=${g.killed.contains(0)} shells=${g.shells.length}');
    expect(g.killed.contains(0), isTrue);
    expect(g.shells, isNotEmpty);
    // land first, then walk into it: it should be kicked away, not hurt him
    g.analog = 0;
    for (var i = 0; i < 90; i++) {
      g.update(1 / 60);
    }
    final shellX = g.shells.first.x;
    g.hx = shellX + 70;
    g.hy = 560;
    g.analog = -1.0;
    for (var i = 0; i < 40; i++) {
      g.update(1 / 60);
      if (g.shells.isEmpty || g.shells.first.vx.abs() > 100) break;
    }
    print('KICK vx=${g.shells.isEmpty ? 'gone' : g.shells.first.vx} '
        'x=${g.shells.isEmpty ? '-' : g.shells.first.x.toStringAsFixed(0)} '
        'lives=${g.lives}');
    expect(g.shells.isEmpty || g.shells.first.vx.abs() > 100, isTrue);
    expect(g.lives, 3);
  });

  test('the flower throws and the throw kills', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.flower = true;
    g.big = true;
    // stand just left of the first bug, facing it
    final bx = g.debugInsectXs()[0];
    g.hx = bx - 150;
    g.facingRight = true;
    g.attackHeld = true;
    g.update(1 / 60);
    print('THROW shots=${g.shots.length}');
    expect(g.shots, isNotEmpty);
    g.attackHeld = false;
    for (var i = 0; i < 40; i++) {
      g.update(1 / 60);
    }
    print('HIT killed=${g.killed} shots=${g.shots.length}');
    expect(g.killed.contains(0), isTrue);
  });
}
