import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  test('a hundred levels, twenty to a land', () {
    expect(app.fieldLevelCount, 20);
    expect(app.landNames.length * app.fieldLevelCount, 100);
  });

  test('every level is a level: floor under the flag, nothing floating', () {
    for (var land = 0; land < app.landNames.length; land++) {
      var lastEnd = 0.0;
      for (var i = 0; i < app.fieldLevelCount; i++) {
        final lv = app.buildLevel(i, land);
        final where = '${app.landNames[land]} $i';
        expect(lv.ground, isNotEmpty, reason: '$where has no floor');
        // the flag stands on ground, not over a hole
        expect(
            lv.ground.any((g) => lv.flagX > g[0] && lv.flagX < g[1]), isTrue,
            reason: '$where: the flag is over a hole');
        // water never runs under solid floor
        for (final w in lv.water) {
          for (final g in lv.ground) {
            final overlap = w[0] < g[1] - 1 && w[1] > g[0] + 1;
            expect(overlap, isFalse, reason: '$where: water inside the floor');
          }
        }
        // every bug stands on ground he can reach, and inside the level
        for (var k = 0; k < lv.insects.length; k++) {
          final b = lv.insects[k];
          final kind = k < lv.insectKind.length ? lv.insectKind[k] : 0;
          expect(b.dx > -200 && b.dx < lv.endX, isTrue,
              reason: '$where: a bug outside the level');
          // the flyer lives over the water on purpose; the other two walk
          if (kind != 2 && i >= 3) {
            final onFloor =
                lv.ground.any((g) => b.dx > g[0] && b.dx < g[1]);
            final onShelf = lv.platforms
                .any((pl) => b.dx > pl[0] - pl[2] / 2 && b.dx < pl[0] + pl[2] / 2);
            expect(onFloor || onShelf, isTrue,
                reason: '$where: a bug standing over a hole');
          }
        }
        // crates land on ground too
        for (final c in lv.crates) {
          expect(lv.ground.any((g) => c.dx > g[0] && c.dx < g[1]), isTrue,
              reason: '$where: a crate over a hole');
        }
        // the levels made by the generator never get shorter as the number
        // goes up; the three hand-made ones were drawn by hand and keep the
        // lengths they were drawn with
        if (i >= 4 && lastEnd > 0) {
          expect(lv.endX >= lastEnd, isTrue,
              reason: '$where is shorter than the level before it');
        }
        lastEnd = lv.endX;
        // the hazards of this land live inside the level
        for (final f in lv.fires) {
          expect(f[0] > -400 && f[0] < lv.endX, isTrue, reason: '$where fire');
        }
        for (final d in lv.drops) {
          expect(d[0] > -400 && d[0] < lv.endX, isTrue, reason: '$where dates');
        }
        for (final s in lv.sink) {
          expect(s[1] > s[0] && s[1] < lv.endX, isTrue, reason: '$where sand');
        }
      }
    }
  });

  test('the last level of the field and the canal is a boss, the rest are not',
      () {
    final last = app.fieldLevelCount - 1;
    for (var land = 0; land < app.landNames.length; land++) {
      for (var i = 0; i < app.fieldLevelCount; i++) {
        final lv = app.buildLevel(i, land);
        if (i == last && land <= 1) {
          expect(lv.boss, isTrue, reason: '${app.landNames[land]} $i');
          // the arena is him and the monster: nothing else in it
          expect(lv.water, isEmpty);
          expect(lv.insects, isEmpty);
          expect(lv.crates, isEmpty);
          expect(lv.ground.length, 1);
        } else {
          expect(lv.boss, isFalse, reason: '${app.landNames[land]} $i');
        }
      }
    }
  });

  test('levels past the third have something in them', () {
    for (var land = 0; land < app.landNames.length; land++) {
      for (var i = 3; i < app.fieldLevelCount; i++) {
        final lv = app.buildLevel(i, land);
        final where = '${app.landNames[land]} $i';
        if (lv.boss) continue;
        expect(lv.insects.length >= 3, isTrue, reason: '$where has too few bugs');
        expect(lv.crates, isNotEmpty, reason: '$where has no crate');
        expect(lv.endX > 2200, isTrue, reason: '$where is too short');
      }
    }
  });

  test('a generated level is the same level every time', () {
    for (var land = 0; land < app.landNames.length; land++) {
      for (final i in [4, 11, 17]) {
        final a = app.buildLevel(i, land);
        final b = app.buildLevel(i, land);
        expect(a.endX, b.endX);
        expect(a.insects.length, b.insects.length);
        for (var k = 0; k < a.insects.length; k++) {
          expect(a.insects[k].dx, b.insects[k].dx);
        }
        expect(a.crates.length, b.crates.length);
      }
    }
  });
}
