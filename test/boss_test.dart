import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  test('the field ends with a boss in front of its flag', () {
    final lv = app.buildLevel(app.fieldLevelCount - 1, 0);
    expect(lv.boss, isTrue);
    expect(lv.bossHp, greaterThan(0));
    expect(lv.bossX, lessThan(lv.flagX));
    expect(lv.bossMin, lessThan(lv.bossMax));
    for (final w in lv.water) {
      expect(lv.bossX > w[0] - 90 && lv.bossX < w[1] + 90, isFalse,
          reason: 'the boss must not stand over a canal');
    }
  });

  test('the other levels of the field have no boss yet', () {
    expect(app.buildLevel(0, 0).boss, isFalse);
    expect(app.buildLevel(1, 0).boss, isFalse);
  });

  test('every land ends with its own boss', () {
    // the field ends with the beetle, the canal with النداهة, the gran with
    // the scorpion king, the grove with the bat, the desert with the lizard
    final field = app.buildLevel(app.fieldLevelCount - 1, 0);
    expect(field.boss, isTrue);
    expect(field.bossKind, 0);
    final canal = app.buildLevel(app.fieldLevelCount - 1, 1);
    expect(canal.boss, isTrue);
    expect(canal.bossKind, 1);
    final gran = app.buildLevel(app.fieldLevelCount - 1, 2);
    expect(gran.boss, isTrue);
    expect(gran.bossKind, 2);
    final nakhl = app.buildLevel(app.fieldLevelCount - 1, 3);
    expect(nakhl.boss, isTrue);
    expect(nakhl.bossKind, 3);
    final sahra = app.buildLevel(app.fieldLevelCount - 1, 4);
    expect(sahra.boss, isTrue);
    expect(sahra.bossKind, 4);
  });
}
