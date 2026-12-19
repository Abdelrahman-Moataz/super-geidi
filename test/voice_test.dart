import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supergeidi_flame/main.dart' as app;

// Measured from the shipped files with ffprobe, in seconds. The map in the game
// is what the mixer counts against, so if these drift apart a line gets cut
// short or the mixer frees the voice slot while it is still talking.
const Map<String, double> measured = {
  'voice_jump': 0.620083,
  'voice_attack': 0.833333,
  'voice_straw': 0.442667,
  'voice_stomp': 0.312125,
  'voice_win': 0.833542,
  'voice_milestone': 1.351417,
};

// The byte sizes of the six files as delivered, so a test proves the new
// recordings are the ones in the tree and not the ones they replaced.
const Map<String, int> shippedBytes = {
  'voice_jump': 9996,
  'voice_attack': 11970,
  'voice_straw': 8191,
  'voice_stomp': 7250,
  'voice_win': 12723,
  'voice_milestone': 17733,
};

void main() {
  test('the six new clips are in the tree', () {
    for (final e in shippedBytes.entries) {
      final f = File('assets/voice/${e.key}.ogg');
      expect(f.existsSync(), isTrue, reason: '${e.key}.ogg is missing');
      expect(f.lengthSync(), e.value, reason: '${e.key}.ogg is not the new take');
    }
  });

  test('every line is allowed its whole clip, give or take a few ms', () {
    final len = app.GeidiGame.clipLenForTest;
    for (final e in measured.entries) {
      final counted = len[e.key]!;
      final shortfall = e.value - counted;
      print('${e.key} clip ${e.value.toStringAsFixed(3)}s '
          'counted ${counted.toStringAsFixed(2)}s short by '
          '${(shortfall * 1000).toStringAsFixed(1)}ms');
      expect(shortfall, lessThan(0.01),
          reason: '${e.key}: the mixer would free the slot more than 10ms early');
      expect(shortfall, greaterThan(-0.02),
          reason: '${e.key}: the slot is held well past the end of the clip');
    }
  });

  test('the shortest gap still clears the longest clip', () {
    final len = app.GeidiGame.clipLenForTest;
    final gaps = app.GeidiGame.voiceGapForTest;
    final longest = len['voice_milestone']!;
    final shortestGap = gaps.values.reduce((a, b) => a < b ? a : b);
    print('longest clip ${longest}s, shortest gap ${shortestGap}s');
    expect(shortestGap, greaterThan(longest));
    // and no line's own gap is shorter than the line itself
    for (final e in gaps.entries) {
      expect(e.value, greaterThan(len[e.key]!),
          reason: '${e.key}: retrigger gap is shorter than the clip');
    }
  });

  test('a line is not cut off by a lesser one, and a bigger one may cut in', () {
    final gaps = app.GeidiGame.voiceGapForTest;
    final pri = app.GeidiGame.voicePriForTest;
    final len = app.GeidiGame.clipLenForTest;
    final lastAt = <String, double>{'voice_milestone': 0.0};
    final busyUntil = len['voice_milestone']!;

    // half a second in, the milestone line is still talking
    const t = 0.5;
    for (final n in ['voice_jump', 'voice_attack', 'voice_stomp', 'voice_straw']) {
      expect(app.GeidiGame.voiceAllowed(n, t, lastAt, busyUntil, 'voice_milestone'),
          isFalse,
          reason: '$n (priority ${pri[n]}) must not talk over the milestone');
    }
    expect(app.GeidiGame.voiceAllowed('voice_win', t, lastAt, busyUntil, 'voice_milestone'),
        isTrue, reason: 'voice_win outranks it and may cut in');

    // once the milestone's clip is over the slot is free again
    expect(
        app.GeidiGame.voiceAllowed('voice_jump', len['voice_milestone']! + 0.01,
            lastAt, busyUntil, 'voice_milestone'),
        isTrue,
        reason: 'the slot must free at the end of the clip, not later');
    expect(
        app.GeidiGame.voiceAllowed('voice_jump', len['voice_milestone']! - 0.01,
            lastAt, busyUntil, 'voice_milestone'),
        isFalse,
        reason: 'and not before it');

    // the same line twice: refused inside its gap, allowed at it
    final jumpGap = gaps['voice_jump']!;
    final jumpAt = <String, double>{'voice_jump': 0.0};
    expect(app.GeidiGame.voiceAllowed('voice_jump', jumpGap - 0.01, jumpAt, 0.0, ''),
        isFalse);
    expect(app.GeidiGame.voiceAllowed('voice_jump', jumpGap, jumpAt, 0.0, ''), isTrue);
  });
}
