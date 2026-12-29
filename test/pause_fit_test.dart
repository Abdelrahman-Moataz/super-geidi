import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The two things the automated tester found on 29 Dec, held down by a test:
// the pause panel fits the height a phone actually gives it, and the three
// small controls it named are 48 dp targets. Sizes are the ones a phone on its
// side hands the game: a Pixel 7 gives 915x412 (411 dp of height), a browser
// with its own bars about 390, and a small phone less.
Future<void> openPause(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  app.GeidiApp.loadFonts = false;
  await loadCairo(tester);
  addTearDown(() => app.GeidiApp.loadFonts = true);
  app.GamePage.homeEnabled = false;
  addTearDown(() => app.GamePage.homeEnabled = true);
  await tester.pumpWidget(
      MaterialApp(home: app.GamePage(startLand: 0, startLevelIndex: 0)));
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.tap(find.byKey(const Key('pauseButton')));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}


// The game draws with Cairo, and a test font has different metrics: load the
// real one so the heights measured here are the heights a phone gets.
Future<void> loadCairo(WidgetTester tester) async {
  final loader = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
  await tester.runAsync(() => loader.load());
}

void main() {
  const shapes = <String, Size>{
    'pixel7': Size(915, 412),
    'phone390': Size(844, 390),
    'small360': Size(720, 360),
    'browser320': Size(640, 320),
  };
  for (final shape in shapes.entries) {
    testWidgets('pause panel fits ${shape.key}', (tester) async {
      await openPause(tester, shape.value);
      final thrown = tester.takeException();
      expect(thrown, isNull, reason: '${shape.key} threw $thrown');
      expect(find.text('وقفة'), findsOneWidget);
      final buttons = find.byType(ElevatedButton);
      expect(buttons, findsNWidgets(5));
      for (var i = 0; i < 5; i++) {
        final r = tester.getRect(buttons.at(i));
        // ignore: avoid_print
        print('PAUSE ${shape.key} $i $r');
        expect(r.top, greaterThanOrEqualTo(0.0), reason: 'row $i starts above 0');
        expect(r.bottom, lessThanOrEqualTo(shape.value.height),
            reason: 'row $i runs off the bottom: $r');
        expect(r.height, greaterThanOrEqualTo(48.0),
            reason: 'row $i is under a 48 dp finger: $r');
      }
    });
  }

  testWidgets('the front door targets are 48 dp', (tester) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GeidiApp.loadFonts = false;
    await loadCairo(tester);
  await loadCairo(tester);
    addTearDown(() => app.GeidiApp.loadFonts = true);
    await tester.pumpWidget(const MaterialApp(home: app.HomePage()));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final thrown = tester.takeException();
    expect(thrown, isNull, reason: 'front door threw $thrown');
    for (final key in ['demoLink', 'brandCredit']) {
      final r = tester.getRect(find.byKey(Key(key)));
      // ignore: avoid_print
      print('HOME $key $r');
      expect(r.height, greaterThanOrEqualTo(48.0), reason: '$key is $r');
      expect(r.width, greaterThanOrEqualTo(48.0), reason: '$key is $r');
    }
  });
}
