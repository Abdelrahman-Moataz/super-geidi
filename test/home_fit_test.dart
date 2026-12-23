import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The front door at the three shapes a phone actually gives it: a phone held
// upright, the same phone turned on its side, and a short browser window.
Future<void> snap(WidgetTester tester, Size size, String name) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  app.GeidiGame.audioEnabled = false;
  await tester.pumpWidget(const MaterialApp(home: app.HomePage()));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
  // ignore: avoid_print
  print('HOME $name ${size.width.toInt()}x${size.height.toInt()}');
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  testWidgets('phone portrait', (t) => snap(t, const Size(390, 844), 'home_390x844'));
  testWidgets('phone landscape', (t) => snap(t, const Size(844, 390), 'home_844x390'));
  testWidgets('short window', (t) => snap(t, const Size(1280, 445), 'home_1280x445'));
  testWidgets('very short', (t) => snap(t, const Size(800, 260), 'home_800x260'));
  testWidgets('tiny', (t) => snap(t, const Size(430, 220), 'home_430x220'));
}
