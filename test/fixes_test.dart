import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

// The six things he found in 1.0.42, each pinned by a test.

void main() {
  test('a stomp kills whatever the bug is doing', () {
    for (var kind = 0; kind < 3; kind++) {
      for (final fromHigh in [true, false]) {
        final g = GeidiGame();
        g.onGameResize(Vector2(1280, 720));
        g.startLevel(0);
        // one bug of this kind, standing on the ground
        g.level.insects
          ..clear()
          ..add(const Offset(900, 542));
        g.level.insectKind
          ..clear()
          ..add(kind);
        // a hopper is put part way through a hop, which lifts it off the
        // ground: that is the case that used to kill him
        if (kind == 1) g.update(1 / 60);
        // a flyer hangs well above the ground, so it can only be landed on
        // from above it: the low drop is a side hit, and rightly so
        if (kind == 2 && !fromHigh) continue;
        final bx = g.debugInsectXs()[0];
        g.hx = bx;
        g.hy = fromHigh ? 420 : 512;
        g.vy = 300;
        var killed = false;
        for (var i = 0; i < 40; i++) {
          g.update(1 / 60);
          if (g.killed.contains(0)) {
            killed = true;
            break;
          }
        }
        // ignore: avoid_print
        print('STOMP kind=$kind fromHigh=$fromHigh killed=$killed '
            'lives=${g.lives} dead=${g.dead}');
        expect(killed, isTrue, reason: 'kind $kind was not stomped');
        expect(g.lives, 3, reason: 'stomping kind $kind cost him a life');
        expect(g.dead, isFalse);
      }
    }
  });

  test('losing a life carries on by itself', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.invuln = 0;
    g.debugDie();
    // ignore: avoid_print
    print('DIE dead=${g.dead} lives=${g.lives} blink=${g.heartBlink} '
        'flash=${g.invuln}');
    expect(g.dead, isTrue);
    expect(g.lives, 2);
    // the corner never blinks at him: the character carries the flash
    expect(g.heartBlink, 0);
    expect(g.invuln, greaterThan(0), reason: 'he does not flash when he goes down');
    // no input at all: the level has to carry on by itself
    for (var i = 0; i < 120; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('AFTER dead=${g.dead} lives=${g.lives} hx=${g.hx.toStringAsFixed(0)}');
    expect(g.dead, isFalse, reason: 'it waited for a tap');
    expect(g.lives, 2);
  });

  test('no two blocks touch, in any level', () {
    for (var land = 0; land < 5; land++) {
      for (var i = 0; i < fieldLevelCount; i++) {
        final lv = buildLevel(i, land);
        for (var a = 0; a < lv.blocks.length; a++) {
          for (var b = a + 1; b < lv.blocks.length; b++) {
            final gap = (lv.blocks[a].dx - lv.blocks[b].dx).abs();
            expect(gap, greaterThanOrEqualTo(84),
                reason: 'land $land level ${i + 1}: two blocks ${gap.toInt()} '
                    'apart');
          }
        }
      }
    }
  });

  test('what a block gives comes out one way, every time', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    g.level.blocks
      ..clear()
      ..add(const Offset(900, 430));
    g.level.blockKind
      ..clear()
      ..add(blockItem);
    g.facingRight = true;
    g.debugBump(0);
    final pk = g.pickups.first;
    // ignore: avoid_print
    print('DROP y=${pk.y} blockTop=${430 - 31} vy=${pk.vy} vx=${pk.vx}');
    expect(pk.y, lessThan(430 - 31), reason: 'it did not come out the top');
    expect(pk.vy, lessThan(0), reason: 'it did not rise');
    expect(pk.vx, greaterThan(0), reason: 'it did not step to his side');
    // and it settles on the ground
    for (var i = 0; i < 90; i++) {
      g.update(1 / 60);
    }
    // ignore: avoid_print
    print('SETTLED y=${pk.y} x=${pk.x.toStringAsFixed(0)}');
    expect(pk.y, greaterThan(500));
  });
}
