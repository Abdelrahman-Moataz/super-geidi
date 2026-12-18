import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  testWidgets('portrait asks for the phone to be turned, landscape plays, '
      'and the game is never torn down by the turn', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    GamePage.homeEnabled = false;
    await tester.pumpWidget(const GeidiApp());
    await tester.pump(const Duration(milliseconds: 60));

    // landscape: the level is on screen and nothing is covering it
    expect(find.text('لف الموبايل بالعرض'), findsNothing);
    final before = tester.element(find.byType(GameWidget<GeidiGame>));

    // turn the phone upright
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('لف الموبايل بالعرض'), findsOneWidget);
    expect(find.text('اللعبة بتتلعب والموبايل في وضع أفقي'), findsOneWidget);
    final during = tester.element(find.byType(GameWidget<GeidiGame>));
    print('ROTATE portrait gate shown, same game element: '
        '${identical(before, during)}');
    expect(identical(before, during), isTrue,
        reason: 'the game page was rebuilt when the phone turned, so a level '
            'could be lost on a rotation');

    // back to landscape
    tester.view.physicalSize = const Size(844, 390);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('لف الموبايل بالعرض'), findsNothing);
    expect(identical(before, tester.element(find.byType(GameWidget<GeidiGame>))), isTrue);

    // let the font loader and the game loop settle before the tree goes away,
    // otherwise the test harness reports a pending frame callback at teardown
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
