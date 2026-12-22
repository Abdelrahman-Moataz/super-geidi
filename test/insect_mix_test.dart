import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The mix of a land's three insects changes level to level, but a land only
// ever uses its own three, the count climbs without spiking, and the same
// level is the same every time.

void main() {
  test('a land varies its mix, and only ever uses its own three', () {
    for (var land = 0; land < app.landNames.length; land++) {
      final shapes = <String>{};
      for (var i = 0; i < app.fieldLevelCount; i++) {
        final lv = app.buildLevel(i, land);
        if (lv.boss) continue;
        final kinds = lv.insectKind.toSet().toList()..sort();
        expect(kinds.isNotEmpty, isTrue, reason: '${app.landNames[land]} $i');
        for (final k in lv.insectKind) {
          expect(k, inInclusiveRange(0, 2),
              reason: '${app.landNames[land]} $i borrowed a kind');
        }
        shapes.add('${lv.insectKind.join(',')}');
      }
      expect(shapes.length, greaterThanOrEqualTo(4),
          reason: '${app.landNames[land]} repeats the same trio');
    }
  });

  test('the count climbs across a land and never spikes', () {
    for (var land = 0; land < app.landNames.length; land++) {
      var prev = -1;
      var single = 0;
      for (var i = 0; i < app.fieldLevelCount; i++) {
        final lv = app.buildLevel(i, land);
        if (lv.boss) continue;
        final n = lv.insects.length;
        expect(n, greaterThanOrEqualTo(2));
        if (prev >= 0) {
          expect(n - prev, lessThanOrEqualTo(2),
              reason:
                  '${app.landNames[land]} level ${i + 1} spikes from $prev to $n');
        }
        if (i >= 3 && lv.insectKind.toSet().length == 1) {
          single++;
          expect(n, lessThanOrEqualTo(4),
              reason: 'a one-kind level should be the short one');
        }
        prev = n;
      }
      expect(single, greaterThanOrEqualTo(1),
          reason: '${app.landNames[land]} never gives him a one-kind level');
    }
  });

  test('the same level is the same mix every time', () {
    for (var land = 0; land < app.landNames.length; land++) {
      for (final i in [3, 7, 11, 15, 18]) {
        final a = app.buildLevel(i, land);
        final b = app.buildLevel(i, land);
        expect(a.insectKind, b.insectKind);
        expect(a.insects.length, b.insects.length);
      }
    }
  });
}
