import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a code carries straw, characters and finished lands', () async {
    SharedPreferences.setMockInitialValues({});
    await Save.load();
    Save.write(
        straw: 512,
        owned: 1 | (1 << 1) | (1 << 8),
        charIndex: 8,
        done: 7,
        done2: 7,
        done3: 3,
        done4: 0,
        done5: 0,
        music: false);
    await Save.flush();
    final code = Save.code();
    print('SAVE code=$code');
    expect(code.startsWith('SG'), isTrue);
    expect(code.length, 15); // SG + 5 + - + 5 + - + 1

    // wipe everything the way a reinstall would
    SharedPreferences.setMockInitialValues({});
    Save.straw = 0;
    Save.ownedMask = 1;
    Save.charIndex = 0;
    Save.doneMask = 0;
    Save.done2Mask = 0;
    Save.done3Mask = 0;
    Save.done4Mask = 0;
    Save.done5Mask = 0;
    Save.musicOn = true;
    await Save.load();
    expect(Save.straw, 0);

    expect(Save.restore(code), isTrue);
    expect(Save.straw, 512);
    expect(Save.ownedMask, 1 | (1 << 1) | (1 << 8));
    expect(Save.charIndex, 8);
    expect(Save.doneMask, 7);
    expect(Save.done2Mask, 7);
    expect(Save.done3Mask, 3);
    expect(Save.done4Mask, 0);
    expect(Save.musicOn, isFalse);
    // and it went to disk, so the next launch finds it without the code
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('sg.straw'), 512);
  });

  test('a mistyped code is refused instead of wiping the file', () async {
    SharedPreferences.setMockInitialValues({});
    await Save.load();
    Save.write(straw: 300, owned: 1, charIndex: 0);
    await Save.flush();
    final good = Save.code();
    final bad = good.replaceRange(good.length - 1, good.length, '2');
    expect(Save.restore(bad), isFalse);
    expect(Save.restore('nonsense'), isFalse);
    expect(Save.straw, 300);
  });
}
