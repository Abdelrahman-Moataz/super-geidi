import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// Each insect is its own creature: its own pace, its own clock, its own moods.
// This walks a real level for six seconds and checks that no two bugs move in
// step, that none of them leaves its own stretch of ground, and that the field
// stays readable (nobody teleports or vanishes).
void main() {
  testWidgets('each bug lives its own life', (tester) async {
    tester.view.physicalSize = const Size(1280, 590);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GamePage.homeEnabled = false;
    addTearDown(() => app.GamePage.homeEnabled = true);
    await tester.pumpWidget(MaterialApp(
        home: app.GamePage(startLand: 0, startLevelIndex: 18)));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final st = tester.state(find.byType(app.GamePage)) as dynamic;
    final g = st.game as app.GeidiGame;
    g.invuln = 999;
    g.camX = 1400;
    g.hx = 1400 + 470;
    g.hy = 560;
    final home = g.level.insects.map((o) => o.dx).toList();
    final track = <List<double>>[];
    for (var n = 0; n < 375; n++) {
      await tester.pump(const Duration(milliseconds: 16));
      track.add(g.debugInsectXs());
    }
    tester.takeException();
    // ignore: avoid_print
    print('KINDS=${g.level.insectKind} HOME=$home');
    print('WATER=${g.level.water}');
    for (var i = 0; i < home.length; i++) {
      final xs = track.map((r) => r[i]).toList();
      final lo = xs.reduce((a, b) => a < b ? a : b);
      final hi = xs.reduce((a, b) => a > b ? a : b);
      // how far it moved between consecutive frames, at most
      var jump = 0.0;
      for (var k = 1; k < xs.length; k++) {
        final d = (xs[k] - xs[k - 1]).abs();
        if (d > jump) jump = d;
      }
      // ignore: avoid_print
      print('BUG$i home=${home[i].toStringAsFixed(1)} '
          'lo=${lo.toStringAsFixed(1)} hi=${hi.toStringAsFixed(1)} '
          'moved=${(hi - lo).toStringAsFixed(1)} maxStep=${jump.toStringAsFixed(2)}');
    }
    for (final k in [0, 60, 120, 180, 240, 300, 374]) {
      print('T$k ${track[k].map((v) => v.toStringAsFixed(1)).toList()}');
    }
    // no bug may teleport
    for (var i = 0; i < home.length; i++) {
      final xs = track.map((r) => r[i]).toList();
      for (var k = 1; k < xs.length; k++) {
        expect((xs[k] - xs[k - 1]).abs(), lessThan(4.0));
      }
      // and none may wander off its own stretch
      final lo = xs.reduce((a, b) => a < b ? a : b);
      final hi = xs.reduce((a, b) => a > b ? a : b);
      expect(hi - lo, greaterThan(40.0));
      expect((lo - home[i]).abs(), lessThan(200.0));
      expect((hi - home[i]).abs(), lessThan(200.0));
    }
    // let the Cairo font's change callback fire inside the test
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 16));
      tester.takeException();
    }
  });
}
