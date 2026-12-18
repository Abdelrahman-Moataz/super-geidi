import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

double peakFor(int holdFrames) {
  final g = GeidiGame();
  g.onGameResize(Vector2(1280, 720));
  g.startLevel(0);
  final y0 = g.hy;
  var low = y0;
  for (var i = 0; i < 150; i++) {
    g.jumpHeld = i < holdFrames;
    g.update(1 / 60);
    if (g.hy < low) low = g.hy;
  }
  return y0 - low;
}

void main() {
  test('a tap hops, a hold jumps', () {
    final tap = peakFor(2); // ~33 ms press
    final hold = peakFor(60);
    print('JUMP tap=${tap.toStringAsFixed(1)} hold=${hold.toStringAsFixed(1)} '
        'ratio=${(tap / hold).toStringAsFixed(2)}');
    expect(hold, greaterThan(100));
    expect(tap / hold, greaterThan(0.15));
    expect(tap / hold, lessThan(0.5));
  });

  test('one frame can never move him a long way', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.analog = 1.0;
    g.right = true;
    final x0 = g.hx;
    final h0 = g.hearts;
    // a frame that comes back from the background carries seconds of time
    g.update(6.0);
    print('CLAMP dx=${(g.hx - x0).toStringAsFixed(1)} hearts $h0->${g.hearts}');
    expect((g.hx - x0).abs(), lessThan(80));
    expect(g.hearts, h0);
  });

  test('a stomp holds the world still for a beat', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.hx = g.debugInsectXs()[0];
    g.hy = g.level.insects[0].dy - 10;
    g.vy = 400;
    g.update(1 / 60);
    print('STOMP killed=${g.killed.contains(0)} hitStop=${g.hitStop.toStringAsFixed(3)}');
    expect(g.killed.contains(0), isTrue);
    expect(g.hitStop, greaterThan(0));
    final y = g.hy;
    g.update(1 / 60); // frozen
    expect(g.hy, y);
  });
}
