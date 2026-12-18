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
      // a land 2 mask with bits above the third level set: that is what an
      // older or broken build could leave behind, and it must not pre-unlock
      // anything in a land that comes later
      'sg.done2': 0xFF,
    });
    await Save.load();
    print('SAVE version=${Save.version} done=${Save.doneMask} '
        'done2=${Save.done2Mask} straw=${Save.straw} open=${Save.openCount}');
    expect(Save.version, Save.saveVersion);
    expect(Save.straw, 40);
    expect(Save.doneMask, 0x7);
    expect(Save.done2Mask, 0x7);
    expect(Save.canalOpen, isTrue);
  });
}
