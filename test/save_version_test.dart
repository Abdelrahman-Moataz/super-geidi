import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supergeidi_flame/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a file from before the version key is brought forward', () async {
    SharedPreferences.setMockInitialValues({
      'sg.straw': 40,
      'sg.owned': 1,
      'sg.char': 0,
      'sg.done': 0x7,
      // a land 2 mask with bits above the twentieth level set: that is what a
      // broken build could leave behind, and it must not carry bits that mean
      // nothing
      'sg.done2': 0x1FFFFF,
    });
    await Save.load();
    print('SAVE version=${Save.version} done=${Save.doneMask} '
        'done2=${Save.done2Mask} straw=${Save.straw} open=${Save.openCount}');
    expect(Save.version, Save.saveVersion);
    expect(Save.straw, 40);
    expect(Save.doneMask, 0x7);
    // twenty levels to a land, so the mask keeps its first twenty bits and
    // drops what is above them
    expect(Save.done2Mask, 0xFFFFF);
    // seven finished levels out of the field's twenty no longer opens the
    // canal: the land has thirteen more levels before its boss
    expect(Save.canalOpen, isFalse);
  });
}
