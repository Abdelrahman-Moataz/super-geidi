import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

// A screen with nothing of the game in it. If this opens on the phone, the
// engine, the packaging and the signing are all fine, and a game that does not
// open is a fault in the game's own startup. If this also closes instantly,
// nothing above the engine is to blame and the Android configuration is.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (d) => debugPrint('DIAG frame error: ${d.exception}');
  runApp(const DiagApp());
}

class DiagApp extends StatelessWidget {
  const DiagApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'فحص جعيدي',
        home: const DiagPage(),
      );
}

class DiagPage extends StatefulWidget {
  const DiagPage({super.key});

  @override
  State<DiagPage> createState() => _DiagPageState();
}

class _DiagPageState extends State<DiagPage> {
  int ticks = 0;
  String write = 'لم يُكتب بعد';
  String where = '';
  Timer? timer;

  @override
  void initState() {
    super.initState();
    // the counter proves the frame loop is alive: a frozen app still shows a
    // screen, a running one shows this number going up
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => ticks++);
    });
    doWrite();
  }

  void doWrite() {
    try {
      final dir = Directory.systemTemp;
      final f = File('${dir.path}/geidi-diag.txt');
      final text = 'ok ${DateTime.now().toIso8601String()}';
      f.writeAsStringSync(text);
      final back = f.readAsStringSync();
      setState(() {
        where = f.path;
        write = back == text ? 'تمت الكتابة والقراءة (${back.length} حرف)' : 'كتب لكن القراءة اختلفت';
      });
      debugPrint('DIAG write ok ${f.path}');
    } catch (e) {
      setState(() => write = 'فشلت الكتابة: $e');
      debugPrint('DIAG write failed: $e');
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = <List<String>>[
      ['النظام', Platform.operatingSystemVersion],
      ['المسار', where.isEmpty ? '-' : where],
      ['الملف', write],
      ['عدّاد الإطارات', '$ticks ثانية'],
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFE8D8B0),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('فحص سوبر جعيدي',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF3A2412))),
                const SizedBox(height: 4),
                const Text('هذا التطبيق لا يحتوي على اللعبة. الغرض منه أن يقول هل يفتح على هذا الجهاز.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF6B4526))),
                const SizedBox(height: 14),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 96,
                          child: Text(r[0],
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF3A2412))),
                        ),
                        Expanded(
                          child: Text(r[1],
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  fontSize: 12, color: Color(0xFF3A2412))),
                        ),
                      ],
                    ),
                  ),
                const Spacer(),
                ElevatedButton(
                  onPressed: doWrite,
                  child: const Text('اكتب الملف تاني'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
