import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  test('the field ends with a boss in front of its flag', () {
    final lv = app.buildLevel(2, 0);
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

  test('the other lands have no boss yet', () {
    for (var land = 1; land < 5; land++) {
      expect(app.buildLevel(2, land).boss, isFalse);
    }
  });
}
