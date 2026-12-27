import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// The end of a level, drawn by the game itself, one frame every 180 ms from the
// moment he touches the flag to the card. Six frames is the whole move: the
// grip, the slide, the drop and the card.
void main() {
  testWidgets('the pole, beat by beat', (tester) async {
    app.GeidiGame.audioEnabled = false;
    final g = app.GeidiGame();
    g.onGameResize(Vector2(844, 390));
    g.startLevel(0);
    g.demo = false;
    g.demoRequested = false;
    g.touchId = 1;
    g.touchStart = const Offset(400, 300);
    g.touchPos = const Offset(458, 300); // thumb right: walk into the flag
    g.hx = g.level.flagX - 60;
    g.lastSafeX = g.hx;
    g.camX = g.hx - 400;

    Future<void> shot(String name) async {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      g.render(canvas);
      final pic = rec.endRecording();
      final img = await pic.toImage(844, 390);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('test/shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      // ignore: avoid_print
      print('SHOT $name phase=${g.endPhase} hy=${g.hy.toStringAsFixed(0)}');
    }

    // walk in until the level starts ending
    var frames = 0;
    while (g.endPhase == 0 && frames < 600) {
      g.update(1 / 60);
      frames++;
    }
    expect(g.endPhase, greaterThan(0));
    // then one frame every 180 ms, which is a phone's eye on the move
    for (var i = 0; i < 6; i++) {
      for (var f = 0; f < 12; f++) {
        g.update(1 / 60);
      }
      await tester.runAsync(() => shot('seq_$i'));
    }
    addTearDown(tester.view.reset);
  });
}
