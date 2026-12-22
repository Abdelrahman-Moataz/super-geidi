import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supergeidi_flame/main.dart' as app;

void main() {
  test('a code that carries finished lands writes them to the file', () async {
    SharedPreferences.setMockInitialValues({});
    await app.Save.load();
    expect(app.Save.restore('SG9Z22Z-ZKZZZ-L'), isTrue);
    await app.Save.flush();
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('sg.straw'), 999);
    expect(p.getInt('sg.owned'), 1023);
    expect(p.getInt('sg.char'), 1);
    expect(p.getInt('sg.done'), 7);
    expect(p.getInt('sg.done2'), 7);
    expect(p.getInt('sg.done3'), 7);
    expect(p.getInt('sg.done4'), 7);
    expect(p.getInt('sg.done5'), 7);
    expect(p.getBool('sg.audio'), isTrue);
  });
}
