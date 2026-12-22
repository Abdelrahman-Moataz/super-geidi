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

  test('only the canal land and the last one have a boss', () {
    // the field ends with the beetle, the canal with النداهة
    final field = app.buildLevel(app.fieldLevelCount - 1, 0);
    expect(field.boss, isTrue);
    expect(field.bossKind, 0);
    final canal = app.buildLevel(app.fieldLevelCount - 1, 1);
    expect(canal.boss, isTrue);
    expect(canal.bossKind, 1);
    for (final land in [2, 3, 4]) {
      expect(app.buildLevel(app.fieldLevelCount - 1, land).boss, isFalse);
    }
  });
}
