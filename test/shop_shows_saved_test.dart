import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  testWidgets('the shop shows what the file says', (tester) async {
    SharedPreferences.setMockInitialValues({
      'sg.straw': 500,
      'sg.owned': 1,
      'sg.char': 0,
      'sg.done': 0,
    });
    await app.Save.load();
    print('SAVE loaded straw=${app.Save.straw}');
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    app.GeidiGame.audioEnabled = false;
    app.GeidiApp.loadFonts = false;
    await tester.pumpWidget(const MaterialApp(home: app.GamePage(startShop: true)));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final texts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').where((d) => d.contains('قش') || d.contains('دكان')).toList();
    print('TEXTS: $texts');
    expect(find.text('قش 500'), findsOneWidget);
  });
}
