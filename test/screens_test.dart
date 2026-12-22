import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  tester.takeException();
}

Future<void> shot(WidgetTester tester, String name, Size size, Widget page,
    {int n = 40}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  app.GeidiGame.audioEnabled = false;
  app.GamePage.homeEnabled = true;
  await tester.pumpWidget(MaterialApp(home: page));
  await frames(tester, n);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  testWidgets('home 780x360', (t) async =>
      shot(t, 'home_780x360', const Size(780, 360), const app.HomePage()));
  testWidgets('home 360x640', (t) async =>
      shot(t, 'home_360x640', const Size(360, 640), const app.HomePage()));
  testWidgets('home 390x844', (t) async =>
      shot(t, 'home_390x844', const Size(390, 844), const app.HomePage()));
  testWidgets('select 780x360', (t) async => shot(
      t, 'select_780x360', const Size(780, 360),
      const app.GamePage(startSelect: true, fromHome: true)));
  testWidgets('select 360x640', (t) async => shot(
      t, 'select_360x640', const Size(360, 640),
      const app.GamePage(startSelect: true, fromHome: true)));
  testWidgets('play 780x360', (t) async => shot(
      t, 'play_780x360', const Size(780, 360),
      const app.GamePage(fromHome: true)));
  testWidgets('play 360x640', (t) async => shot(
      t, 'play_360x640', const Size(360, 640),
      const app.GamePage(fromHome: true)));
}
