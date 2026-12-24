import 'dart:async';
import 'dart:async' as async;
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The startup bisect. Five builds, same package id, same debug key, so each
// one installs over the last. Every build runs the steps up to its own number,
// in the same order and at the same point the game runs them (before runApp),
// and writes a line to the cache dir at each milestone. Whatever build first
// closes is the cause, and the next build installed over it shows the log of
// the run that died.
const int kStep = int.fromEnvironment('STEP', defaultValue: 1);

final ValueNotifier<List<String>> lines = ValueNotifier<List<String>>([]);
File? _log;

String get _logPath {
  try {
    return '${Directory.systemTemp.path}/geidi-boot-step$kStep.txt';
  } catch (_) {
    return '';
  }
}

void note(String s) {
  final stamp = DateTime.now().toIso8601String().substring(11, 19);
  final line = '$stamp $s';
  lines.value = [...lines.value, line];
  try {
    final f = _log;
    if (f != null) {
      f.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
    }
  } catch (_) {}
}

/// The logs of earlier runs, so a build that closed instantly is still read.
List<String> previousLogs() {
  final out = <String>[];
  try {
    final dir = Directory.systemTemp;
    final files = dir.listSync().whereType<File>().where((f) =>
        f.path.split('/').last.startsWith('geidi-boot') &&
        f.path != _logPath).toList();
    for (final f in files) {
      try {
        final t = f.readAsStringSync().trim().split('\n');
        out.add('== ${f.path.split('/').last} (${t.length} سطر)');
        out.addAll(t.length > 10 ? t.sublist(t.length - 10) : t);
      } catch (_) {}
    }
  } catch (_) {}
  return out;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    _log = File(_logPath);
    if (_log!.existsSync()) _log!.deleteSync();
    _log!.writeAsStringSync('', flush: true);
  } catch (_) {}
  note('step $kStep من 5: بدأ التشغيل');

  // ---------------------------------------------------------------- 1 assets
  if (kStep >= 1) {
    try {
      final sfx = await rootBundle.load('assets/sfx/stomp.ogg');
      note('1 الأصوات: ${sfx.lengthInBytes} بايت');
      final font = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
      final loader = FontLoader('Cairo')..addFont(Future.value(font));
      await loader.load();
      note('1 الخط: كايرو ${font.lengthInBytes} بايت');
    } catch (e) {
      note('1 فشل: $e');
    }
  }

  // ----------------------------------------------------------------- 2 prefs
  if (kStep >= 2) {
    try {
      final p = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 5));
      note('2 الحفظ: ${p.getKeys().length} مفتاح، قش=${p.getInt('straw')}');
    } catch (e) {
      note('2 فشل: $e');
    }
  }

  // ----------------------------------------------------------------- 3 audio
  if (kStep >= 3) {
    try {
      final p = AudioPlayer();
      await p.setSource(AssetSource('sfx/stomp.ogg'));
      note('3 الصوت: الملف اتحمّل');
      await p.setVolume(0.0);
      await p.resume();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await p.stop();
      note('3 الصوت: اشتغل ووقف');
    } catch (e) {
      note('3 فشل: $e');
    }
  }

  // ----------------------------------------------------------------- 4 flame
  if (kStep >= 4) {
    try {
      final g = _EmptyGame();
      _game = g;
      note('4 فليم: اللعبة اتعملت');
    } catch (e) {
      note('4 فشل: $e');
    }
  }

  // ---------------------------------------------------------------- 5 screen
  if (kStep >= 5) {
    try {
      await SystemChrome.setPreferredOrientations(
          [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      note('5 الشاشة: أفقي وملء الشاشة');
    } catch (e) {
      note('5 فشل: $e');
    }
  }

  note('خلصت الخطوات، هبني الشاشة');
  runApp(const BisectApp());
}

Game? _game;

class _EmptyGame extends FlameGame with HasCollisionDetection {
  double _t = 0;

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.center;
    add(_Box());
    add(_Box()..position = Vector2(60, 0));
    note('4 فليم: onLoad خلص');
  }

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    if (_t > 1.0 && _t - dt <= 1.0) note('4 فليم: ثانية عدت والكاميرا شغالة');
  }
}

class _Box extends PositionComponent with HasGameReference<FlameGame> {
  _Box() : super(size: Vector2(24, 24), anchor: Anchor.center);

  @override
  void render(Canvas c) {
    c.drawRect(size.toRect(), Paint()..color = const Color(0xFF6FBF63));
  }
}

class BisectApp extends StatelessWidget {
  const BisectApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'فحص جعيدي',
        home: const BisectPage(),
      );
}

class BisectPage extends StatefulWidget {
  const BisectPage({super.key});

  @override
  State<BisectPage> createState() => _BisectPageState();
}

class _BisectPageState extends State<BisectPage> {
  int ticks = 0;
  async.Timer? timer;
  late final List<String> before = previousLogs();

  @override
  void initState() {
    super.initState();
    timer = async.Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => ticks++);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0F14),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('خطوة $kStep من 5',
                        style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 22,
                            color: Color(0xFFFFF3D2),
                            fontWeight: FontWeight.w700)),
                    const SizedBox(width: 14),
                    Text('$ticks ثانية',
                        style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            color: Color(0xFF6FBF63))),
                    const Spacer(),
                    Text(Platform.operatingSystemVersion.split(' ').first,
                        style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            color: Color(0xFF8A7F6B))),
                  ],
                ),
                const SizedBox(height: 6),
                if (kStep >= 4)
                  SizedBox(
                    height: 64,
                    child: Container(
                      decoration: BoxDecoration(
                          color: const Color(0xFF101820),
                          borderRadius: BorderRadius.circular(8)),
                      child: GameWidget(game: _game ?? _EmptyGame()),
                    ),
                  ),
                const SizedBox(height: 6),
                Expanded(
                  child: ValueListenableBuilder<List<String>>(
                    valueListenable: lines,
                    builder: (context, list, _) => ListView(
                      children: [
                        for (final l in list)
                          Text(l,
                              style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12.5,
                                  color: Color(0xFFF4EBD6))),
                        if (before.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          const Text('سجل تشغيل سابق:',
                              style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  color: Color(0xFFFFC24A),
                                  fontWeight: FontWeight.w700)),
                          for (final l in before)
                            Text(l,
                                style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    color: Color(0xFF9C917B))),
                        ],
                      ],
                    ),
                  ),
                ),
                Text(_logPath,
                    style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10,
                        color: Color(0xFF5C5445))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
