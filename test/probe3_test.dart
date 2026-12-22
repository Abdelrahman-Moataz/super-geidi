import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  test('level 0 layout', () {
    final g = GeidiGame();
    g.onGameResize(Vector2(1280, 720));
    g.startLevel(0);
    print('BLOCKS ${g.level.blocks}');
    print('KINDS ${g.level.blockKind}');
    print('OBST ${g.level.obstacles}');
    print('INSECTS ${g.level.insects} ${g.level.insectKind}');
  });
}
