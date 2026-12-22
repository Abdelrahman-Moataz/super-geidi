import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  test('every block hands out what it says it does', () {
    for (final kind in [
      blockCoin,
      blockItem,
      blockBrick,
      blockStraw,
      blockLife,
      blockBuff,
    ]) {
      final g = GeidiGame();
      g.onGameResize(Vector2(1280, 720));
      g.startLevel(0);
      // put one block of this kind in the level and bump it
      g.level.blocks
        ..clear()
        ..add(const Offset(600, 430));
      g.level.blockKind
        ..clear()
        ..add(kind);
      g.blockUsed.clear();
      final straw0 = g.straw;
      final lives0 = g.lives;
      final pick0 = g.pickups.length;
      final power0 = g.powerKind;
      g.debugBump(0);
      print('KIND $kind straw $straw0->${g.straw} lives $lives0->${g.lives} '
          'pickups ${g.pickups.length - pick0} power $power0->${g.powerKind} '
          'used=${g.blockUsed}');
      expect(g.blockUsed.contains(0), isTrue);
      switch (kind) {
        case blockCoin:
          expect(g.straw, straw0 + 3);
          break;
        case blockItem:
          expect(g.pickups.length, pick0 + 1);
          break;
        case blockStraw:
          expect(g.straw, straw0 + 8);
          break;
        case blockLife:
          expect(g.lives, lives0 + 1);
          break;
        case blockBuff:
          expect(g.powerKind, greaterThanOrEqualTo(0));
          break;
      }
    }
  });
}
