import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// The three throwers throw what they carry, and the throw behaves the way the
// design says: same double tap as the swing, it kills the first bug it meets,
// it comes back to the hand on its own, and while it is out a second tap does
// nothing. Driven through the pointer path a player uses.
void main() {
  GeidiGame game(int who) {
    final g = GeidiGame();
    GeidiGame.audioEnabled = false;
    g.onGameResize(Vector2(1280, 720));
    g.charIndex = who;
    g.startLevel(0);
    g.demo = false;
    g.demoRequested = false;
    return g;
  }

  void doubleTap(GeidiGame g) {
    final w = g.size.x, h = g.size.y;
    final o = Offset(w * 0.7, h * 0.7);
    g.onPointer({1: o}, true);
    g.onPointer({}, false);
    g.update(1 / 60);
    g.onPointer({1: o}, true);
    g.onPointer({}, false);
    g.update(1 / 60);
  }

  test('حسن البطيخ throws the melon, it kills, and it comes back', () {
    final g = game(7);
    expect(g.me.thrower, isTrue, reason: 'حسن should be a thrower');
    // stand him just short of the first bug, facing it
    final bugX = g.debugInsectXs()[0];
    g.hx = bugX - 120;
    g.hy = g.hy;
    g.update(1 / 60);
    doubleTap(g);
    final outAtThrow = g.propOut;
    print('THROW out=$outAtThrow kills=${g.killed.length} hx=${g.hx.toStringAsFixed(0)} '
        'bug=${bugX.toStringAsFixed(0)} prop=(${g.propX.toStringAsFixed(0)},${g.propY.toStringAsFixed(0)})');
    expect(outAtThrow, greaterThan(2.0), reason: 'the double tap did not throw');

    // while it is out, a second double tap must not throw again
    doubleTap(g);
    print('SECOND out=${g.propOut}');
    expect(g.propOut, lessThan(outAtThrow),
        reason: 'the prop was thrown twice before it came back');

    var killedAt = -1;
    for (var i = 0; i < 60 * 4; i++) {
      g.update(1 / 60);
      if (g.killed.isNotEmpty && killedAt < 0) {
        killedAt = i;
        print('HIT frame=$i prop=(${g.propX.toStringAsFixed(0)},${g.propY.toStringAsFixed(0)})');
      }
    }
    print('AFTER killed=${g.killed.length} killedAt=$killedAt out=${g.propOut}');
    expect(g.killed, isNotEmpty, reason: 'the thrown prop killed nothing');
    expect(g.propOut, 0, reason: 'the prop never came back to his hand');
  });

  test('a melee character still swings and never throws', () {
    final g = game(0);
    expect(g.me.thrower, isFalse);
    g.hx = 200;
    g.update(1 / 60);
    doubleTap(g);
    print('MELEE swing=${g.swing.toStringAsFixed(2)} out=${g.propOut}');
    expect(g.swing, greaterThan(0), reason: 'the melee swing did not fire');
    expect(g.propOut, 0, reason: 'a melee character threw something');
  });
}
