import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supergeidi_flame/main.dart' as app;

// Runs on the VM and on the browser: the browser cuts shifts at 31 bits, which
// silently dropped every land from a code, so this has to pass on both.
void main() {
  test('a full code is the same on the web as in the sandbox', () async {
    SharedPreferences.setMockInitialValues({});
    await app.Save.load();
    expect(app.Save.restore('SG9Z22Z-ZKZZZ-L'), isTrue);
    expect(app.Save.straw, 999);
    expect(app.Save.ownedMask, 1023);
    expect(app.Save.charIndex, 1);
    expect([app.Save.doneMask, app.Save.done2Mask, app.Save.done3Mask, app.Save.done4Mask, app.Save.done5Mask],
        [7, 7, 7, 7, 7]);
    expect(app.Save.musicOn, isTrue);
    expect(app.Save.code(), 'SG9Z22Z-ZKZZZ-L');
  });

  test('the old simple code still reads the same', () async {
    SharedPreferences.setMockInitialValues({});
    await app.Save.load();
    expect(app.Save.restore('SGNH223-2222J-N'), isTrue);
    expect(app.Save.straw, 500);
    expect(app.Save.ownedMask, 1);
    expect(app.Save.code(), 'SGNH223-2222J-N');
  });
}
