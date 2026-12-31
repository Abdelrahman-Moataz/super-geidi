import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'haptics_stub.dart' if (dart.library.js_interop) 'haptics_web.dart' as haptics;
import 'bootlog.dart';
import 'credit_link.dart';
import 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart' as dl;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import 'package:audioplayers/audioplayers.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  // read the previous run's log before anything else, so a run that dies
  // leaves the next one a record of how far it got
  bootInit();
  bootLine('main entered');
  // Startup is not allowed to fail. A save file that will not read, an asset
  // that will not load, a frame that throws: each of those is logged and
  // stepped over, and the game still comes up. A phone that shows nothing at
  // all is worse than a phone that shows the game with a missing sound.
  final trouble = <String>[];
  void note(String where, Object e, [StackTrace? st]) {
    trouble.add('$where: $e');
    bootLine('failed $where: $e');
    // ignore: avoid_print
    print('GEIDI startup $where failed: $e');
    if (st != null) {
      // ignore: avoid_print
      print(st.toString().split('\n').take(6).join('\n'));
    }
  }

  try {
    WidgetsFlutterBinding.ensureInitialized();
    bootLine('binding ok');
  } catch (e, st) {
    note('binding', e, st);
  }
  try {
    FlutterError.onError = (FlutterErrorDetails d) {
      note('frame', d.exception, d.stack);
    };
    ui.PlatformDispatcher.instance.onError = (Object e, StackTrace st) {
      note('platform', e, st);
      return true; // swallowed on purpose: one bad frame is not the app
    };
  } catch (e, st) {
    note('handlers', e, st);
  }
  // an error while building a screen shows a plain card instead of the grey
  // rectangle, so a bad build still tells him the game is there
  ErrorWidget.builder = (details) => _StartupCard(detail: '${details.exception}');

  try {
    await Save.load();
    bootLine('save ok: straw=${Save.straw} char=${Save.charIndex}');
  } catch (e, st) {
    note('save', e, st);
  }
  // A link can carry the whole save, which is what makes it survive a browser
  // with its site data cleared: the code in the address is read before the
  // game builds its first screen.
  try {
    final carried = Uri.base.queryParameters['restore'];
    if (carried != null && carried.isNotEmpty) Save.restore(carried);
  } catch (e, st) {
    note('restore', e, st);
  }
  try {
    runApp(const GeidiApp());
    bootLine('runApp ok');
    // the last line a healthy run writes: if the next start cannot find it,
    // the run that wrote the rest of the file died before it drew anything
    WidgetsBinding.instance.addPostFrameCallback((_) {
      bootLine('first frame');
    });
  } catch (e, st) {
    note('runApp', e, st);
    runApp(const _StartupCard(detail: 'تعذر بدء اللعبة'));
  }
}

/// What a screen that failed to build falls back to: the game's own colours and
/// its name, so a broken frame never reads as a dead app.
class _StartupCard extends StatelessWidget {
  final String detail;
  const _StartupCard({required this.detail});

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          color: const Color(0xFFE8D8B0),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('سوبر جعيدي',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF3A2412))),
              const SizedBox(height: 8),
              const Text('حصلت مشكلة في العرض، اضغط لإعادة المحاولة',
                  style: TextStyle(fontSize: 14, color: Color(0xFF3A2412))),
              const SizedBox(height: 6),
              Text(detail,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 10, color: Color(0xFF6B4526))),
            ],
          ),
        ),
      );
}

// ------------------------------------------------------------- the save file
// The only things that carry between sessions: the straw he has picked up, the
// characters he has bought, the one he last picked, and which levels he has
// finished. Everything else in a run is per-run. A change marks the file dirty
// and it is flushed to disk at the moments a run can end: the flag, the pause
// panel, the shop, and the app going to the background. Writing the whole file
// on every straw made cheap phones stutter mid-run for nothing.
/// A build compiled with --dart-define=UNLOCKED=true opens everything: every
/// level, every character, and enough straw that money never blocks a choice.
/// It is a compile-time constant, so the normal build has no code path that can
/// turn it on, and the save he already has is only read, never written over.
const bool kUnlocked = bool.fromEnvironment('UNLOCKED');

class Save {
  static const String _kStraw = 'sg.straw';
  static const String _kOwned = 'sg.owned';
  static const String _kChar = 'sg.char';
  static const String _kDone = 'sg.done';
  static const String _kMusic = 'sg.audio';
  static const String _kDone2 = 'sg.done2';
  static const String _kDone3 = 'sg.done3';
  static const String _kDone4 = 'sg.done4';
  static const String _kDone5 = 'sg.done5';
  static const String _kVer = 'sg.ver';
  static const String _kTip = 'sg.tip';
  static const String _kDemo = 'sg.demo';

  /// The shape of the file. Bumped whenever a key changes meaning, so an old
  /// phone can be brought forward instead of quietly misread.
  /// 1 - the first file: straw, cast, the one he picked, one finished mask.
  /// 2 - a finished mask per land, and the sound switch. Every land owns its
  ///     own key, so land 3 gets sg.done3 rather than borrowing spare bits in
  ///     an existing mask, which is how a finished land 2 could pre-unlock it.
  static const int saveVersion = 2;
  static int version = 0;
  // one bit per finished level, twenty levels to a land, and nothing above
  // those bits means anything
  static const int _landBits = 0xFFFFF;

  static int straw = 0;
  static int ownedMask = 1; // the first character is always his
  static int charIndex = 0;
  static int doneMask = 0; // one bit per finished level in the field
  static int done2Mask = 0; // one bit per finished level in الترعة
  static int done3Mask = 0; // one bit per finished level in الجرن
  static int done4Mask = 0; // one bit per finished level in النخل
  static int done5Mask = 0; // one bit per finished level in الصحراوي
  static bool musicOn = true; // the sound switch, remembered
  static bool seenTutorial = false; // the gesture card has been shown once
  static bool seenDemo = false; // the demonstration has played once
  static bool loaded = false;
  static bool _dirty = false; // something changed since the last flush
  static SharedPreferences? _p;

  /// How many of this land's levels may be opened: one more than he has
  /// finished. The harness never loads the save, so there it stays wide open.
  static int openCountFor(int land) =>
      _openFrom(land == 0
          ? doneMask
          : (land == 1
              ? done2Mask
              : (land == 2
                  ? done3Mask
                  : (land == 3 ? done4Mask : done5Mask))));

  static int _openFrom(int mask) {
    if (!loaded) return fieldLevelCount;
    var n = 1;
    for (var i = 0; i < fieldLevelCount; i++) {
      if (mask & (1 << i) != 0) n = i + 2;
    }
    return n > fieldLevelCount ? fieldLevelCount : n;
  }

  static int get openCount => openCountFor(0);

  /// الترعة opens once he has finished the three levels of the field
  static bool get canalOpen => !loaded || doneMask & _landBits == _landBits;

  /// الجرن opens once he has finished the three levels of الترعة
  static bool get granOpen => !loaded || done2Mask & _landBits == _landBits;

  /// النخل opens once he has finished the three levels of الجرن
  static bool get nakhlOpen => !loaded || done3Mask & _landBits == _landBits;

  /// الصحراوي opens once he has finished the three levels of النخل
  static bool get sahraOpen => !loaded || done4Mask & _landBits == _landBits;

  static bool _owns(int i) => (ownedMask & (1 << i)) != 0;

  static Future<void> load() async {
    try {
      // never let storage hold up the first frame: if it does not answer in
      // three seconds the game still starts, it just forgets this session
      _p = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 3));
      straw = _p!.getInt(_kStraw) ?? 0;
      ownedMask = _p!.getInt(_kOwned) ?? 1;
      charIndex = _p!.getInt(_kChar) ?? 0;
      doneMask = _p!.getInt(_kDone) ?? 0;
      musicOn = _p!.getBool(_kMusic) ?? true;
      seenTutorial = _p!.getBool(_kTip) ?? false;
      seenDemo = _p!.getBool(_kDemo) ?? false;
      done2Mask = _p!.getInt(_kDone2) ?? 0;
      done3Mask = _p!.getInt(_kDone3) ?? 0;
      done4Mask = _p!.getInt(_kDone4) ?? 0;
      done5Mask = _p!.getInt(_kDone5) ?? 0;
      version = _p!.getInt(_kVer) ?? 1;
      if (straw < 0) straw = 0;
      ownedMask |= 1;
      doneMask &= _landBits;
      done2Mask &= _landBits;
      done3Mask &= _landBits;
      done4Mask &= _landBits;
      done5Mask &= _landBits;
      if (version < saveVersion) {
        // nothing to move yet: version 1 only ever wrote the field mask, and
        // the canal mask it did not write reads as empty, which is correct
        version = saveVersion;
        await _p!.setInt(_kVer, version);
      }
      if (kUnlocked) {
        // the test build: everything finished, everything bought, plenty of
        // straw. It writes nothing back, so his own save is untouched.
        straw = 99999;
        ownedMask = (1 << cast.length) - 1;
        doneMask = _landBits;
        done2Mask = _landBits;
        done3Mask = _landBits;
        done4Mask = _landBits;
        done5Mask = _landBits;
        seenTutorial = true;
        seenDemo = true;
      }
      if (charIndex < 0 || charIndex >= cast.length || !_owns(charIndex)) {
        charIndex = 0;
      }
      loaded = true;
    } catch (_) {
      // no storage on this build: the game still runs, it just forgets
      loaded = false;
    }
  }

  // ---------------------------------------------------- a save that travels
  // Android deletes the app's data with the app, and a browser deletes its
  // localStorage with the site's data, so a reinstall or a cleared browser
  // starts from zero. This is the way back: eleven characters that carry the
  // whole file - straw, the characters he owns, the one he picked, every land's
  // finished mask and the sound switch. It can be kept as a photo, and on the
  // web it also rides in the address as ?restore=...
  static const String _codeAlphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  // Every field is placed with a multiply instead of a shift on purpose: on
  // the web a shift wider than 31 bits is cut off, which is how a code used to
  // arrive with its straw and characters but with every land still locked.
  static const int _p5 = 32;
  static const int _p20 = 1048576;
  static const int _p30 = 1073741824;
  static const int _p34 = 17179869184;
  static const int _p37 = 137438953472;
  static const int _p40 = 1099511627776;
  static const int _p43 = 8796093022208;
  static const int _p46 = 70368744177664;
  static const int _p49 = 562949953421312;

  static String code() {
    var v = straw & 0xFFFFF; // 20 bits of straw, up to 1,048,575
    v += (ownedMask & 0x3FF) * _p20; // 10 characters
    v += (charIndex & 0xF) * _p30; // which one is picked
    v += (doneMask & 7) * _p34;
    v += (done2Mask & 7) * _p37;
    v += (done3Mask & 7) * _p40;
    v += (done4Mask & 7) * _p43;
    v += (done5Mask & 7) * _p46;
    v += (musicOn ? 1 : 0) * _p49;
    final out = <String>[];
    var x = v;
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      final d = x % _p5;
      sum += d;
      out.add(_codeAlphabet[d]);
      x = x ~/ _p5;
    }
    out.add(_codeAlphabet[sum & 31]);
    final t = out.join();
    return 'SG${t.substring(0, 5)}-${t.substring(5, 10)}-${t.substring(10)}';
  }

  /// Reads a code back. Returns false for anything that is not a code this
  /// build wrote, so a mistyped character is refused instead of quietly
  /// wiping his progress.
  static bool restore(String text) {
    var t = text.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
    if (t.startsWith('SG')) t = t.substring(2);
    if (t.length != 11) return false;
    var v = 0;
    var sum = 0;
    var place = 1;
    for (var i = 0; i < 10; i++) {
      final d = _codeAlphabet.indexOf(t[i]);
      if (d < 0) return false;
      sum += d;
      v += d * place;
      place *= _p5;
    }
    if (_codeAlphabet[sum & 31] != t[10]) return false;
    straw = v % _p20;
    ownedMask = ((v ~/ _p20) % 1024) | 1;
    charIndex = (v ~/ _p30) % 16;
    doneMask = (v ~/ _p34) % 8;
    done2Mask = (v ~/ _p37) % 8;
    done3Mask = (v ~/ _p40) % 8;
    done4Mask = (v ~/ _p43) % 8;
    done5Mask = (v ~/ _p46) % 8;
    musicOn = (v ~/ _p49) % 2 == 1;
    if (charIndex < 0 || charIndex >= cast.length || !_owns(charIndex)) {
      charIndex = 0;
    }
    loaded = true;
    _dirty = true;
    flush();
    return true;
  }

  static void write(
      {int? straw,
      int? owned,
      int? charIndex,
      int? done,
      int? done2,
      int? done3,
      int? done4,
      int? done5,
      bool? music}) {
    if (straw != null) Save.straw = straw < 0 ? 0 : straw;
    if (owned != null) Save.ownedMask = owned | 1;
    if (charIndex != null) Save.charIndex = charIndex;
    if (done != null) Save.doneMask = done;
    if (done2 != null) Save.done2Mask = done2;
    if (done3 != null) Save.done3Mask = done3;
    if (done4 != null) Save.done4Mask = done4;
    if (done5 != null) Save.done5Mask = done5;
    if (music != null) Save.musicOn = music;
    _dirty = true;
  }

  /// Puts the dirty file on disk. Called at the flag, when a panel opens, and
  /// when the app leaves the foreground, so a kill from the switcher or a
  /// closed tab still finds everything he earned.
  // Writes are queued one behind the other and the queue is what a caller
  // awaits, so a save that is asked for twice cannot interleave, and a caller
  // that waits really waits for the file instead of for the first three keys.
  static Future<void> _writes = Future<void>.value();

  static Future<void> flush() {
    final p = _p;
    if (p == null) return _writes;
    if (!_dirty) return _writes;
    _dirty = false;
    _writes = _writes.then((_) => _writeAll(p));
    return _writes;
  }

  static Future<void> _writeAll(SharedPreferences p) async {
    try {
      // one key at a time: a write that fails on this browser must not take
      // the keys after it down with it, which is how a restored code arrived
      // with its straw and characters but with every land still locked
      Future<void> put(Future<bool> Function() w) async {
        try {
          await w();
        } catch (_) {
          _dirty = true;
        }
      }

      await put(() => p.setInt(_kStraw, Save.straw));
      await put(() => p.setInt(_kOwned, Save.ownedMask));
      await put(() => p.setInt(_kChar, Save.charIndex));
      await put(() => p.setInt(_kDone, Save.doneMask));
      await put(() => p.setInt(_kDone2, Save.done2Mask));
      await put(() => p.setInt(_kDone3, Save.done3Mask));
      await put(() => p.setInt(_kDone4, Save.done4Mask));
      await put(() => p.setInt(_kDone5, Save.done5Mask));
      await put(() => p.setBool(_kMusic, Save.musicOn));
      await put(() => p.setBool(_kTip, Save.seenTutorial));
      await put(() => p.setBool(_kDemo, Save.seenDemo));
      await put(() => p.setInt(_kVer, saveVersion));
    } catch (_) {
      // a write that failed leaves the values in memory for the next attempt
      _dirty = true;
    }
  }
}

/// The previous run's last lines, on the first screen after a run that died.
class BootLogBanner extends StatefulWidget {
  const BootLogBanner({super.key});

  @override
  State<BootLogBanner> createState() => _BootLogBannerState();
}

class _BootLogBannerState extends State<BootLogBanner> {
  bool hidden = false;

  @override
  Widget build(BuildContext context) {
    if (hidden) return const SizedBox.shrink();
    final lines = bootPrev.length > 8
        ? bootPrev.sublist(bootPrev.length - 8)
        : bootPrev;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: GestureDetector(
        onTap: () => setState(() => hidden = true),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          decoration: BoxDecoration(
            color: const Color(0xF216120C),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFB8543E), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('التشغيل اللي فات وقف قبل ما يرسم: (دوس تخفيه)',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: Color(0xFFFFC24A),
                      fontWeight: FontWeight.w700)),
              for (final l in lines)
                Text(l,
                    style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 9.5,
                        color: Color(0xFFE8DFC8))),
            ],
          ),
        ),
      ),
    );
  }
}

class GeidiApp extends StatelessWidget {
  /// Tests turn this off. The Cairo font finishes loading through a platform
  /// message, and in a fake-async widget test that message can arrive after the
  /// tree is torn down, where Flutter reports the leftover callback as "an
  /// animation is still running". Goldens keep it on, because they need the real
  /// typeface.
  static bool loadFonts = true;

  const GeidiApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'سوبر جعيدي',
        // Landscape is the game. A phone held upright gets a plain screen that
        // says so, drawn over the app rather than in place of it, so the page
        // underneath keeps its state and the moment he turns the phone the game
        // is back where he left it - no reload, no tap, nothing lost.
        builder: (context, child) {
          final size = MediaQuery.of(context).size;
          final portrait = size.height > size.width;
          return Stack(
            children: [
              if (child != null) Positioned.fill(child: child),
              if (portrait) const Positioned.fill(child: RotateGate()),
              // the run before this one died before it drew a frame: show what
              // it managed to write, so a phone that closes on launch still
              // leaves a readable trace instead of nothing at all
              if (bootCrashed && bootPrev.isNotEmpty)
                const Positioned(
                    left: 8, right: 8, top: 6, child: BootLogBanner()),
            ],
          );
        },
        home: (Uri.base.queryParameters['dir'] ?? '') != ''
            ? DirPage(dir: int.tryParse(Uri.base.queryParameters['dir'] ?? '0') ?? 0)
            : (Uri.base.queryParameters['cmp'] ?? '0') == '1'
            ? const ComparePage()
            : (Uri.base.queryParameters['roster'] ?? '0') == '1'
            ? const RosterPage()
            : (Uri.base.queryParameters['probe'] ?? '0') != '0'
                ? ProbePage(
                    layers: int.tryParse(
                            Uri.base.queryParameters['probe'] ?? '1') ??
                        1)
                : (Uri.base.queryParameters['end'] ?? '0') == '1'
                    ? const GamePage(startEnding: true)
                    : GamePage.homeEnabled
                        ? const HomePage()
                        : const GamePage(),
      );
}

// ------------------------------------------------------- turn the phone
// One line, one clear picture, a plain background. No screenshot of text and
// no asset: it is a glyph and a sentence, so it is sharp at any size.
class RotateGate extends StatefulWidget {
  const RotateGate({super.key});

  @override
  State<RotateGate> createState() => _RotateGateState();
}

class _RotateGateState extends State<RotateGate> {
  // the gate sits above the pages, so it loads the game's font itself: without
  // this the one line that matters is drawn in whatever the browser falls back
  // to, which is exactly the "this looks like an error page" problem
  @override
  void initState() {
    super.initState();
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    loader.load().then((_) {
      if (mounted) setState(() {});
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    // This screen is part of the game, not an error page: the same sky, the same
    // cream ink, and a picture of the phone he is holding turning the way the
    // game wants it. It is a still picture - nothing ticks, so a phone that is
    // sitting in the wrong orientation is not burning battery waiting for him.
    return Material(
      color: const Color(0xFF4A9BE0),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3E8FD6), Color(0xFFBFE6F7)],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                      width: 150,
                      height: 120,
                      child: CustomPaint(painter: _TurnPhonePainter())),
                  const SizedBox(height: 16),
                  const Text('لف الموبايل بالعرض',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF3A2412))),
                  const SizedBox(height: 6),
                  const Text('اللعبة مستنياك',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          color: Color(0xFF5A4028))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// A phone standing up, and the turn it needs: a curved arrow over its top
// corner. Drawn, not an image, so it is sharp at any size and costs nothing to
// show. No animation on purpose.
class _TurnPhonePainter extends CustomPainter {
  @override
  void paint(Canvas c, Size size) {
    final body = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(size.width * 0.42, size.height * 0.54),
            width: size.height * 0.40,
            height: size.height * 0.78),
        Radius.circular(size.height * 0.09));
    c.drawRRect(body, Paint()..color = const Color(0xFF241F17));
    final screen = RRect.fromRectAndRadius(
        body.outerRect.deflate(size.height * 0.035),
        Radius.circular(size.height * 0.06));
    c.drawRRect(screen, Paint()..color = const Color(0xFFBFE6F7));
    // a scrap of the game inside the little screen: sky, sun and ground
    c.save();
    c.clipRRect(screen);
    c.drawCircle(
        Offset(screen.outerRect.right - size.height * 0.09,
            screen.outerRect.top + size.height * 0.10),
        size.height * 0.05,
        Paint()..color = const Color(0xFFFFF6D0));
    c.drawRect(
        Rect.fromLTWH(screen.outerRect.left, screen.outerRect.bottom - size.height * 0.13,
            screen.outerRect.width, size.height * 0.13),
        Paint()..color = const Color(0xFF27602A));
    c.restore();

    // the arrow: from the top of the phone, round to the right, pointing over
    final arrow = Paint()
      ..color = const Color(0xFFFFF3D2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.height * 0.055
      ..strokeCap = StrokeCap.round;
    final ctr = body.outerRect.center;
    final r = size.height * 0.44;
    final rect = Rect.fromCircle(center: ctr, radius: r);
    c.drawArc(rect, -2.5, 1.5, false, arrow);
    // the head of the arrow, at the end of the arc
    final tip = Offset(ctr.dx + r * math.cos(-1.0), ctr.dy + r * math.sin(-1.0));
    final head = Path()
      ..moveTo(tip.dx + size.height * 0.02, tip.dy - size.height * 0.06)
      ..lineTo(tip.dx + size.height * 0.09, tip.dy + size.height * 0.01)
      ..lineTo(tip.dx + size.height * 0.005, tip.dy + size.height * 0.055)
      ..close();
    c.drawPath(head, Paint()..color = const Color(0xFFFFF3D2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ------------------------------------------------------- the front door
// Its own page, with no game canvas under it and no ticker running behind the
// buttons: a plain Scaffold, a SafeArea, one Column, and the art in its own box
// above them. The buttons are ordinary widgets in that Column, which is the
// arrangement that actually takes a tap.
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _font = true;
  @override
  void initState() {
    super.initState();
    _loadFont();
  }

  Future<void> _loadFont() async {
    if (!GeidiApp.loadFonts) return;
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    await loader.load();
    if (mounted) setState(() => _font = true);
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    // A phone in landscape with the browser's own bars on it is about 360 px
    // tall, and the front door has five rows to fit there: the title, the
    // tagline, the art, three buttons and the credit. Everything below is
    // measured from that height rather than from the width alone, so a short
    // screen shrinks the rows instead of stacking them on top of each other.
    final mq = MediaQuery.of(context);
    final w = mq.size.width;
    final h = mq.size.height;
    final short = h < 480;
    // Everything here is sized from the HEIGHT as well as the width. A phone in
    // landscape with the browser's bars on it is about 360 px tall, and a
    // browser in desktop mode can be shorter still; sized from the width alone
    // the title and the three rows ate the screen and squeezed the art into a
    // strip. The art now always keeps at least a quarter of the height.
    final k = (h / 430).clamp(0.62, 1.15);
    final titleSize =
        math.min(w * 0.105, h * 0.15).clamp(18.0, short ? 34.0 : 52.0);
    final btnH = (short ? 40.0 : 58.0) * k;
    final smallH = (short ? 34.0 : 46.0) * k;
    final tight = h < 360; // no room for the download row as well
    final noTag = h < 300; // an extremely short window keeps only what matters
    final noCredit = h < 250;
    return Scaffold(
      backgroundColor: const Color(0xFF14200F),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(height: 6 * k),
              if (kUnlocked)
                Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7A2F1E),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: const Color(0xFFFFC24A)),
                  ),
                  child: Text('نسخة تجريبية مفتوحة — كل حاجة متاحة',
                      style: TextStyle(
                          fontFamily: _font ? 'Cairo' : null,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFFFE9B0))),
                ),
              Text('سوبر جعيدي',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontFamily: _font ? 'Cairo' : null,
                      fontSize: titleSize,
                      height: 1.55,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFFFFF3D2),
                      shadows: const [
                        Shadow(color: Color(0xFF3B2412), offset: Offset(0, 3)),
                        Shadow(
                            color: Color(0x55240F05),
                            offset: Offset(0, 7),
                            blurRadius: 14),
                      ])),
              // the title's drop shadow falls about 20 px below its own box, so
              // the tagline gets a gap to sit in: without it the shadow lands
              // on the words and eats the top of the line
              SizedBox(height: (short ? 8 : 6) * k),
              // the tagline sits on the sky, not in a pill: a dark chip under a
              // big title reads as a speck at desktop width and worse on a
              // 390 px phone, and this is the first screen he sees
              if (!noTag) Padding(
                padding: EdgeInsets.only(bottom: (short ? 2 : 4) * k),
                child: Text('مغامرة في أرض الصعيد',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: _font ? 'Cairo' : null,
                        fontSize: (w * 0.045).clamp(12.0, short ? 16.0 : 24.0),
                        height: 1.25,
                        letterSpacing: 0.4,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFFFE7A8),
                        shadows: const [
                          Shadow(
                              color: Color(0xAA0C1408),
                              offset: Offset(0, 2),
                              blurRadius: 6),
                        ])),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (ctx, box) => ClipRect(
                    child: CustomPaint(
                      size: Size(box.maxWidth, box.maxHeight),
                      // the one he picked, not جعيدي every time: this is the
                      // screen he sees right after the shop, and it was the
                      // reason a new character seemed not to take
                      painter: _HomePainter(
                          t: 2.4,
                          spec: cast[Save.charIndex],
                          groundY: box.maxHeight * 0.84),
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                // The rows below the art hold two 48 dp targets now, so they
                // are allowed a little more of a short screen; the art still
                // keeps its share, and a window too short even for this scrolls
                // instead of pushing a row off the bottom.
                constraints:
                    BoxConstraints(maxHeight: h * (short ? 0.66 : 0.52)),
                child: SingleChildScrollView(
                    child: Padding(
                padding: EdgeInsets.fromLTRB(20, 2 * k, 20, 8 * k),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    geidiButton('ابدأ اللعبة',
                        primary: true,
                        height: btnH,
                        textSize: (short ? 20.0 : 24.0) * k,
                        onTap: () => _open(const GamePage(fromHome: true))),
                    SizedBox(height: (short ? 6 : 8) * k),
                    Row(
                      children: [
                        Expanded(
                          child: geidiButton('الدكان',
                              height: smallH,
                              textSize: (short ? 16.0 : 18.0) * k,
                              onTap: () => _open(const GamePage(
                                  startShop: true, fromHome: true))),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: geidiButton('المراحل',
                              height: smallH,
                              textSize: (short ? 16.0 : 18.0) * k,
                              onTap: () => _open(const GamePage(
                                  startSelect: true, fromHome: true))),
                        ),
                      ],
                    ),
                    // On the web the game also lives on a phone: one button
                    // here, pointing at the fixed download, so there is only
                    // ever one page to remember.
                    // the demonstration can be watched again whenever he likes.
                    // The words keep their size; the row is a full 48 dp tall so
                    // a thumb can land on it, and it takes the gap that used to
                    // sit above it.
                    SizedBox(
                      key: const Key('demoLink'),
                      height: math.max(48.0, 48 * k),
                      child: TextButton(
                        onPressed: () =>
                            _open(const GamePage(fromHome: true, startDemo: true)),
                        style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(48, 48),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: const Color(0xFFFFE7A8)),
                        child: Text('شوف إزاي تلعب',
                            style: TextStyle(
                                fontFamily: _font ? 'Cairo' : null,
                                fontSize: (short ? 12.0 : 14.0) * k,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline,
                                decorationColor: const Color(0x66FFF3D2),
                                color: const Color(0xCCFFE7A8))),
                      ),
                    ),
                    if (kIsWeb && !tight) ...[
                      SizedBox(height: (short ? 4 : 6) * k),
                      SizedBox(
                        height: 30 * k,
                        child: geidiButton('نزّل للأندرويد',
                            height: 30 * k,
                            textSize: (short ? 14.0 : 15.0) * k,
                            onTap: dl.openApk),
                      ),
                    ],
                    if (!noCredit) SizedBox(
                      key: const Key('brandCredit'),
                      height: math.max(48.0, 48 * k),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: openBrand,
                        child: Center(
                            child: Text('Made by LookersHub',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontFamily: _font ? 'Cairo' : null,
                                fontSize: (short ? 10.0 : 12.0) * k,
                                letterSpacing: 0.6,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                                decorationColor: const Color(0x66FFF3D2),
                                color: const Color(0x99FFF3D2)))),
                      ),
                    ),
                  ],
                ),
                ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GamePage extends StatefulWidget {
  /// the front door is on by default; tests switch it off to frame the level
  static bool homeEnabled = true;
  /// pushed from the home page, so رجوع goes back to it instead of closing a panel
  final bool fromHome;
  final bool startShop;
  final int startLevelIndex;
  final int startLand;
  final bool startSelect;
  final bool startEnding;
  final bool startDemo;
  const GamePage(
      {super.key,
      this.fromHome = false,
      this.startShop = false,
      this.startSelect = false,
      this.startEnding = false,
      this.startDemo = false,
      this.startLevelIndex = 0,
      this.startLand = 0});
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with WidgetsBindingObserver {
  late final GeidiGame game;
  final Map<int, Offset> _pointers = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    game = GeidiGame()
      ..levelIndex = widget.startLevelIndex
      ..land = widget.startLand
      ..demoRequested = widget.startDemo;
    final q = Uri.base.queryParameters;
    _selectOpen = q['sel'] == '1' || widget.startSelect;
    _selectLand = widget.startLand;
    _shopOpen = q['shop'] == '1' || widget.startShop;
    _endingOpen = q['end'] == '1' || widget.startEnding;
    // the game tells the page when the last level of the last land is done
    game.onEnded = () {
      if (!mounted) return;
      game.paused = true;
      game.stopMusic();
      setState(() => _endingOpen = true);
    };
    game.onReady = () {
      if (!mounted) return;
      // he already tapped ابدأ اللعبة to get here, so the sounds can start
      // loading now instead of waiting for a second tap inside the level
      if (widget.fromHome) game.wakeAudio();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    };
    _loadFont();
  }

  // A phone that leaves the foreground may never come back, so the file goes to
  // disk now; and the level stops with it, because a game that keeps stepping
  // while hidden comes back with a frame worth several seconds in it.
  // rotating is not a teardown: the game keeps its level, its straw and its
  // hearts, and only the paused flag changes
  @override
  void didChangeMetrics() {
    final size = MediaQuery.of(context).size;
    final portrait = size.height > size.width;
    if (portrait == _portrait) return;
    _portrait = portrait;
    if (portrait) {
      game.paused = true;
      game.stopAllAudio();
      game.pauseMusic();
      Save.flush();
    } else if (!_selectOpen && !_shopOpen && !_pauseOpen) {
      game.paused = false;
      game.resumeMusic();
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      game.paused =
        _selectOpen ||
        _shopOpen ||
        _pauseOpen ||
        _endingOpen ||
        _saveOpen ||
        _portrait;
      if (!game.paused) game.resumeMusic();
      return;
    }
    Save.flush();
    game.paused = true;
    game.stopAllAudio();
    game.pauseMusic();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Save.flush();
    // leaving the level must not leave its music playing over the home screen
    game.stopAllAudio();
    game.stopMusic();
    game.disposeAudio();
    super.dispose();
  }

  /// Android back never drops a level mid-run. It closes whatever panel is open,
  /// or opens the pause panel, which is where leaving lives.
  void _backPressed() {
    if (_shopOpen && widget.fromHome) {
      game.stopAllAudio();
      game.stopMusic();
      Navigator.of(context).pop();
      return;
    }
    if (_shopOpen) {
      setState(() => _shopOpen = false);
      game.resumeMusic();
      return;
    }
    if (_selectOpen) {
      setState(() => _selectOpen = false);
      game.resumeMusic();
      return;
    }
    if (_pauseOpen) {
      setState(() => _pauseOpen = false);
      game.resumeMusic();
      return;
    }
    game.stopAllAudio();
    game.pauseMusic();
    Save.flush();
    setState(() => _pauseOpen = true);
  }

  Future<void> _loadFont() async {
    if (!GeidiApp.loadFonts) return;
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    await loader.load();
  }

  void _down(PointerDownEvent e) {
    game.wakeAudio();
    _pointers[e.pointer] = e.localPosition;
    game.onPointer(_pointers, true);
  }

  void _move(PointerMoveEvent e) {
    // a mouse hovering over the controls is not a thumb on them
    if (e.buttons == 0) return;
    _pointers[e.pointer] = e.localPosition;
    game.onPointer(_pointers, false);
  }

  void _up(PointerEvent e) {
    game.wakeAudio();
    _pointers.remove(e.pointer);
    game.onPointer(_pointers, false);
  }

  bool _selectOpen = false;
  // the phone is upright: the rotate screen is over the game, so the level
  // stops underneath it instead of running on behind a covered screen
  bool _portrait = false;
  int _selectLand = 0;
  bool _shopOpen = false;
  bool _pauseOpen = false;
  bool _endingOpen = false;
  bool _saveOpen = false;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context).size;
    // the notch and the gesture bar belong to the phone, not to the game: the
    // tray and the HUD keep clear of them, and the margins are handed to the
    // game so the drawn controls and the canvas agree
    final pad = MediaQuery.paddingOf(context);
    game.insetTop = pad.top;
    // Use viewPadding for the bottom navigation region. Scaffold can consume
    // MediaQuery.padding before it reaches this page, but viewPadding keeps
    // the physical system-bar inset available for overlays such as the pause
    // panel and for the game canvas.
    game.insetBottom = MediaQuery.viewPaddingOf(context).bottom;
    _portrait = mq.height > mq.width;
    game.paused =
        _selectOpen ||
        _shopOpen ||
        _pauseOpen ||
        _endingOpen ||
        _saveOpen ||
        _portrait;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _backPressed();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0F14),
        body: Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _up,
                child: GameWidget(game: game),
              ),
            ),
            if (!_selectOpen && !_shopOpen && !_pauseOpen)
              // the 48 dp target is 4 px bigger than the 44 dp button it holds,
              // so it is placed 2 px out on each side: the bars sit exactly
              // where they always did, and only the finger gets more room
              Positioned(
                  top: 8 + game.insetTop, left: 10, child: _pauseButton()),
            if (_selectOpen) _levelSelect(),
            if (_shopOpen) _shop(),
            if (_pauseOpen) _pause(),
            if (_endingOpen) _ending(),
            if (_saveOpen) _save(),
          ],
        ),
      ),
    );
  }

  // one small control inside the level: two bars, opens the pause panel. The
  // bars are drawn at 44 dp, the size he picked, and the finger gets 48: the
  // box around them is the target, so nothing about the look changes.
  Widget _pauseButton() => SizedBox(
        key: const Key('pauseButton'),
        width: 48,
        height: 48,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _openPause,
          child: Center(
            child: SizedBox(
              width: 44,
              height: 44,
              child: ElevatedButton(
                onPressed: _openPause,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xCC1E1B16),
                  foregroundColor: const Color(0xFFFFF3D2),
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                        width: 5,
                        height: 18,
                        decoration: BoxDecoration(
                            color: const Color(0xFFFFF3D2),
                            borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 5),
                    Container(
                        width: 5,
                        height: 18,
                        decoration: BoxDecoration(
                            color: const Color(0xFFFFF3D2),
                            borderRadius: BorderRadius.circular(2))),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  void _openPause() {
    game.stopAllAudio();
    game.pauseMusic();
    Save.flush();
    setState(() => _pauseOpen = true);
  }

  // The save that travels: eleven characters carrying straw, characters and
  // finished levels. A phone deletes its app data with the app and a browser
  // deletes localStorage with its site data, so this is the only thing that
  // gets his progress back after a reinstall or a cleared browser.
  Widget _save() {
    final controller = TextEditingController();
    var note = '';
    return Positioned.fill(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          color: const Color(0xFF0B0F14),
          child: StatefulBuilder(
            builder: (ctx, setPanel) => SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('الحفظ',
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 26,
                              color: Colors.white,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      const Text(
                          'الكود ده فيه القش، والشخصيات اللي معاك، والمراحل اللي خلصتها. '
                          'صوّره أو انسخه. لو مسحت اللعبة أو نزّلتها من جديد، حطّه هنا وترجع زي ما هي.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              height: 1.6,
                              color: Color(0xCCFFE7A8))),
                      const SizedBox(height: 10),
                      SelectableText(Save.code(),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              fontSize: 22,
                              letterSpacing: 1.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFF4FFE9))),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                              width: 150,
                              child: geidiButton('انسخ الكود', primary: true,
                                  onTap: () {
                                Clipboard.setData(
                                    ClipboardData(text: Save.code()));
                                setPanel(() => note = 'اتنسخ');
                              })),
                          const SizedBox(width: 10),
                          SizedBox(
                              width: 150,
                              child: geidiButton('رجوع', onTap: () {
                                setState(() => _saveOpen = false);
                                game.resumeMusic();
                              })),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text('عندك كود قديم؟ حطّه هنا',
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              color: Color(0xCCFFE7A8))),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: 330,
                        child: TextField(
                          controller: controller,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 18,
                              letterSpacing: 1.2,
                              color: Colors.white),
                          decoration: const InputDecoration(
                            hintText: 'SGxxxxx-xxxxx-x',
                            hintStyle: TextStyle(color: Color(0x66FFFFFF)),
                            filled: true,
                            fillColor: Color(0xFF1A1712),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: 200,
                        child: geidiButton('استرجع', onTap: () {
                          final ok = Save.restore(controller.text);
                          setPanel(() => note =
                              ok ? 'رجعت زي ما كانت' : 'الكود مش مظبوط');
                          if (ok) {
                            game.straw = Save.straw;
                            game.ownedMask = Save.ownedMask;
                            game.charIndex = Save.charIndex;
                          }
                        }),
                      ),
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(note,
                            style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14,
                                color: Color(0xFFF4FFE9))),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // The end of the story. Reached by clearing the last level of the last land,
  // or directly with ?end=1 so it can be looked at without playing the whole
  // game first.
  Widget _ending() => _EndingScene(
        onRestart: () {
          game.ended = false;
          game.land = 0;
          game.levelIndex = 0;
          game.startLevel(0);
          game.resumeMusic();
          setState(() => _endingOpen = false);
        },
        onSelect: () {
          game.ended = false;
          setState(() {
            _endingOpen = false;
            _selectOpen = true;
            _selectLand = 0;
          });
        },
        onHome: () {
          game.stopAllAudio();
          game.stopMusic();
          if (Navigator.of(context).canPop()) Navigator.of(context).pop();
        },
      );

  // The panel a level opens. It is measured against the height it is given
  // instead of being a fixed stack: five buttons and a heading need about 350
  // px, and a phone on its side (a Pixel 7 gives 411, less once the phone's own
  // bars take theirs) or a browser window can give less than that. The rows
  // tighten first, every button keeps a 48 dp finger, and a window still too
  // short scrolls rather than cutting the last row off.
  Widget _pause() => Positioned.fill(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            // fully opaque: a translucent scrim let the level label bleed
            // through and land inside the panel's own Arabic heading
            color: const Color(0xFF0B0F14),
            child: SafeArea(
              bottom: false,
              child: Padding(
                // Scaffold may hand the overlay a MediaQuery with bottom
                // padding already removed. Use the inset captured by GamePage
                // so the scroll viewport always ends above system navigation.
                padding: EdgeInsets.only(bottom: game.insetBottom),
                child: LayoutBuilder(builder: (ctx, box) {
                // three sizes, picked by the height the panel is handed: the
                // roomy one, the one a phone on its side needs (a Pixel 7
                // gives 412), and the one a small phone or a short browser
                // window needs. The buttons never go under 48.
                final h = box.maxHeight;
                final tight = h < 470;
                final tiny = h < 350;
                final gap = tiny ? 4.0 : (tight ? 6.0 : 10.0);
                final btnH = tight ? 48.0 : 50.0;
                final primaryH = tiny ? 48.0 : (tight ? 52.0 : 62.0);
                final titleSize = tiny ? 19.0 : (tight ? 24.0 : 30.0);
                final levelSize = tiny ? 12.0 : (tight ? 15.0 : 18.0);
                return Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                        horizontal: 20, vertical: tight ? 2 : 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('وقفة',
                            style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: titleSize,
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
                        SizedBox(height: tight ? 2 : 6),
                        Text('مرحلة ${game.levelIndex + 1}',
                            style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: levelSize,
                                color: const Color(0xFFFFE7A8))),
                        SizedBox(height: tiny ? 6 : (tight ? 10 : 22)),
                        SizedBox(
                            width: 240,
                            child: geidiButton('كمّل',
                                primary: true,
                                height: primaryH,
                                textSize: tiny ? 18 : (tight ? 20 : null),
                                onTap: () {
                              setState(() => _pauseOpen = false);
                              game.resumeMusic();
                            })),
                        SizedBox(height: gap),
                        SizedBox(
                            width: 240,
                            child: geidiButton('من الأول',
                                height: btnH,
                                textSize: tiny ? 15 : (tight ? 16 : null),
                                onTap: () {
                              game.startLevel(game.levelIndex);
                              setState(() => _pauseOpen = false);
                              game.resumeMusic();
                            })),
                        SizedBox(height: gap),
                        SizedBox(
                            width: 240,
                            child: geidiButton('الرئيسية',
                                height: btnH,
                                textSize: tiny ? 15 : (tight ? 16 : null),
                                onTap: () {
                              game.stopAllAudio();
                              game.stopMusic();
                              if (Navigator.of(context).canPop()) {
                                Navigator.of(context).pop();
                              }
                            })),
                        SizedBox(height: gap),
                        SizedBox(
                            width: 240,
                            child: geidiButton('الحفظ',
                                height: btnH,
                                textSize: tiny ? 15 : (tight ? 16 : null),
                                onTap: () {
                              Save.flush();
                              setState(() => _saveOpen = true);
                            })),
                        SizedBox(height: gap),
                        SizedBox(
                            width: 240,
                            child: geidiButton(
                                Save.musicOn ? 'الصوت شغال' : 'الصوت مقفول',
                                height: btnH,
                                textSize: tiny ? 15 : (tight ? 16 : null), onTap: () {
                              game.setSound(!Save.musicOn);
                              setState(() {});
                            })),
                      ],
                    ),
                  ),
                );
              }),
              ),
            ),
          ),
        ),
      );

  Widget _roundButton(String label, VoidCallback onTap) => ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xCC1E1B16),
          foregroundColor: const Color(0xFFFFF3D2),
          elevation: 0,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Text(label,
            style: const TextStyle(
                fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w700)),
      );

  Widget _shop() => Positioned.fill(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            color: const Color(0xFF0B0F14),
            padding: EdgeInsets.fromLTRB(18, shopCardStyle == 1 ? 12 : 28, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('الدكان',
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 26,
                              color: Colors.white,
                              fontWeight: FontWeight.w700)),
                    ),
                    if (shopCardStyle == 1) ...[
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1B16),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF3A3227)),
                        ),
                        child: Text('قش ${game.straw}',
                            style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 18,
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 10),
                    ],
                    _roundButton('رجوع', () {
                      if (widget.fromHome) {
                        Navigator.of(context).pop();
                      } else {
                        setState(() => _shopOpen = false);
                      }
                    }),
                  ],
                ),
                SizedBox(height: shopCardStyle == 1 ? 10 : 14),
                if (shopCardStyle != 1)
                  Row(
                    children: [
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1B16),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF3A3227)),
                        ),
                        child: Text('قش ${game.straw}',
                            style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 20,
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text('بتجمع القش وانت ماشي، والأسعار بتزيد من فوق لتحت',
                            style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14,
                                color: Color(0xFF8A7F6B))),
                      ),
                    ],
                  ),
                if (shopCardStyle != 1) const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (var i = 0; i < cast.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          _shopCard(i),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  /// What he holds, in one word, so the card says what the character does
  /// rather than only what he looks like. The three throwers say what they
  /// throw, because that is their whole mechanic.
  static String weaponName(int kind) {
    switch (kind) {
      case 0:
        return 'فأس';
      case 1:
        return 'نبوت';
      case 2:
        return 'شطبة';
      case 3:
        return 'مطرقة';
      case 4:
        return 'عصاية';
      case 5:
        return 'هراوة';
      case 6:
        return 'دبوس';
      case 7:
        return 'عصاية بكرة';
      case 8:
        return 'عصاية شوكة';
      case 9:
        return 'شطبة عريضة';
      case 10:
        return 'بيرمي البطيخة';
      case 11:
        return 'بيرمي القلة';
      default:
        return 'بيرمي السطل';
    }
  }

  // The card is the character first: he is the biggest thing on it, the name
  // sits right under him, and the price and what he holds read as one quiet
  // line underneath. The old card put a badge on top of the art and squeezed
  // him into a 106 px box beside three lines of text.
  Widget _shopCard(int i) {
    if (shopCardStyle == 1) return cardCollectible(i);
    if (shopCardStyle == 2) return cardPlayer(i);
    final spec = cast[i];
    final selected = game.charIndex == i;
    final owned = game.owns(i);
    final afford = game.straw >= spec.price;
    final buyable = !owned && afford;
    final priceText = selected
        ? 'مختار'
        : owned
            ? 'معاك'
            : '${spec.price} قش';
    final priceInk = selected
        ? const Color(0xFF9FE39A)
        : owned
            ? const Color(0xFF9FC49A)
            : afford
                ? const Color(0xFFFFE7A8)
                : const Color(0xFF6E6553);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        game.buy(i);
        setState(() {});
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1C2A1A) : const Color(0xFF1A1712),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected
                  ? const Color(0xFF5E9A56)
                  : buyable
                      ? const Color(0xFF6A5326)
                      : const Color(0xFF2A241B),
              width: selected ? 2 : 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 168,
              width: double.infinity,
              child: CustomPaint(painter: CharThumb(spec: spec, big: true)),
            ),
            const SizedBox(height: 6),
            Text(spec.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 20,
                    color: owned ? const Color(0xFFFFF3D2) : const Color(0xFFE8DFC9),
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(spec.trait,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: 'Cairo', fontSize: 12.5, color: Color(0xFF8A7F6B))),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(priceText,
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        color: priceInk,
                        fontWeight: FontWeight.w700)),
                const SizedBox(width: 10),
                Container(
                  width: 1,
                  height: 14,
                  color: const Color(0xFF3A3226),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(weaponName(spec.weapon),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          color: Color(0xFFC8BC9E))),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Two card shapes, both as a card rather than a list row, so the shelf
  /// reads as something to collect. Neither is shipped until he picks one.
  static Color _tierInk(int price) => price >= 400
      ? const Color(0xFFE0B24A)
      : price >= 130
          ? const Color(0xFFC8CDD6)
          : const Color(0xFFB08050);

  Widget cardCollectible(int i) {
    final spec = cast[i];
    final selected = game.charIndex == i;
    final owned = game.owns(i);
    final afford = game.straw >= spec.price;
    final ink = _tierInk(spec.price);
    final thr = spec.thrower;
    return GestureDetector(
      onTap: () {
        game.buy(i);
        setState(() {});
      },
      child: Container(
        width: 260,
        height: 282,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: selected ? const Color(0xFF6FBF63) : ink,
              width: selected ? 3 : 2),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF23201A), Color(0xFF14110D)],
          ),
        ),
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // the portrait: he is the biggest thing on the card
            SizedBox(
              height: 168,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: RadialGradient(
                    center: const Alignment(0, 0.30),
                    radius: 0.95,
                    colors: [ink.withValues(alpha: 0.32), const Color(0xFF0E0C09)],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                          painter: CharThumb(spec: spec, big: true, lift: 30)),
                    ),
                    if (selected)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                              color: const Color(0xFF3E6B3A),
                              borderRadius: BorderRadius.circular(8)),
                          child: const Text('مختار',
                              style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ),
                    // the name banner, the loudest text on the card
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xE60B0A08),
                          borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(13)),
                          border: Border(top: BorderSide(color: ink, width: 1.5)),
                        ),
                        child: Text(spec.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 19,
                                height: 1.15,
                                color: Color(0xFFFFF3D2),
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            // his edge in play, in full words: the card teaches the choice
            Container(
              width: double.infinity,
              height: 56,
              padding: const EdgeInsets.fromLTRB(8, 3, 8, 3),
              decoration: BoxDecoration(
                color: const Color(0xFF1B1710),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF322A1D)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ميزته في اللعب',
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10,
                          height: 1.1,
                          color: ink.withValues(alpha: 0.95),
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Expanded(
                    child: Text(spec.trait,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            height: 1.15,
                            color: Color(0xFFF4EBD6),
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            // what he fights with: its own mark, its name, one plain line on
            // whether it stays in his hand or leaves it, and the price
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color(0xFF241E15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF3A3020)),
                  ),
                  child: CustomPaint(
                    painter: WeaponMark(kind: spec.weapon, edge: ink),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(weaponName(spec.weapon),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13.5,
                              height: 1.1,
                              color: Color(0xFFFFF3D2),
                              fontWeight: FontWeight.w700)),
                      Text(thr ? 'بيرميها وترجع لوحدها بعد ٣ ثواني' : 'في إيده على طول',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              height: 1.2,
                              color: Color(0xFF9C917B),
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                _chip(owned ? 'معاك' : '${spec.price} قش',
                    owned
                        ? const Color(0xFF2F6B34)
                        : (afford ? const Color(0xFF4A3A1C) : const Color(0xFF26221B)),
                    owned
                        ? const Color(0xFFB8E0B2)
                        : (afford ? const Color(0xFFFFE7A8) : const Color(0xFF6E6553))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, Color bg, Color ink) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
        child: Text(text,
            style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: ink,
                fontWeight: FontWeight.w700)),
      );

  Widget cardPlayer(int i) {
    final spec = cast[i];
    final selected = game.charIndex == i;
    final owned = game.owns(i);
    final afford = game.straw >= spec.price;
    final ink = _tierInk(spec.price);
    return GestureDetector(
      onTap: () {
        game.buy(i);
        setState(() {});
      },
      child: Container(
        width: 330,
        height: 168,
        decoration: BoxDecoration(
          color: const Color(0xFF171410),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? const Color(0xFF6FBF63) : const Color(0xFF2E2820), width: selected ? 3 : 1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Row(
            children: [
              // the art half, with a hard edge against the text half
              SizedBox(
                width: 124,
                height: double.infinity,
                child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, 0.3),
                    radius: 0.9,
                    colors: [ink.withValues(alpha: 0.35), const Color(0xFF0E0C09)],
                  ),
                  border: Border(right: BorderSide(color: ink, width: 3)),
                ),
                child: CustomPaint(painter: CharThumb(spec: spec, big: true)),
              )),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(spec.name,
                                style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 18,
                                    color: Color(0xFFFFF3D2),
                                    fontWeight: FontWeight.w700)),
                          ),
                          if (selected)
                            const Text('مختار',
                                style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    color: Color(0xFF9FE39A),
                                    fontWeight: FontWeight.w700)),
                        ],
                      ),
                      Text(spec.trait,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              color: Color(0xFF8A7F6B))),
                      const Spacer(),
                      Row(
                        children: [
                          Text(weaponName(spec.weapon),
                              style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12.5,
                                  color: Color(0xFFC8BC9E))),
                          const Spacer(),
                          _chip(owned ? 'معاك' : '${spec.price} قش',
                              owned ? const Color(0xFF2F6B34) : (afford ? const Color(0xFF4A3A1C) : const Color(0xFF26221B)),
                              owned ? const Color(0xFFB8E0B2) : (afford ? const Color(0xFFFFE7A8) : const Color(0xFF6E6553))),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _levelSelect() {
    final land = landNames[_selectLand];
    return Positioned.fill(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          color: const Color(0xFF0B0F14),
          child: LayoutBuilder(builder: (ctx, box) {
            // The same page on a phone held sideways is about 360 px tall, so
            // the header tightens up and the whole thing scrolls: nothing is
            // allowed to hang off the bottom or out of the side.
            final short = box.maxHeight < 480;
            final pad = short ? 12.0 : 18.0;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(pad, short ? 8 : 24, pad, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('اختار المرحلة',
                            style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: short ? 20 : 26,
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
                      ),
                      _roundButton('رجوع', () {
                        if (widget.fromHome) {
                          Navigator.of(context).pop();
                        } else {
                          setState(() => _selectOpen = false);
                        }
                      }),
                    ],
                  ),
                  SizedBox(height: short ? 8 : 18),
                  Text(land,
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: short ? 16 : 20,
                          color: const Color(0xFFFFE7A8))),
                  SizedBox(height: short ? 6 : 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      for (var i = 0; i < fieldLevelCount; i++)
                        _levelCard('${i + 1}', i < Save.openCountFor(_selectLand),
                            () {
                          game.stopAllAudio();
                          Navigator.of(context).pushReplacement(MaterialPageRoute(
                              builder: (_) => GamePage(
                                  startLevelIndex: i, startLand: _selectLand)));
                        }, size: short ? 66 : 86),
                    ],
                  ),
                  SizedBox(height: short ? 14 : 26),
                  Text('الأراضي التانية',
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: short ? 16 : 20,
                          color: const Color(0xFFFFE7A8))),
                  SizedBox(height: short ? 6 : 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      _landCard(landNames[0],
                          open: true,
                          onTap: () => setState(() => _selectLand = 0)),
                      _landCard(landNames[1],
                          open: Save.canalOpen,
                          onTap: Save.canalOpen
                              ? () => setState(() => _selectLand = 1)
                              : null),
                      _landCard('الجرن',
                          open: Save.granOpen,
                          onTap: Save.granOpen
                              ? () => setState(() => _selectLand = 2)
                              : null),
                      _landCard('النخل',
                          open: Save.nakhlOpen,
                          onTap: Save.nakhlOpen
                              ? () => setState(() => _selectLand = 3)
                              : null),
                      _landCard('الصحراوي',
                          open: Save.sahraOpen,
                          onTap: Save.sahraOpen
                              ? () => setState(() => _selectLand = 4)
                              : null),
                    ],
                  ),
                  SizedBox(height: short ? 14 : 22),
                  Text('اللى جوه الصناديق',
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: short ? 16 : 20,
                          color: const Color(0xFFFFE7A8))),
                  SizedBox(height: short ? 6 : 10),
                  for (var k = 0; k < 4; k++) _powerRow(k),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }

  // one card, one index: the tap opens a page that starts on that level, so
  // the level cannot be lost between the tap and the first frame
  Widget _levelButton(int i) => Padding(
        padding: const EdgeInsets.only(left: 10),
        child: _levelCard('${i + 1}', i < Save.openCountFor(_selectLand), () {
          game.stopAllAudio();
          Navigator.of(context).pushReplacement(MaterialPageRoute(
              builder: (_) => GamePage(
                  startLevelIndex: i, startLand: _selectLand)));
        }),
      );

  Widget _levelCard(String label, bool open, VoidCallback onTap,
          {double size = 86}) =>
      SizedBox(
        width: size,
        height: size,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open ? onTap : null,
          child: Container(
            decoration: BoxDecoration(
              color: open ? const Color(0xFF2F6B34) : const Color(0xFF2A251C),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Center(
              child: Text(label,
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: size > 70 ? 30 : 22,
                      color: Colors.white,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      );

  // what each thing in a crate does, in his words, so he can look it up
  // without losing a run
  static String _pwLine(int k) => const [
        'بيخليه يجري أسرع',
        'الشطبة توصل أبعد وأسرع',
        'بينط أعلى',
        'القش بيتشد من بعيد',
      ][k];

  Widget _powerRow(int k) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1712),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF332C22)),
        ),
        child: Row(
          children: [
            SizedBox(
                width: 34, height: 34, child: CustomPaint(painter: _PowerIcon(k))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(GeidiGame._pwName(k),
                      style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 18,
                          color: Colors.white,
                          fontWeight: FontWeight.w700)),
                  Text(_pwLine(k),
                      style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          color: Color(0xFFB9AE99))),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _landCard(String name, {bool open = false, VoidCallback? onTap}) =>
      SizedBox(
        width: 166,
        height: 54,
        child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
        decoration: BoxDecoration(
          color: open ? const Color(0xFF23301F) : const Color(0xFF1A1712),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: open ? const Color(0xFF3F6B39) : const Color(0xFF332C22)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(name,
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 19,
                      color: open ? const Color(0xFFFFF3D2) : const Color(0xFFB9AE99))),
            ),
            Text(open ? 'افتح' : 'قريبًا',
                style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: open ? const Color(0xFFFFE7A8) : const Color(0xFF8A7F6B))),
          ],
        ),
        ),
      ),
      );
}

// ---------------------------------------------------------------- palette
// ------------------------------------------------------------ hero art
Color _shade(Color col, double t) => Color.lerp(col, const Color(0xFF000000), t)!;

/// Geidi, drawn once and used everywhere: in the level and on the front door.
void drawGeidi(
  Canvas c, {
  required CharSpec me,
  required Offset at,
  double t = 0,
  double vx = 0,
  double vy = 0,
  bool onGround = true,
  bool facingRight = true,
  double swing = -1,
  double hoeTilt = -0.35,
  bool blink = false,
  double scale = 1,
}) {
    final moving = vx.abs() > 8;
    final air = !onGround;
    final spd = (vx.abs() / 320).clamp(0.0, 1.6);
    final phase = t * 10.5 * (moving ? (0.55 + spd) : 0.0);
    final lean = moving ? 0.05 * spd * (facingRight ? 1 : 1) : 0.0;
    final sway = moving ? math.sin(phase) * 5.2 : math.sin(t * 1.8) * 1.4;
    final hemLift = air ? (vy < 0 ? 10.0 : 4.0) : 0.0;

    c.save();
    c.translate(at.dx, at.dy);
    if (scale != 1) c.scale(scale);
    if (me.hScale != 1 || me.wScale != 1) c.scale(me.wScale, me.hScale);
    if (!facingRight) c.scale(-1, 1);
    c.rotate(lean + me.stoop);
    c.translate(0, moving ? math.sin(phase * 2) * 1.8 : 0.0);
    final skin = Paint()..color = me.skin;
    final robe = Paint()..color = me.robe;
    final robeShade = Paint()..color = _shade(me.robe, 0.10);
    final robeDeep = Paint()..color = _shade(me.robe, 0.20);
    final sash = Paint()..color = me.sash;
    final ink = Paint()..color = const Color(0xFF241A12);
    final edge = Paint()..color = const Color(0xFF2A2018);

    // legs: swing from the hip, with the knee folded on the forward stride
    for (var i = 0; i < 2; i++) {
      final back = i == 0;
      final sw = moving
          ? math.sin(phase + (back ? math.pi : 0)) * 0.92
          : (air ? (back ? -0.42 : 0.30) : 0.0);
      c.save();
      c.translate(back ? -6 : 6, -26);
      c.rotate(sw);
      final trouser = me.outfit == 1;
      c.drawRect(Rect.fromCenter(center: const Offset(0, 12), width: 14, height: 26), edge);
      c.drawRect(Rect.fromCenter(center: const Offset(0, 12), width: 12, height: 25),
          Paint()..color = trouser ? const Color(0xFF3B4A63) : const Color(0xFF59422E));
      if (me.feet == 2) {
        c.drawRect(Rect.fromCenter(center: const Offset(1, 25), width: 15, height: 9),
            Paint()..color = const Color(0xFF2E2620));
      } else if (me.feet == 1) {
        c.drawRect(Rect.fromCenter(center: const Offset(1, 25), width: 15, height: 5),
            Paint()..color = const Color(0xFF7A5230));
        c.drawRect(Rect.fromCenter(center: const Offset(1, 21), width: 12, height: 2.5),
            Paint()..color = const Color(0xFF7A5230));
      } else {
        c.drawRect(Rect.fromCenter(center: const Offset(1, 24), width: 14, height: 7),
            Paint()..color = const Color(0xFF8A6238));
      }
      c.restore();
    }

    // galabeya: a flared cloth whose hem swings, trails behind him and lifts
    // off the ground when he jumps
    Path robePath(double g) {
      final shortHem = me.outfit == 1 ? -34.0 : (me.longDress ? -11.0 : -26.0);
      final hem = shortHem - hemLift + g;
      final trail = moving ? -7.5 * spd : 0.0;
      final s1 = sway + trail;
      return Path()
        ..moveTo(-13 - g + sway * 0.25, -56 + g)
        ..lineTo(13 + g + sway * 0.25, -56 + g)
        ..quadraticBezierTo(21 + g + s1 * 0.7, -30, 24 + g + s1 * 1.5, hem)
        ..quadraticBezierTo(s1 * 0.8, hem + 3.5 + math.sin(phase * 1.0) * 1.6, -24 - g + s1 * 1.5, hem)
        ..quadraticBezierTo(-21 - g + s1 * 0.7, -30, -13 - g + sway * 0.25, -56 + g)
        ..close();
    }

    c.drawPath(robePath(2.2), edge);
    c.drawPath(robePath(0), robe);
    if (me.outfit == 2) {
      // a cloak thrown over one shoulder, hanging to the knee
      c.drawPath(
          Path()
            ..moveTo(-15, -56)
            ..lineTo(6, -58)
            ..quadraticBezierTo(16 + sway, -34, 12 + sway, -18 - hemLift)
            ..lineTo(-12 + sway, -20 - hemLift)
            ..quadraticBezierTo(-19, -38, -15, -56)
            ..close(),
          Paint()..color = _shade(me.sash, 0.25));
    }
    // cloth folds: two soft creases that travel with the swing
    for (var i = 0; i < 2; i++) {
      final fx = (i == 0 ? -7.0 : 7.0) + sway * 0.5;
      c.drawPath(
          Path()
            ..moveTo(fx * 0.6, -50)
            ..quadraticBezierTo(fx + sway * 0.6, -30, fx * 2.4 + sway, -9 - hemLift),
          Paint()
            ..color = robeShade.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4);
    }

    // sash: the belt, plus two tails that stream as he moves and fly up on a jump
    c.drawPath(
        Path()
          ..moveTo(-11, -33)
          ..lineTo(11, -33)
          ..lineTo(12, -23)
          ..lineTo(-12, -23)
          ..close(),
        sash);
    for (var i = 0; i < 2; i++) {
      final w = math.sin(phase + i * 1.7) * (moving ? 5.0 : 2.0);
      final lift = air ? (vy < 0 ? 16.0 : 8.0) : 0.0;
      final len = 21.0 - lift * 0.35;
      c.drawPath(
          Path()
            ..moveTo(-6 + i * 4, -23)
            ..quadraticBezierTo(-12 + i * 5 + w, -23 + len * 0.55 - lift * 0.5,
                -14 + i * 6 + w * 1.4, -23 + len - lift),
          Paint()
            ..color = me.sash
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.0
            ..strokeCap = StrokeCap.round);
    }

    // arms: swing opposite the legs, and lift a little when he is in the air
    for (var i = 0; i < 2; i++) {
      final back = i == 0;
      final sw = moving
          ? math.sin(phase + (back ? 0 : math.pi)) * 0.68
          : (air ? (back ? -0.5 : 0.35) : 0.0);
      c.save();
      c.translate(back ? -14 : 14, -50);
      c.rotate(sw + (back ? -0.12 : 0.12));
      c.drawRect(Rect.fromCenter(center: const Offset(0, 12), width: 9, height: 26), edge);
      c.drawRect(Rect.fromCenter(center: const Offset(0, 12), width: 7, height: 24), skin);
      c.restore();
    }

    // head, with a small bob that follows the stride
    final bob = moving ? math.sin(phase * 2) * 1.3 : 0.0;
    c.drawCircle(Offset(0, -68 + bob), 14.6, edge);
    c.drawCircle(Offset(0, -68 + bob), 13, skin);
    if (!blink) {
      c.drawCircle(Offset(-4.5, -70 + bob), 2.4, ink);
      c.drawCircle(Offset(4.5, -70 + bob), 2.4, ink);
    }
    c.drawRect(Rect.fromCenter(center: Offset(0, -62 + bob), width: 15, height: 3.2), ink);

    // headwear: the fastest read at phone size, so it changes with the person
    if (me.head == 0) {
      c.drawCircle(Offset(0, -81 + bob), 14, edge);
      c.drawCircle(Offset(0, -81 + bob), 12.5, robe);
      c.drawRect(Rect.fromCenter(center: Offset(0, -88 + bob), width: 15, height: 6), robeDeep);
    } else if (me.head == 1) {
      // turban: a wide wrap with a knot on the side
      c.drawOval(Rect.fromCenter(center: Offset(0, -85 + bob), width: 40, height: 24), edge);
      c.drawOval(Rect.fromCenter(center: Offset(0, -85 + bob), width: 36, height: 20), robe);
      c.drawPath(
          Path()
            ..moveTo(-16, -88 + bob)
            ..quadraticBezierTo(0, -78 + bob, 16, -88 + bob),
          Paint()
            ..color = robeDeep.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
      c.drawCircle(Offset(15, -92 + bob), 5.5, Paint()..color = me.sash);
    } else if (me.head == 2) {
      // headscarf: covers the hair and falls to the shoulders
      c.drawPath(
          Path()
            ..moveTo(-15, -70 + bob)
            ..quadraticBezierTo(-20, -93 + bob, 0, -96 + bob)
            ..quadraticBezierTo(20, -93 + bob, 15, -70 + bob)
            ..quadraticBezierTo(21, -52 + bob, 13, -44 + bob)
            ..lineTo(-13, -44 + bob)
            ..quadraticBezierTo(-21, -52 + bob, -15, -70 + bob)
            ..close(),
          Paint()..color = me.sash);
      c.drawCircle(Offset(0, -68 + bob), 12.4, skin);
      if (!blink) {
        c.drawCircle(Offset(-4.2, -70 + bob), 2.3, ink);
        c.drawCircle(Offset(4.2, -70 + bob), 2.3, ink);
      }
    } else if (me.head == 3) {
      // child: hair with two bunches
      c.drawCircle(Offset(0, -82 + bob), 14, Paint()..color = me.hair);
      c.drawCircle(Offset(-14, -80 + bob), 6.5, Paint()..color = me.hair);
      c.drawCircle(Offset(14, -80 + bob), 6.5, Paint()..color = me.hair);
      c.drawCircle(Offset(-14, -80 + bob), 3.2, Paint()..color = me.sash);
      c.drawCircle(Offset(14, -80 + bob), 3.2, Paint()..color = me.sash);
    } else if (me.head == 5) {
      // bare head with hair
      c.drawCircle(Offset(0, -80 + bob), 14.2, Paint()..color = me.hair);
      c.drawRect(Rect.fromCenter(center: Offset(0, -86 + bob), width: 26, height: 8),
          Paint()..color = me.hair);
    } else if (me.head == 6) {
      // a wide straw hat
      c.drawOval(Rect.fromCenter(center: Offset(0, -86 + bob), width: 54, height: 13),
          Paint()..color = const Color(0xFFD9B45E));
      c.drawOval(Rect.fromCenter(center: Offset(0, -86 + bob), width: 50, height: 10),
          Paint()..color = const Color(0xFFC39E48));
      c.drawOval(Rect.fromCenter(center: Offset(0, -94 + bob), width: 26, height: 15),
          Paint()..color = const Color(0xFFD9B45E));
    } else {
      // tarboosh: a short red cap with a tassel
      c.drawRect(Rect.fromCenter(center: Offset(0, -88 + bob), width: 24, height: 15),
          Paint()..color = const Color(0xFFA8332B));
      c.drawRect(Rect.fromCenter(center: Offset(0, -95 + bob), width: 26, height: 4),
          Paint()..color = const Color(0xFF7E2620));
      c.drawCircle(Offset(7, -100 + bob), 3.4, Paint()..color = const Color(0xFF2A2018));
    }

    // beard: the second-fastest read for age
    if (me.beard == 2) {
      c.drawPath(
          Path()
            ..moveTo(-11.5, -65 + bob)
            ..quadraticBezierTo(0, -34 + bob, 11.5, -65 + bob)
            ..quadraticBezierTo(0, -56 + bob, -11.5, -65 + bob)
            ..close(),
          Paint()..color = me.hair);
    }

    // what they carry: half the silhouette
    c.save();
    if (me.carry == 1 || me.carry == 6) {
      // a long stick / cane, planted on the ground beside him
      final wood = Paint()..color = const Color(0xFF7A5230);
      c.translate(me.carry == 6 ? 19 : 21, -34);
      c.rotate(0.08);
      c.drawRect(Rect.fromCenter(center: const Offset(0, 34), width: 6, height: 76), edge);
      c.drawRect(Rect.fromCenter(center: const Offset(0, 34), width: 4, height: 74), wood);
      c.drawPath(
          Path()
            ..moveTo(0, -4)
            ..quadraticBezierTo(-12, -8, -12, -19),
          Paint()
            ..color = wood.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round);
    } else if (me.carry == 2) {
      // a bucket in the low hand
      c.translate(20, -24);
      c.drawPath(
          Path()
            ..moveTo(-9, 0)
            ..lineTo(9, 0)
            ..lineTo(6, 18)
            ..lineTo(-6, 18)
            ..close(),
          Paint()..color = const Color(0xFF8FA6B4));
      c.drawPath(
          Path()
            ..moveTo(-8, -1)
            ..quadraticBezierTo(0, -15, 8, -1),
          Paint()
            ..color = const Color(0xFF6E8391)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4);
    } else if (me.carry == 3) {
      // a basket balanced on the head
      c.translate(0, -99);
      c.drawPath(
          Path()
            ..moveTo(-21, 0)
            ..lineTo(21, 0)
            ..lineTo(15, 14)
            ..lineTo(-15, 14)
            ..close(),
          Paint()..color = const Color(0xFFC9A46B));
      c.drawRect(Rect.fromCenter(center: const Offset(0, 0), width: 44, height: 4),
          Paint()..color = const Color(0xFF8A6A3C));
      for (var i = -1; i <= 1; i++) {
        c.drawCircle(Offset(i * 11.0, -5), 5.5, Paint()..color = const Color(0xFF4E9B3E));
      }
    } else if (me.carry == 4) {
      // a melon hugged in both arms
      c.translate(2, -40);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 42, height: 36),
          Paint()..color = const Color(0xFF3F8B3A));
      for (var i = -1; i <= 1; i++) {
        c.drawPath(
            Path()
              ..moveTo(i * 9.0, -16)
              ..quadraticBezierTo(i * 13.0, 0, i * 9.0, 16),
            Paint()
              ..color = const Color(0xFF2A5F28)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4);
      }
    } else if (me.carry == 7) {
      // nothing in his hands: they sit on his hips
      c.translate(0, -44);
      for (var i = 0; i < 2; i++) {
        c.drawRect(
            Rect.fromCenter(center: Offset(i == 0 ? -19.0 : 19.0, 0), width: 7, height: 20),
            Paint()..color = me.skin);
      }
    } else if (me.carry == 8) {
      // a water jar balanced on one shoulder
      c.translate(15, -64);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 26, height: 30),
          Paint()..color = const Color(0xFFB8703C));
      c.drawOval(Rect.fromCenter(center: const Offset(0, -13), width: 12, height: 7),
          Paint()..color = const Color(0xFF8C5028));
    } else {
      // a slingshot in the raised hand
      c.translate(17, -56);
      c.drawPath(
          Path()
            ..moveTo(0, 15)
            ..lineTo(0, 2)
            ..moveTo(0, 2)
            ..lineTo(-7, -10)
            ..moveTo(0, 2)
            ..lineTo(7, -10),
          Paint()
            ..color = const Color(0xFF7A5230)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.5
            ..strokeCap = StrokeCap.round);
      c.drawPath(
          Path()
            ..moveTo(-7, -10)
            ..quadraticBezierTo(0, -2, 7, -10),
          Paint()
            ..color = const Color(0xFF9A3B2E)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2);
    }
    c.restore();

    // The weapon. Every character strikes with the one thing they carry for it,
    // drawn in the same hand and swung with the same arc, so the shop card, the
    // idle pose and the swing all show it and none of them lies about the hit.
    c.save();
    // held out from the body and leaning away from it, so the head of it is
    // never lost behind the robe at the size he is drawn on a phone
    c.translate(19, -52);
    final wRun = moving ? math.sin(phase + math.pi) * 0.55 : 0.0;
    c.rotate(swing > 0 ? -0.9 + _swingArc(swing) + wRun * 0.55 : 0.52 + wRun);
    _drawWeapon(c, me.weapon, edge);
    c.restore();

    c.restore();
  
}

class Pal {
  final Color skyTop, skyBottom, hillA, hillB, soil, soilDark, grass, grassDark,
      water, waterTop, platform, tree, frond, cane, reed, house;
  const Pal({
    required this.skyTop, required this.skyBottom, required this.hillA,
    required this.hillB, required this.soil, required this.soilDark,
    required this.grass, required this.grassDark, required this.water,
    required this.waterTop, required this.platform, required this.tree,
    required this.frond, required this.cane, required this.reed,
    required this.house,
  });
}

const Pal fieldPal = Pal(
  skyTop: Color(0xFF3D85EB), skyBottom: Color(0xFFFFF0B8),
  hillA: Color(0xFFB8E08C), hillB: Color(0xFF99CC73),
  soil: Color(0xFF8C5E38), soilDark: Color(0xFF734A2B),
  grass: Color(0xFF7AC747), grassDark: Color(0xFF5C9E33),
  water: Color(0xFF246699), waterTop: Color(0xFF99DBEF),
  platform: Color(0xFFF5C747), tree: Color(0xFF479E42),
  frond: Color(0xFF388F3D), cane: Color(0xFF4C943D),
  reed: Color(0xFFD6C275), house: Color(0xFFD1B285),
);

// The desert land needs its own ground: the field's green grass under a
// sand-coloured sky reads as a mistake, and the soft-sand hazard has to be
// told apart from the sand he can safely stand on, so this palette keeps the
// safe ground darker and the hazard patch pale.
const Pal sahraPal = Pal(
  skyTop: Color(0xFF4E8ED6), skyBottom: Color(0xFFFFE3B0),
  hillA: Color(0xFFE7CF9C), hillB: Color(0xFFD3B77E),
  soil: Color(0xFFC79A5C), soilDark: Color(0xFFA87C42),
  grass: Color(0xFFDDBB7C), grassDark: Color(0xFFBE9A58),
  water: Color(0xFF2F7FA8), waterTop: Color(0xFFA8E3EF),
  platform: Color(0xFFD9A54A), tree: Color(0xFF5C8F3B),
  frond: Color(0xFF4A8A38), cane: Color(0xFF6E9440),
  reed: Color(0xFFD6C275), house: Color(0xFFD9BE93),
);

const List<String> landNames = ['الحقل', 'الترعة', 'الجرن', 'النخل', 'الحد الصحراوي'];

// ---------------------------------------------------------------- level data
// What a block can hold. Question blocks hand out items and treats, bricks
// mostly just break but one in four was hiding something.
const int blockCoin = 0; // a short run of coins
const int blockItem = 1; // a mushroom, or a flower later in the level
const int blockBrick = 2; // breaks; sometimes a coin inside
const int blockStraw = 3; // a bundle of straw
const int blockLife = 4; // an extra life
const int blockBuff = 5; // honey, beans or cane

class Level {
  final int index;
  final int land; // 0 الحقل, 1 الترعة
  final List<List<double>> ground = []; // [x0,x1]
  final List<List<double>> water = []; // [x0,x1]
  final List<List<double>> platforms = []; // [x,y,w]
  // land 2: planks laid across the water. [x,y,w]. Each one gives way a beat
  // after he stands on it, and comes back so a crossing can be retried.
  final List<List<double>> planks = [];
  // land 3: straw fires on the yard floor. [x, width, phase offset]. Each one
  // smokes, then burns, then lies as ash, on the same cycle; the offset is what
  // staggers them, so a patch he has watched once is a patch he can time.
  final List<List<double>> fires = [];
  // land 4: date clusters that drop out of the palm fronds overhead.
  // [x, phase offset]. The frond shakes first, then the cluster comes down.
  final List<List<double>> drops = [];
  // land 5: soft sand. [x0, x1]. Standing still in it pulls him under; moving
  // across it is safe. The only hazard in the game that punishes stopping.
  final List<List<double>> sink = [];
  final List<Offset> coins = [];
  final List<Offset> crates = [];
  final List<int> crateKind = [];
  // Mario's blocks, standing in the air: kind 0 a question block with a coin in
  // it, 1 a question block with an item, 2 a brick that breaks. Bumped from
  // below, they give up what they hold and then go quiet.
  final List<Offset> blocks = [];
  final List<int> blockKind = [];
  final List<Offset> insects = [];
  final List<int> insectKind = []; // 0 walks him down, 1 hops, 2 flies
  // things standing in the field that he has to get past: [x, width, height,
  // kind] with kind 0 a palm and 1 a pile of straw. Solid, and low enough to
  // jump: an obstacle, not a wall.
  final List<List<double>> obstacles = [];
  // the end-of-land boss: it stands between him and the flag, so the level is
  // not over until it is down. Every land gets its own one, with its own way
  // of fighting, and the last land's is the real finish.
  bool boss = false;
  // 0 the field's horned beetle, 1 النداهة in the canal land. Each land gets
  // its own thing to fight; the way it fights is the land's character.
  int bossKind = 0;
  double bossX = 0, bossMin = 0, bossMax = 0;
  int bossHp = 3;
  double flagX = 0;
  double endX = 0;
  String get name => landNames[land];
  String get label => '${landNames[land]} — مرحلة ${index + 1}';
  Level(this.index, [this.land = 0]);
}

// Three levels, each hand-built. Level 2 is not level 1 with a new seed: its
// ground, its canals, its platforms and its enemy mix are its own. A land with
// no design yet stays قريبًا in the level select instead of opening a copy of
// the field behind its name.
// Twenty levels to a land, a hundred in all, and the last level of every land
// is that land's boss. He asked for a hundred levels with a monster at the end
// of each land, so the number here is the shape of the whole game.
const int fieldLevelCount = 20;

// ---- levels 4..20 of every land
// The three hand-made levels of each land teach that land's one hazard; these
// are the same parts, only more of them as the number goes up. A seeded
// generator, so level 12 is the same level every time he opens it, on the
// phone and on the web alike, and it never depends on what happened before.
// Which of the land's three insects a level carries, and how many. The mix
// changes from level to level - one kind here, two there, all three later on -
// so a land never feels like the same trio walking at him in the same order.
// It is worked out from the level's number alone, so the same level is the
// same every time he plays it. The count climbs with the level, and the
// single-kind levels are the shortest, so nothing spikes: a level of nothing
// but hoppers has three of them, not six.
// How many insects a level carries: the mix a land uses sets the floor, and the
// curve lifts it as the level number climbs.
int _bugCount(int n, int land) {
  final mix = _insectMix(n, land);
  final single = mix.toSet().length == 1;
  final want = 5 + (n * 13) ~/ 20 + (land == 1 ? 1 : 0);
  final base = math.min(math.max(mix.length, want), single ? 4 : 12);
  if (n <= 0) return base;
  // the step from the level before is part of the count, so the climb is
  // smooth by construction and no level spikes
  return math.min(base, _bugCount(n - 1, land) + 2);
}

List<int> _insectMix(int n, int land) {
  // the kinds are rotated per land, so two lands do not march in step
  final a = (n + land) % 3;
  final b = (n + land + 1) % 3;
  final c = (n + land + 2) % 3;
  if (n == 0 || n == 1 || n == 9) {
    // one kind, and only three of them: the level teaches one movement
    return n == 9 ? [a, a, a, a] : [a, a, a];
  }
  if (n == 2 || n == 3 || n == 10) {
    // two kinds, alternating
    return [a, b, a, b];
  }
  if (n == 4 || n == 11) {
    // two kinds, and one of them twice as common
    return [a, a, b, a, b];
  }
  if (n <= 8) {
    // all three, five of them
    return [a, b, c, a, b];
  }
  if (n <= 12) return [a, b, c, c, b, a];
  return n.isEven ? [a, b, c, a, b, c, c] : [a, b, c, c, b, a, b];
}

void _generatedLayout(Level lv) {
  final n = (lv.index - 3).clamp(0, fieldLevelCount - 4); // 0..16
  final rnd = math.Random(lv.land * 977 + lv.index * 131);
  // a run of a generated level was 2.3k to 3.2k px, about 7 to 10 seconds of
  // holding right with nothing in the way. It is now 2.9k to 4.05k, a quarter
  // longer, and the land's own content is spread across the extra ground
  // rather than the ground being stretched empty.
  final len = 2900.0 + n * 72.0;
  lv.endX = len;

  // Only the field and the canal break the floor. The yard, the grove and the
  // desert keep one long floor and put their danger on top of it, which is
  // what those three levels are about.
  if (lv.land <= 1) {
    final gaps = 3 + (n / 4).floor();
    final gapW = (lv.land == 1 ? 118.0 : 86.0) + n * 1.2;
    final segLen = (len + 1150.0 - gaps * gapW) / (gaps + 1);
    var x = -1150.0;
    for (var i = 0; i <= gaps; i++) {
      lv.ground.add([x, x + segLen]);
      if (i < gaps) {
        final g0 = x + segLen;
        lv.water.add([g0, g0 + gapW]);
        if (lv.land == 1) {
          // the canal is crossed on planks that give way, the field on one
          // platform over the water
          _planksAcross(lv, g0, g0 + gapW, 3 + (n / 6).floor());
        } else if (i.isEven) {
          lv.platforms.add([g0 + gapW * 0.5, 448.0, 110.0]);
        }
        x = g0 + gapW;
      }
    }
  } else {
    lv.ground.add([-1150.0, len]);
  }

  // a crate or two on solid ground: a power-up early, something to spend it on
  // later
  final crates = 1 + (n / 6).floor();
  for (var i = 0; i < crates; i++) {
    final g = lv.ground[rnd.nextInt(lv.ground.length)];
    final room = math.max(40.0, g[1] - g[0] - 200);
    lv.crates.add(Offset(g[0] + 100 + rnd.nextDouble() * room, 410));
    lv.crateKind.add(rnd.nextInt(4));
  }

  // the bugs: one more every three levels, spread across the floor. Only on
  // the part of the floor he actually walks, never behind the start.
  final mix = _insectMix(n, lv.land);
  // The retune: he runs further and jumps higher than these levels were built
  // for, so each one carries more than it used to. The count comes from one
  // curve, and no level is more than two insects above the one before it.
  final bugs = _bugCount(n, lv.land);
  final walkable = lv.ground
      .map((g) => [math.max(g[0], 260.0), g[1]])
      .where((g) => g[1] - g[0] > 120)
      .toList();
  for (var i = 0; i < bugs && walkable.isNotEmpty; i++) {
    final g = walkable[i % walkable.length];
    final bx = g[0] + (g[1] - g[0]) * ((i + 1) / (bugs + 1));
    lv.insects.add(Offset(bx, 542));
    lv.insectKind.add(mix[i % mix.length]);
  }

  // the land's own hazard, in the amount its number asks for, and never
  // behind him: the first one waits until he is properly in the level
  final g0 = lv.ground.first;
  final hz0 = math.max(g0[0], 300.0);
  final room = g0[1] - hz0;
  switch (lv.land) {
    case 2: // الجرن: straw fires on the floor
      final fires = 3 + (n / 3).floor();
      for (var i = 0; i < fires; i++) {
        lv.fires.add([
          hz0 + 120 + (room - 400) * (i + 0.5) / fires,
          92.0 + (n % 3) * 10.0,
          rnd.nextDouble() * 2.2,
        ]);
      }
      break;
    case 3: // النخل: date clusters coming down out of the fronds
      final drops = 4 + (n / 2).floor();
      for (var i = 0; i < drops; i++) {
        lv.drops.add([
          hz0 + 120 + (room - 400) * (i + 0.5) / drops,
          rnd.nextDouble() * 2.4,
        ]);
      }
      break;
    case 4: // الصحراوي: soft sand that pulls him under if he stops in it
      final patches = 3 + (n / 3).floor();
      for (var i = 0; i < patches; i++) {
        final sx = hz0 + 160 + (room - 520) * (i + 0.5) / patches;
        lv.sink.add([sx, sx + 110.0 + n * 2.0]);
      }
      break;
  }
}

Level buildLevel(int index, [int land = 0]) {
  const groundY = 560.0;
  final lv = Level(index, land);
  if (land == 1) {
    _canalLayout(lv);
  } else if (land == 2) {
    _granLayout(lv);
  } else if (land == 3) {
    _nakhlLayout(lv);
  } else if (land == 4) {
    _sahraLayout(lv);
  } else if (index % fieldLevelCount > 2) {
    _generatedLayout(lv);
  } else {
  switch (index % fieldLevelCount) {
    case 0:
      // مرحلة 1 — long flat banks, three short canals, a crate early so a
      // power-up is reachable in the first seconds, three bugs on the ground
      lv.ground.addAll([
        [-1150.0, 300.0],
        [396.0, 940.0],
        [1036.0, 1580.0],
        [1676.0, 2260.0],
      ]);
      lv.water.addAll([
        [300.0, 396.0],
        [940.0, 1036.0],
        [1580.0, 1676.0],
      ]);
      lv.platforms.addAll([
        [560.0, 440.0, 150.0],
        [1200.0, 430.0, 150.0],
        [1850.0, 440.0, 150.0],
      ]);
      lv.crates.addAll([const Offset(250, 410), const Offset(1300, 410)]);
      lv.crateKind.addAll([0, 1]);
      // a Mario row: brick, coin, mushroom, brick
      lv.blocks.addAll([
        const Offset(1700, 430),
        const Offset(1784, 366),
        const Offset(1868, 430),
        const Offset(1180, 430),
        const Offset(1264, 366),
      ]);
      lv.blockKind.addAll([blockBrick, blockItem, blockCoin, blockBrick, blockStraw, blockLife]);
      lv.insects.addAll([
        const Offset(700, 542),
        const Offset(1450, 542),
        const Offset(2000, 542),
      ]);
      lv.insectKind.addAll([0, 0, 0]);
      lv.endX = 2260.0;
      break;
    case 1:
      // مرحلة 2 — five canals, so the banks are short and the jumps come one
      // after another; platforms over the water and two hoppers between them
      lv.ground.addAll([
        [-1150.0, 280.0],
        [416.0, 700.0],
        [836.0, 1120.0],
        [1256.0, 1560.0],
        [1676.0, 1980.0],
        [2096.0, 2400.0],
      ]);
      lv.water.addAll([
        [280.0, 416.0],
        [700.0, 836.0],
        [1120.0, 1256.0],
        [1560.0, 1676.0],
        [1980.0, 2096.0],
      ]);
      lv.platforms.addAll([
        [540.0, 430.0, 120.0],
        [960.0, 420.0, 120.0],
        [1400.0, 430.0, 120.0],
        [1780.0, 415.0, 120.0],
        [2220.0, 430.0, 120.0],
      ]);
      lv.crates.addAll([const Offset(200, 410), const Offset(960, 270)]);
      lv.crateKind.addAll([1, 2]);
      lv.blocks.addAll([
        const Offset(880, 420),
        const Offset(964, 360),
        const Offset(1048, 420),
        const Offset(1560, 420),
        const Offset(1644, 360),
      ]);
      lv.blockKind.addAll([blockBrick, blockStraw, blockItem, blockCoin, blockBuff]);
      lv.insects.addAll([
        const Offset(600, 542),
        const Offset(1000, 542),
        const Offset(1300, 542),
        const Offset(1900, 542),
        const Offset(2150, 542),
      ]);
      lv.insectKind.addAll([0, 1, 0, 0, 1]);
      lv.endX = 2400.0;
      break;
    default:
      // مرحلة 3 — the long one: four canals, a raised stair of platforms with a
      // crate on top, and the air patrolled by two flyers
      lv.ground.addAll([
        [-1150.0, 260.0],
        [396.0, 660.0],
        [796.0, 1060.0],
        [1196.0, 1460.0],
        [1596.0, 2200.0],
      ]);
      lv.water.addAll([
        [260.0, 396.0],
        [660.0, 796.0],
        [1060.0, 1196.0],
        [1460.0, 1596.0],
      ]);
      lv.platforms.addAll([
        [520.0, 440.0, 120.0],
        [860.0, 450.0, 120.0],
        [1000.0, 370.0, 120.0],
        [1140.0, 450.0, 120.0],
        [1640.0, 430.0, 120.0],
        [2000.0, 425.0, 120.0],
      ]);
      lv.crates.addAll(
          [const Offset(250, 410), const Offset(1000, 220), const Offset(1700, 410)]);
      lv.crateKind.addAll([2, 3, 0]);
      lv.blocks.addAll([
        const Offset(700, 420),
        const Offset(784, 356),
        const Offset(868, 420),
        const Offset(1840, 420),
        const Offset(1924, 356),
      ]);
      lv.blockKind.addAll([blockBrick, blockBuff, blockItem, blockBrick, blockCoin, blockLife]);
      lv.insects.addAll([
        const Offset(600, 542),
        const Offset(900, 542),
        const Offset(1150, 520),
        const Offset(1300, 542),
        const Offset(1500, 542),
        const Offset(1750, 520),
        const Offset(1900, 542),
      ]);
      lv.insectKind.addAll([0, 1, 2, 0, 1, 2, 0]);
      lv.endX = 2200.0;
      break;
  }
  }
  lv.flagX = lv.endX - 140.0;

  // Obstacles: one palm and one straw pile on every level, on open ground, at
  // least 150 px from a canal edge so jumping one is never also jumping water,
  // and at least 160 px from a crate so they do not stack.
  // Only the field for now. In the canal land the clear ground is broken up by
  // water, and the spots that pass the distance rules still leave him no room
  // to jump, so an obstacle there becomes a wall. Better none in الترعة until
  // it can be placed properly than one that blocks a crossing.
  for (final spec in lv.land != 0
      ? const <List<double>>[]
      : <List<double>>[
          [0, 54, 96], // a palm
          [1, 86, 62], // a pile of straw
        ]) {
    final kind = spec[0], w = spec[1], h = spec[2];
    // never past the flag: an obstacle after it would be scenery he cannot
    // reach, and it would sit where the level has already been won
    for (var x = lv.endX * 0.28; x < lv.flagX - 140; x += 40) {
      final clearOfWater =
          lv.water.every((c) => x + w / 2 < c[0] - 90 || x - w / 2 > c[1] + 90);
      final clearOfCrates = lv.crates.every((c) => (c.dx - x).abs() > 170);
      final clearOfPlanks = lv.planks.every((pl) => (pl[0] - x).abs() > 200);
      final onGround = lv.ground
          .any((g) => x - w / 2 > g[0] + 100 && x + w / 2 < g[1] - 100);
      // He arrives from the left, so he needs a run-up there: at least 150 px
      // of clear ground between the obstacle and whatever stops him before it,
      // whether that is the end of the bank or the edge of a canal. Without
      // this an obstacle could stand on the ten pixels past a canal, and no
      // jump would get him over it.
      var leftEdge = 0.0;
      for (final g in lv.ground) {
        if (x > g[0] && x < g[1]) leftEdge = g[0];
      }
      for (final c in lv.water) {
        if (c[1] <= x && c[1] > leftEdge) leftEdge = c[1];
      }
      final hasRunUp = x - w / 2 - leftEdge >= 150;
      final clearOfOthers = lv.obstacles.every((o) => (o[0] - x).abs() > 220);
      if (clearOfWater &&
          clearOfCrates &&
          onGround &&
          clearOfOthers &&
          clearOfPlanks &&
          hasRunUp) {
        lv.obstacles.add([x, w, h, kind]);
        break;
      }
    }
  }

  // straw along every bank, an arc over every canal so a jump pays, and one
  // coin on every platform
  for (final s in lv.ground) {
    var cx = math.max(s[0] + 40.0, -180.0);
    while (cx < s[1] - 30.0) {
      lv.coins.add(Offset(cx, groundY - 70.0));
      cx += 100.0;
    }
  }
  for (final w in lv.water) {
    lv.coins.add(Offset(w[0] + 10.0, groundY - 52.0));
    lv.coins.add(Offset((w[0] + w[1]) / 2, groundY - 92.0));
    lv.coins.add(Offset(w[1] - 10.0, groundY - 52.0));
  }
  for (final pl in lv.platforms) {
    lv.coins.add(Offset(pl[0], pl[1] - 46.0));
  }
  // The boss of this land, in front of the flag. Only the field has one so
  // far; the other lands come one at a time, each with its own fight.
  if (index == fieldLevelCount - 1) {
    lv.boss = true;
    lv.bossKind = land;
    // The arena is the fight: one flat floor, and nothing else on it. No pits
    // to fall in, no canal to jump, no straw to collect, no crates, no palm to
    // get round, no other bug alive. He asked for a boss level of its own, not
    // a boss dropped into a normal one, so everything the normal levels are
    // made of is taken back out here.
    lv.insects.clear();
    lv.insectKind.clear();
    lv.water.clear();
    lv.planks.clear();
    lv.fires.clear();
    lv.drops.clear();
    lv.sink.clear();
    lv.crates.clear();
    lv.crateKind.clear();
    lv.coins.clear();
    lv.platforms.clear();
    lv.obstacles.clear();
    lv.ground
      ..clear()
      ..add([-1150.0, lv.endX + 500.0]);
    lv.bossHp = 3;
    lv.bossX = lv.flagX - 300.0;
    lv.bossMin = lv.flagX - 520.0;
    lv.bossMax = lv.flagX - 120.0;
  }

  // A block must not hang just above an obstacle: a jump started beside a
  // straw pile would hit the block and he could neither clear the pile nor the
  // block. One cleanup pass here, after every layout has had its say.
  for (var i = lv.blocks.length - 1; i >= 0; i--) {
    final b = lv.blocks[i];
    final overObstacle =
        lv.obstacles.any((o) => (b.dx - o[0]).abs() < o[1] / 2 + 52);
    if (overObstacle) {
      lv.blocks.removeAt(i);
      lv.blockKind.removeAt(i);
    }
  }
  // Blocks never touch. High and low next to each other is fine, but a run of
  // them shoulder to shoulder is not: he asked for a gap wide enough to land on
  // one without sliding into the next, so the first of any close pair is kept
  // and the rest are dropped.
  final keptBlocks = <Offset>[];
  final keptKinds = <int>[];
  for (var i = 0; i < lv.blocks.length; i++) {
    final b = lv.blocks[i];
    if (keptBlocks.any((k) => (k.dx - b.dx).abs() < 84)) continue;
    keptBlocks.add(b);
    keptKinds.add(lv.blockKind[i]);
  }
  lv.blocks
    ..clear()
    ..addAll(keptBlocks);
  lv.blockKind
    ..clear()
    ..addAll(keptKinds);
  return lv;
}

// ------------------------------------------------------- land 2: الترعة
// The canal land is about crossings, not about more canals. The water is wide,
// the banks are short, and the way over is a line of planks that give way under
// him. Every plank on a crossing is in view before he commits to the first one,
// and each sags, cracks and shakes for half a second before it drops, so a fall
// is a thing he could see coming rather than a trap.
// Lay a continuous line of planks across one stretch of water. They overlap by
// a little, so the only way to fall is to stand still too long: a gap between
// planks would be a hole he cannot see and cannot cross.
void _planksAcross(Level lv, double x0, double x1, int n) {
  final span = x1 - x0;
  final w = span / n + 26.0;
  for (var i = 0; i < n; i++) {
    lv.planks.add([x0 + span * (i + 0.5) / n, 560.0, w]);
  }
}

// الصحراوي — the desert edge. No water and no planks: the floor is sand, and
// some of it is soft. Walking across soft sand is safe; standing in it pulls
// him under. It is the only hazard in the game that punishes stopping, and it
// teaches itself because the pit under him grows while he stands still.
void _sahraLayout(Level lv) {
  if (lv.index % fieldLevelCount > 2) {
    _generatedLayout(lv);
    return;
  }
  switch (lv.index % fieldLevelCount) {
    case 0:
      // مرحلة 1 — open sand, two soft patches, both wide enough that he has to
      // cross them at a run rather than pick a spot to stand
      lv.ground.addAll([
        [-1150.0, 2700.0],
      ]);
      lv.platforms.addAll([
        [600.0, 440.0, 150.0],
        [1200.0, 430.0, 150.0],
        [1900.0, 440.0, 150.0],
      ]);
      lv.crates.addAll([const Offset(400, 410), const Offset(1500, 410)]);
      lv.crateKind.addAll([0, 2]);
      lv.insects.addAll([
        const Offset(800, 542),
        const Offset(1400, 542),
        const Offset(2100, 542),
      ]);
      lv.insectKind.addAll([0, 1, 0]);
      lv.sink.addAll([
        [900.0, 1050.0],
        [1650.0, 1800.0],
      ]);
      lv.endX = 2700.0;
      break;
    case 1:
      // مرحلة 2 — three patches and a rock shelf between them, so the only
      // place to stop is the raised ground
      lv.ground.addAll([
        [-1150.0, 2900.0],
      ]);
      lv.platforms.addAll([
        [520.0, 435.0, 120.0],
        [1000.0, 430.0, 120.0],
        [1450.0, 435.0, 120.0],
        [2200.0, 430.0, 120.0],
      ]);
      lv.crates.addAll([const Offset(350, 410), const Offset(1900, 410)]);
      lv.crateKind.addAll([2, 0]);
      lv.insects.addAll([
        const Offset(700, 542),
        const Offset(1300, 542),
        const Offset(1700, 520),
        const Offset(2400, 542),
      ]);
      lv.insectKind.addAll([1, 0, 2, 0]);
      lv.sink.addAll([
        [820.0, 960.0],
        [1280.0, 1420.0],
        [2000.0, 2140.0],
      ]);
      lv.endX = 2900.0;
      break;
    default:
      // مرحلة 3 — the long crossing: five soft patches, and the solid ground
      // between them is short, so the whole level is a run he cannot break
      lv.ground.addAll([
        [-1150.0, 3300.0],
      ]);
      lv.platforms.addAll([
        [480.0, 450.0, 110.0],
        [900.0, 370.0, 110.0],
        [1350.0, 440.0, 110.0],
        [1800.0, 450.0, 110.0],
        [2350.0, 440.0, 110.0],
        [2850.0, 435.0, 110.0],
      ]);
      lv.crates.addAll(
          [const Offset(300, 410), const Offset(1600, 220), const Offset(3000, 410)]);
      lv.crateKind.addAll([1, 3, 0]);
      lv.insects.addAll([
        const Offset(650, 542),
        const Offset(1100, 520),
        const Offset(1500, 542),
        const Offset(2000, 542),
        const Offset(2500, 520),
        const Offset(3100, 542),
      ]);
      lv.insectKind.addAll([0, 2, 1, 0, 2, 0]);
      lv.sink.addAll([
        [700.0, 840.0],
        [1150.0, 1290.0],
        [1650.0, 1790.0],
        [2150.0, 2290.0],
        [2650.0, 2790.0],
      ]);
      lv.endX = 3300.0;
      break;
  }
}

// النخل — the palm grove. Fronds hang over the whole land, so the grove is
// shaded rather than open, and the hazard comes from above: date clusters that
// drop out of those fronds. The ground itself is mostly solid, so the land asks
// him to watch the air while he runs, which none of the earlier lands did.
void _nakhlLayout(Level lv) {
  if (lv.index % fieldLevelCount > 2) {
    _generatedLayout(lv);
    return;
  }
  switch (lv.index % fieldLevelCount) {
    case 0:
      // مرحلة 1 — long solid floor, two narrow cuts, three palms spaced so he
      // meets the first cluster alone with the whole cycle to watch
      lv.ground.addAll([
        [-1150.0, 560.0],
        [700.0, 1300.0],
        [1440.0, 2040.0],
        [2180.0, 2800.0],
      ]);
      lv.water.addAll([
        [560.0, 700.0],
        [1300.0, 1440.0],
        [2040.0, 2180.0],
      ]);
      lv.platforms.addAll([
        [800.0, 440.0, 140.0],
        [1560.0, 430.0, 140.0],
        [2300.0, 440.0, 140.0],
      ]);
      lv.crates.addAll([const Offset(470, 410), const Offset(1800, 410)]);
      lv.crateKind.addAll([0, 2]);
      lv.insects.addAll([
        const Offset(900, 542),
        const Offset(1200, 542),
        const Offset(1700, 542),
        const Offset(2450, 542),
      ]);
      lv.insectKind.addAll([0, 1, 0, 0]);
      lv.drops.addAll([
        [880.0, 0.0],
        [1620.0, 1.4],
        [2380.0, 2.6],
      ]);
      lv.endX = 2800.0;
      break;
    case 1:
      // مرحلة 2 — the grove thickens: five cuts, and a palm over each landing
      // so the place he lands is the place he has to look up from
      lv.ground.addAll([
        [-1150.0, 480.0],
        [620.0, 1100.0],
        [1240.0, 1720.0],
        [1860.0, 2340.0],
        [2480.0, 2960.0],
      ]);
      lv.water.addAll([
        [480.0, 620.0],
        [1100.0, 1240.0],
        [1720.0, 1860.0],
        [2340.0, 2480.0],
      ]);
      lv.platforms.addAll([
        [720.0, 435.0, 120.0],
        [1340.0, 430.0, 120.0],
        [1960.0, 435.0, 120.0],
        [2580.0, 430.0, 120.0],
      ]);
      lv.crates.addAll([const Offset(390, 410), const Offset(1600, 410)]);
      lv.crateKind.addAll([2, 0]);
      lv.insects.addAll([
        const Offset(820, 542),
        const Offset(1320, 542),
        const Offset(1500, 520),
        const Offset(2100, 542),
        const Offset(2700, 542),
      ]);
      lv.insectKind.addAll([1, 0, 2, 0, 1]);
      lv.drops.addAll([
        [700.0, 0.0],
        [1300.0, 1.9],
        [1900.0, 0.9],
        [2600.0, 2.7],
      ]);
      lv.endX = 2960.0;
      break;
    default:
      // مرحلة 3 — the deep grove: six cuts, palms close enough that the air is
      // never clear for long, and a raised stair over the middle
      lv.ground.addAll([
        [-1150.0, 440.0],
        [580.0, 940.0],
        [1080.0, 1440.0],
        [1580.0, 1940.0],
        [2080.0, 2440.0],
        [2580.0, 3200.0],
      ]);
      lv.water.addAll([
        [440.0, 580.0],
        [940.0, 1080.0],
        [1440.0, 1580.0],
        [1940.0, 2080.0],
        [2440.0, 2580.0],
      ]);
      lv.platforms.addAll([
        [700.0, 450.0, 110.0],
        [820.0, 370.0, 110.0],
        [1200.0, 440.0, 110.0],
        [1700.0, 450.0, 110.0],
        [2200.0, 440.0, 110.0],
        [2700.0, 435.0, 110.0],
      ]);
      lv.crates.addAll(
          [const Offset(350, 410), const Offset(880, 220), const Offset(2950, 410)]);
      lv.crateKind.addAll([1, 3, 0]);
      lv.insects.addAll([
        const Offset(780, 542),
        const Offset(1020, 520),
        const Offset(1300, 542),
        const Offset(1800, 542),
        const Offset(2300, 520),
        const Offset(2750, 542),
        const Offset(3050, 542),
      ]);
      lv.insectKind.addAll([0, 2, 1, 0, 2, 1, 0]);
      lv.drops.addAll([
        [660.0, 0.0],
        [1160.0, 1.1],
        [1660.0, 2.2],
        [2160.0, 0.6],
        [2660.0, 1.7],
        [2900.0, 2.9],
      ]);
      lv.endX = 3200.0;
      break;
  }
}

// The fire's cycle, in seconds. Smoke is the warning, flame is the only beat
// that can hurt him, and the ash is the floor he can cross. Every patch runs
// the same cycle, so learning one patch teaches every patch.
const double _fireCycle = 3.8;
const double _fireSmoke = 1.1;
const double _fireFlame = 1.0;
// النخل's own hazard: a date cluster that drops out of the fronds. The frond
// shakes for a beat before it lets go, the cluster falls fast, then it lies in
// a heap on the ground for a beat before the frond pulls it back up. One cycle
// for every palm, so learning one palm teaches the grove.
const double _dropCycle = 3.6;
const double _dropShake = 1.3;
const double _dropFall = 0.30;
const double _dropRest = 1.05;
// 0 shaking, 1 falling, 2 heap on the ground, 3 gone
int _dropPhase(double t, double off) {
  final q = (t + off) % _dropCycle;
  if (q < _dropShake) return 0;
  if (q < _dropShake + _dropFall) return 1;
  if (q < _dropShake + _dropFall + _dropRest) return 2;
  return 3;
}

// 0 smoking, 1 burning, 2 ash
int _firePhase(double t, double off) {
  final q = (t + off) % _fireCycle;
  if (q < _fireSmoke) return 0;
  if (q < _fireSmoke + _fireFlame) return 1;
  return 2;
}

// الجرن — the threshing yard. No planks and no long water: the ground is dry
// and solid, and what makes it its own land is the straw fires that flare up
// on the yard floor. Each patch smokes before it burns and lies as ash after,
// so the way through is to watch one cycle and then run on the ash.
void _granLayout(Level lv) {
  if (lv.index % fieldLevelCount > 2) {
    _generatedLayout(lv);
    return;
  }
  switch (lv.index % fieldLevelCount) {
    case 0:
      // مرحلة 1 — wide open floor, two narrow cuts, three straw fires spaced
      // so he meets the first one alone on flat ground with nothing else moving
      lv.ground.addAll([
        [-1150.0, 520.0],
        [660.0, 1240.0],
        [1380.0, 1980.0],
        [2120.0, 2760.0],
      ]);
      lv.water.addAll([
        [520.0, 660.0],
        [1240.0, 1380.0],
        [1980.0, 2120.0],
      ]);
      lv.platforms.addAll([
        [760.0, 440.0, 140.0],
        [1480.0, 430.0, 140.0],
        [2200.0, 440.0, 140.0],
      ]);
      lv.crates.addAll([const Offset(430, 410), const Offset(1700, 410)]);
      lv.crateKind.addAll([0, 2]);
      // the first one sits alone on open floor after the first cut, with
      // nothing else moving near it, so meeting it is a lesson and not a death
      lv.fires.addAll([
        [780.0, 46.0, 0.0],
        [1600.0, 46.0, 1.27],
        [2400.0, 46.0, 2.53],
      ]);
      lv.insects.addAll([
        const Offset(900, 542),
        const Offset(1150, 542),
        const Offset(1600, 542),
        const Offset(2400, 542),
      ]);
      lv.insectKind.addAll([0, 1, 0, 0]);
      lv.endX = 2760.0;
      break;
    case 1:
      // مرحلة 2 — the yard narrows: shorter runs between the cuts, a fire on
      // the far side of each landing so he lands and reads it before moving
      lv.ground.addAll([
        [-1150.0, 460.0],
        [600.0, 1080.0],
        [1220.0, 1700.0],
        [1840.0, 2320.0],
        [2460.0, 2960.0],
      ]);
      lv.water.addAll([
        [460.0, 600.0],
        [1080.0, 1220.0],
        [1700.0, 1840.0],
        [2320.0, 2460.0],
      ]);
      lv.platforms.addAll([
        [700.0, 435.0, 120.0],
        [1320.0, 430.0, 120.0],
        [1940.0, 435.0, 120.0],
        [2600.0, 430.0, 120.0],
      ]);
      lv.crates.addAll([const Offset(380, 410), const Offset(1560, 410)]);
      lv.crateKind.addAll([2, 0]);
      lv.fires.addAll([
        [760.0, 44.0, 0.0],
        [1400.0, 44.0, 1.9],
        [2000.0, 44.0, 0.95],
        [2700.0, 44.0, 2.85],
      ]);
      lv.insects.addAll([
        const Offset(800, 542),
        const Offset(1300, 542),
        const Offset(1450, 520),
        const Offset(2050, 542),
        const Offset(2700, 542),
      ]);
      lv.insectKind.addAll([1, 0, 2, 0, 1]);
      lv.endX = 2960.0;
      break;
    default:
      // مرحلة 3 — the long yard: a raised stair over the middle cut, fires on
      // both landings of every cut, and flyers over the open floor
      lv.ground.addAll([
        [-1150.0, 420.0],
        [560.0, 900.0],
        [1040.0, 1380.0],
        [1520.0, 1860.0],
        [2000.0, 2340.0],
        [2480.0, 3200.0],
      ]);
      lv.water.addAll([
        [420.0, 560.0],
        [900.0, 1040.0],
        [1380.0, 1520.0],
        [1860.0, 2000.0],
        [2340.0, 2480.0],
      ]);
      lv.platforms.addAll([
        [700.0, 450.0, 110.0],
        [820.0, 370.0, 110.0],
        [1180.0, 440.0, 110.0],
        [1660.0, 450.0, 110.0],
        [2140.0, 440.0, 110.0],
        [2620.0, 435.0, 110.0],
      ]);
      lv.crates.addAll([const Offset(340, 410), const Offset(860, 220), const Offset(2900, 410)]);
      lv.crateKind.addAll([1, 3, 0]);
      lv.fires.addAll([
        [700.0, 40.0, 0.0],
        [1150.0, 40.0, 1.5],
        [1650.0, 40.0, 3.0],
        [2150.0, 40.0, 0.75],
        [2800.0, 40.0, 2.25],
      ]);
      lv.insects.addAll([
        const Offset(760, 542),
        const Offset(1000, 520),
        const Offset(1300, 542),
        const Offset(1750, 542),
        const Offset(2200, 520),
        const Offset(2700, 542),
        const Offset(3000, 542),
      ]);
      lv.insectKind.addAll([0, 2, 1, 0, 2, 1, 0]);
      lv.endX = 3200.0;
      break;
  }
}

void _canalLayout(Level lv) {
  const y = 560.0;
  if (lv.index % fieldLevelCount > 2) {
    _generatedLayout(lv);
    return;
  }
  switch (lv.index % fieldLevelCount) {
    case 0:
      // مرحلة 1 — two wide crossings, four planks each, banks long enough to
      // build up speed and see the whole line before stepping on it
      lv.ground.addAll([
        [-1150.0, 420.0],
        [900.0, 1400.0],
        [1900.0, 2500.0],
      ]);
      lv.water.addAll([
        [420.0, 900.0],
        [1400.0, 1900.0],
      ]);
      _planksAcross(lv, 420.0, 900.0, 4);
      _planksAcross(lv, 1400.0, 1900.0, 5);
      lv.crates.addAll([const Offset(150, 410)]);
      lv.crateKind.addAll([0]);
      lv.insects.addAll([
        const Offset(1050, 542),
        const Offset(2150, 542),
      ]);
      lv.insectKind.addAll([0, 0]);
      lv.endX = 2500.0;
      break;
    case 1:
      // مرحلة 2 — three crossings, and the middle one is longer than the
      // plank line can be crossed in one go, so he has to time the second half
      lv.ground.addAll([
        [-1150.0, 300.0],
        [700.0, 1000.0],
        [1500.0, 1800.0],
        [2200.0, 2600.0],
      ]);
      lv.water.addAll([
        [300.0, 700.0],
        [1000.0, 1500.0],
        [1800.0, 2200.0],
      ]);
      _planksAcross(lv, 300.0, 700.0, 3);
      _planksAcross(lv, 1000.0, 1500.0, 4);
      _planksAcross(lv, 1800.0, 2200.0, 3);
      lv.insects.addAll([
        const Offset(820, 542),
        const Offset(1620, 542),
        const Offset(2380, 542),
      ]);
      lv.insectKind.addAll([1, 0, 0]);
      lv.endX = 2600.0;
      break;
    default:
      // مرحلة 3 — the long one: five planks on the first crossing, a raised
      // platform in the middle of the second so the line can be broken in two,
      // and three on the last
      lv.ground.addAll([
        [-1150.0, 260.0],
        [820.0, 1100.0],
        [1700.0, 2100.0],
        [2500.0, 2900.0],
      ]);
      lv.water.addAll([
        [260.0, 820.0],
        [1100.0, 1700.0],
        [2100.0, 2500.0],
      ]);
      _planksAcross(lv, 260.0, 820.0, 5);
      _planksAcross(lv, 1100.0, 1700.0, 5);
      _planksAcross(lv, 2100.0, 2500.0, 4);
      lv.crates.addAll([const Offset(940, 410), const Offset(1900, 410)]);
      lv.crateKind.addAll([1, 0]);
      lv.insects.addAll([
        const Offset(900, 542),
        const Offset(1800, 542),
        const Offset(2650, 542),
      ]);
      lv.insectKind.addAll([0, 2, 0]);
      lv.endX = 2900.0;
      break;
  }
}

class CharSpec {
  final String name, trait;
  final int price;
  final Color robe, sash, skin;
  final double speedMul, reachMul;
  final int hearts;
  // silhouette: height, build, headwear and what they carry are what make two
  // people readable apart at the size they are drawn on a phone
  final double hScale, wScale;
  final int head; // 0 taqibi, 1 turban, 2 scarf, 3 child hair, 4 tarboosh
  final int carry; // the prop: 0 nothing, 1 stick, 2 bucket, 3 head basket, 4 melon, 5 sling, 6 cane
  // what they strike with, in the hand that swings: 0 hoe, 1 stick, 2 paddle,
  // 3 mallet, 4 staff. One mechanic, one reach, one timing; only the shape
  // changes, so the shop card, the idle pose and the swing all show the same
  // weapon and it never lies about what the strike does.
  final int weapon;
  // 10, 11 and 12 are the thrown props: the melon, the water pot and the
  // bucket. Those three characters throw what they carry instead of swinging
  // it, and everyone else swings.
  bool get thrower => weapon >= 10;
  final int beard; // 0 none, 1 moustache, 2 full beard
  final bool longDress;
  final bool child; // rounder cheeks, bigger eyes, short body
  final bool old; // lined brow, softer lid
  final bool woman; // narrower shoulders, longer flared dress, softer jaw
  final Color hair;
  // ability: every one of these is a lever on a system the game already has,
  // so it is felt in the first seconds of a level and cannot rot
  final String ab; // the word the HUD shows
  final double magnetMul; // how far قش is pulled in
  final double streakMul; // how long the pickup chain stays alive
  final double jumpMul;
  final double wadeMul; // how long he is slow climbing out of a canal
  final bool crateTouch; // breaks crates by walking into them
  final int startPower; // -1 none, else a power-up he starts the level with
  final int outfit; // 0 galabeya, 1 shirt and trousers, 2 cloak, 3 tunic
  final int feet; // 0 bare, 1 sandals, 2 boots
  final double stoop; // forward lean, for the old man
  const CharSpec(this.name, this.trait, this.price, this.robe, this.sash,
      this.skin, this.speedMul, this.reachMul, this.hearts,
      {this.hScale = 1.0,
      this.wScale = 1.0,
      this.head = 0,
      this.carry = 0,
      this.weapon = 1,
      this.beard = 1,
      this.longDress = true,
      this.child = false,
      this.old = false,
      this.woman = false,
      this.hair = const Color(0xFF2A1B12),
      this.ab = 'متوازن',
      this.magnetMul = 1.0,
      this.streakMul = 1.0,
      this.jumpMul = 1.0,
      this.wadeMul = 1.0,
      this.crateTouch = false,
      this.startPower = -1,
      this.outfit = 0,
      this.feet = 0,
      this.stoop = 0});
}

// prices climb 15, 25, 40, 50, 60, 70, 80, 90, 110 so the first two are one
// short session away and the top of the ladder is a long save
const List<CharSpec> cast = [
  CharSpec('جعيدي', 'مفيش ميزة ولا عيب، وقلبه تلاتة', 0, Color(0xFFFDF7EB),
      Color(0xFFE63D33), Color(0xFFD99E6B), 1.0, 1.0, 3,
      ab: 'متوازن', weapon: 0),
  CharSpec('حمدي الشاطر', 'أسرع من جعيدي، وبيرمي السطل', 15, Color(0xFF9CC3E8),
      Color(0xFF2C6FD1), Color(0xFFD99E6B), 1.18, 1.0, 3,
      hScale: 1.06, wScale: 0.88, head: 5, carry: 7, beard: 0, weapon: 12,
      outfit: 1, feet: 1, hair: Color(0xFF241812), ab: 'سرعة'),
  CharSpec('عم صابر', 'قلبه زيادة، وبيطلع من الترعة على طول', 40, Color(0xFFD9CFB4),
      Color(0xFF3C7A46), Color(0xFFC98B57), 0.9, 1.0, 4,
      hScale: 0.84, wScale: 1.14, head: 1, carry: 1, beard: 2, old: true,
      weapon: 4, outfit: 2, feet: 1, stoop: 0.10, hair: Color(0xFFF2EDE4),
      ab: 'عصاية', wadeMul: 0.3),
  CharSpec('ست أمينة', 'شوطتها أطول، بتوصل أبعد', 80, Color(0xFFF6E7D8),
      Color(0xFFB3508C), Color(0xFFD99E6B), 1.0, 1.4, 3,
      wScale: 0.96, head: 2, carry: 2, beard: 0, woman: true, ab: 'مدى',
      weapon: 11),
  CharSpec('نور', 'بتشد القش من بعيد، بس قلبها ضعيف', 130, Color(0xFFF8DDE8),
      Color(0xFFC64B7D), Color(0xFFE0AC7C), 1.26, 0.95, 2,
      hScale: 0.66, wScale: 0.86, head: 3, carry: 5, beard: 0, child: true,
      weapon: 5, longDress: false, hair: Color(0xFF3A2418), ab: 'مغناطيس',
      magnetMul: 2.1),
  CharSpec('رجب الطويل', 'طول إيده، بيوصل من بعيد خالص', 190, Color(0xFFE7E1CF),
      Color(0xFF2F5F8F), Color(0xFFB87F4F), 0.95, 1.5, 3,
      hScale: 1.18, wScale: 0.78, head: 6, carry: 8, beard: 1,
      outfit: 3, feet: 0, hair: Color(0xFF3A2418), weapon: 7, ab: 'مدى'),
  CharSpec('الست فاطمة', 'السلسلة بتفضل شغالة معاها أطول', 260,
      Color(0xFFEFE3D0), Color(0xFF9B4A2F), Color(0xFFD99E6B), 0.86, 1.1, 4,
      hScale: 1.06, head: 2, carry: 3, beard: 0, woman: true, weapon: 9,
      ab: 'سلسلة', streakMul: 2.0),
  CharSpec('حسن البطيخ', 'بيكسر الصناديق بجسمه من غير شطبة', 340,
      Color(0xFFDCEBD6), Color(0xFF2F6B34), Color(0xFFB87F4F), 0.82, 1.0, 5,
      hScale: 0.97, wScale: 1.28, head: 6, carry: 4, beard: 1, ab: 'صندوق',
      weapon: 10, crateTouch: true),
  CharSpec('توحه', 'أسرع واحد وبينط عالي، وقلبه صغير', 430, Color(0xFFF3E2C4),
      Color(0xFFD0762B), Color(0xFFE0AC7C), 1.3, 0.9, 2,
      hScale: 0.72, wScale: 0.9, head: 3, carry: 5, beard: 0, child: true,
      weapon: 6, longDress: false, hair: Color(0xFF2A1B12), ab: 'قفزة',
      jumpMul: 1.16),
  CharSpec('العمدة', 'بيبدأ المرحلة بقوة، وبيمشي بشويش', 540, Color(0xFFEFE6D2),
      Color(0xFF5B3A7E), Color(0xFFC98B57), 0.85, 1.2, 5,
      hScale: 1.04, wScale: 1.2, head: 4, carry: 6, beard: 2, old: true,
      weapon: 8, hair: Color(0xFFB9B0A2), ab: 'بداية قوية', startPower: 1),
];

// A beetle's shell, left behind when he stomps one. Standing still it can be
// kicked; moving, it bowls over every bug in its way and hurts him if he walks
// into it. Mario's rule, in our field.
class _Shell {
  double x, y;
  double vx = 0;
  double spin = 0;
  double age = 0;
  bool dead = false;
  _Shell(this.x, this.y);
}

// A thrown fireball: it flies level, and whatever it touches is done.
class _Shot {
  double x, y, vx;
  bool dead = false;
  _Shot(this.x, this.y, this.vx);
}

class _Pickup {
  double x, y, vy;
  double vx;
  final int kind;
  bool dead = false;
  _Pickup(this.x, this.y, this.vy, this.kind, [this.vx = 0]);
}

// ---------------------------------------------------------------- game
class _Spark {
  double x, y, vx, vy, life, size;
  final double maxLife;
  final int kind; // 0 dust dot, 1 splinter, 2 water drop
  final Color color;
  _Spark(this.x, this.y, this.vx, this.vy, this.life, this.size, this.kind, this.color)
      : maxLife = life;
}

/// Which card shape the shop draws: 0 the current one, 1 the collectible card,
/// 2 the player card. The two new shapes are on trial until he picks one.
int shopCardStyle = 1;

class GeidiGame extends FlameGame {
  late Level level;
  int levelIndex = 0;
  int land = 0; // 0 الحقل, 1 الترعة
  // The last level of the last land ends the story. It does not loop back
  // into the same land the way every other level does.
  bool ended = false;
  void Function()? onEnded;
  // the file is only read once the game attaches, after the page has already
  // been built; the page rebuilds on this so the shop never shows a stale 0
  void Function()? onReady;
  bool get isFinalLevel =>
      land == landNames.length - 1 && levelIndex == fieldLevelCount - 1;
  double t = 0;
  // how much of the screen the phone keeps for itself: the notch at the top and
  // the gesture bar at the bottom. The tray and the HUD keep clear of both.
  double insetTop = 0, insetBottom = 0;
  // one number for the sway of an insect: the sprite, the hitbox and the
  // movement all read it, so a bug can never be drawn somewhere it cannot hurt

  // hero
  double hx = 120, hy = 560, vx = 0, vy = 0;
  double lastSafeX = 120; // the last ground he stood on, for a fall in the canal
  bool onGround = false, facingRight = true, frozen = false;
  double swing = 0, swingCd = 0, coyote = 0, jumpBuf = 0, invuln = 0;
  int hearts = 3, straw = 0;
  // Mario's damage model: big and small. A hit while big only shrinks him; a
  // hit while small costs a life.
  bool big = false;
  bool flower = false; // he can throw while he wears it
  int lives = 3;
  // how long the death beat lasts before the level carries on by itself, and
  // how long the heart he lost keeps blinking in the corner
  double deathT = 0;
  double heartBlink = 0;
  double checkpointX = 120;
  // where he comes back after a death: two steps behind where he fell, never
  // the top of the level
  double respawnX = 120;
  final Set<int> blockUsed = {};
  final Map<int, double> blockBump = {};

  // ---------------------------------------------------------------- the boss
  // The land's own fight, standing between him and the flag.
  int bossHp = 0, bossMaxHp = 3;
  double bossX = 0, bossVx = 0, bossT = 0, bossFlash = 0, bossDownT = 0;
  double bossY = 0; // the flying boss's height; 0 means it stands on the ground
  int bossPhase = 0, bossFace = -1;
  bool bossDown = false;
  bool bossSting = false; // the sting has already landed this cycle
  int bossVariant = 0; // which of the land boss's forms is drawn
  // the beat when the thing can actually be hurt: the beetle after it has
  // spent itself, النداهة while the call has stopped
  bool get bossOpen =>
      level.bossKind == 1 ? bossPhase == 1 : bossPhase == 3;
  // A fight is announced before it starts: a red warning holds the screen for
  // a beat, then the thing comes up out of the ground. Nothing can be hit
  // until it is standing, and one line says how to hit it for a few seconds.
  double bossIntroT = 0, bossEntryT = 0, bossHintT = 0;
  bool bossArose = false;
  int ownedMask = 1, charIndex = 0;

  CharSpec get me => cast[charIndex];
  bool owns(int i) => (ownedMask & (1 << i)) != 0;

  // returns true when the tap did something (bought or switched)
  bool buy(int i) {
    if (i < 0 || i >= cast.length) return false;
    if (owns(i)) {
      charIndex = i;
      hearts = me.hearts;
      Save.write(charIndex: charIndex);
      Save.flush();
      return true;
    }
    if (straw < cast[i].price) return false;
    straw -= cast[i].price;
    ownedMask |= 1 << i;
    charIndex = i;
    hearts = me.hearts;
    Save.write(straw: straw, owned: ownedMask, charIndex: charIndex);
    Save.flush();
    return true;
  }

  bool left = false, right = false, jumpHeld = false, attackHeld = false;
  // ?ctl=old keeps the snap controls so he can feel the difference in one
  // session; the ramp is the default
  bool oldControls = false;
  double analog = 0;            // -1..1 from the thumbstick, magnitude is speed
  Offset stickKnob = Offset.zero;
  int? stickId; // the pointer that owns the stick
  Offset stickOrigin = Offset.zero; // where that thumb landed
  bool prevJump = false, prevAttack = false;

  // scene
  final Set<int> eaten = {};
  final Set<int> killed = {};
  final Set<int> opened = {};
  final Map<int, double> crateHit = {};
  final List<_Pickup> pickups = [];
  final List<_Shot> shots = [];
  final List<_Shell> shells = [];
  int powerKind = -1;
  double powerT = 0;
  // what the last power-up does, said in his words for a moment after he takes it
  String tipText = '';
  double tipT = 0;
  double camX = 0;
  // the backdrop (sky, hills, palms, cane, ground, canals, platforms) never
  // changes within a level, so it is recorded once into a picture covering a
  // band of world width and blitted each frame. Rebuilt only when the camera
  // leaves the band, which is every second or two of running.
  ui.Picture? _bgPic;
  double _bgBandStart = double.negativeInfinity;
  double _bgCamY = 0;
  double _viewX = 0; // where the backdrop helpers think the camera is
  double _viewW = 1280;
  static const double _bandW = 2560;
  bool finished = false;
  // ---- the pole at the end of a level
  // He runs to it, takes it with both hands, slides down it and drops into the
  // hole at its foot. The card waits for the drop: a level should end with
  // something he did, not with the screen cutting away from him.
  // 0 playing, 1 running to the pole, 2 the grip, 3 down the pole, 4 into the
  // hole, 5 done (the card is up)
  int endPhase = 0;
  double endT = 0;
  double endFromY = 0;
  double endToY = 0;
  bool dead = false; // he is down: nothing moves and the level cannot be passed
  double dieAt = -1; // verification hook: die this many seconds into the level
  double abPulse = 0; // the HUD ability chip flashes when the ability fires
  String banner = '';
  double bannerT = 0;

  // feel: particles, screen nudge, straw streak, crate shake, shout pacing
  final List<_Spark> sparks = [];
  // a prop landing on a bug leaves a ring and a few spokes for a fifth of a
  // second: at gameplay size the flattened bug alone can read as "it walked
  // off", and a hit has to be a thing he sees happen
  final List<List<double>> hitFx = [];
  double shake = 0, shakeAmp = 0, hitStop = 0;
  int streak = 0;
  double streakT = 0, streakPop = 0;
  double shoutCd = 0, splashCd = 0;
  double wadeT = 0; // canal: he wades out slowly, no heart lost
  final Map<int, double> insOff = {};
  // which way each bug is walking in its patrol, so it turns instead of drifting
  final Map<int, double> insDir = {};
  // a per-bug animation clock: it only runs while the bug is actually moving,
  // and it runs faster the faster the bug goes, so the legs and the ground
  // agree with each other
  final Map<int, double> insAnim = {};
  // how far through a turn the bug is, 0 = walking, 1 = just started turning
  final Map<int, double> insTurn = {};
  // the hopper's own clock: it hops, lands, waits, hops again
  final Map<int, double> insHop = {};
  // the walking clock the draw code reads: it stops when the bug stops
  double _gait = 0;
  // each bug's own fixed seed: its pace, its stretch of ground, its clock
  final Map<int, double> insSeed = {};
  // idle pauses: time left in this one, and time until the next
  final Map<int, double> insWait = {};
  final Map<int, double> insNextIdle = {};
  // it noticed him: time left frozen and looking at him; then it keeps clear
  final Map<int, double> insAlert = {};
  final Map<int, double> insCalm = {};
  // how far above the ground and off to the side the update put each bug this
  // step: the draw reads these instead of recomputing its own wobble, which is
  // how a bug used to be drawn somewhere it could not hurt
  final Map<int, double> insLift = {};
  final Map<int, double> insWobX = {};
  // a stomped bug is flattened for a moment before it goes
  final Map<int, double> insSquash = {};

  bool _autoWalk = false;
  bool paused = false;
  // land 2's planks: when he first stood on one, and when it dropped
  final Map<int, double> plankAge = {};
  final Map<int, double> plankGone = {};
  // how long he has been standing still in soft sand
  double sinkT = 0;
  static const double _plankGive = 0.8;
  static const double _plankBack = 3.5;

  final Map<String, AudioPlayer> _sfx = {};
  AudioPlayer? _music;
  bool _audioReady = false;
  static bool audioEnabled = true;

  static const double groundY = 560;
  static const double designW = 1280;
  static const double designH = 720;

  // Audio hygiene. The old code gave every sound one player and stopped it
  // before every replay, so a run of قش restarted the same clip every 0.27 s and
  // three sounds sat on top of each other. Now: a retrigger gap per sound, a cap
  // on how many one-shots may be alive together, one voice line at a time with
  // its own gap, effects ducked while the voice talks, and a clean stop when a
  // screen opens or a level restarts.
  final Map<String, double> _lastAt = {};
  // one player per sound, loaded once and reused: a new trigger seeks it back to
  // the top instead of building a new source, and while a clip is still
  // sounding a second trigger is dropped rather than restarted. A run of قش is
  // then one coin sound, not six restarts fighting each other.
  final Map<String, double> _busyUntil = {};
  final Set<String> _loaded = {};
  double _voiceBusy = 0;
  String _voiceNow = '';
  static const Set<String> _restartOk = {'win', 'hurt', 'straw'};
  // What may be dropped and what may not. A hurt or a stomp is feedback about
  // something that just happened to him, so it always sounds; a pickup in a
  // burst is the one that can wait. This is the difference between a hit that
  // reads as a hit and a wall of sound where nothing does.
  static const Map<String, int> _sfxPri = {
    'straw': 0, 'jump': 1, 'hoe': 1, 'stomp': 3, 'hurt': 3, 'win': 3,
  };
  // the voice line that is sounding right now, so a more important one can cut
  // it off instead of talking over it
  AudioPlayer? _voicePlayer;
  static const double _musicVol = 0.30;
  static const double _musicDuck = 0.20;

  static const Map<String, double> _clipLen = {
    'jump': 0.79, 'hoe': 0.31, 'straw': 1.00, 'stomp': 0.23, 'hurt': 0.86, 'win': 2.19,
    'voice_jump': 0.62, 'voice_attack': 0.83, 'voice_straw': 0.44, 'voice_stomp': 0.31,
    'voice_win': 0.83, 'voice_milestone': 1.35,
  };
  static const Map<String, double> _gap = {
    'straw': 0.11, 'stomp': 0.10, 'hoe': 0.13, 'jump': 0.16, 'hurt': 0.7, 'win': 1.2,
  };
  static const Map<String, double> _voiceGap = {
    'voice_straw': 3.4, 'voice_jump': 2.4, 'voice_attack': 2.8,
    'voice_stomp': 1.8, 'voice_milestone': 6.0, 'voice_win': 1.5,
  };
  static const Map<String, int> _voicePri = {
    'voice_straw': 0, 'voice_jump': 1, 'voice_attack': 1, 'voice_stomp': 1,
    'voice_milestone': 2, 'voice_win': 3,
  };

  void _resetBoss() {
    final l = level;
    bossHp = l.boss ? l.bossHp : 0;
    bossMaxHp = l.boss ? l.bossHp : 3;
    bossX = l.bossX;
    bossVx = 0;
    bossT = 0;
    bossFlash = 0;
    bossDownT = 0;
    bossPhase = l.boss ? -1 : 0;
    bossFace = -1;
    bossDown = false;
    bossSting = false;
    bossY = 0;
    // the bat's collar was his pick for النخل; every other boss wears the crown
    bossVariant = l.bossKind == 3 ? 2 : 0;
    bossIntroT = 0;
    bossEntryT = 0;
    bossHintT = l.boss ? 6.5 : 0;
    bossArose = !l.boss;
  }

  @override
  Future<void> onLoad() async {
    _autoWalk = Uri.base.queryParameters['auto'] == '1';
    oldControls = Uri.base.queryParameters['ctl'] == 'old';
    level = buildLevel(levelIndex, land);
    _resetBoss();
    // what he earned last time: straw, the cast he bought, the one he picked
    straw = Save.straw;
    ownedMask = Save.ownedMask;
    charIndex = Save.charIndex;
    hearts = me.hearts;
    if (!_autoWalk && levelIndex == 0 && (demoRequested || !Save.seenDemo)) {
      demoRequested = false;
      _beginDemo();
    }
    onReady?.call();
  }

  /// Nothing audio is touched until he actually touches the game. Opening the
  /// page should cost the engine and the game code and nothing else: the music
  /// and the sounds are fetched on the first tap, which is the first moment
  /// they can be heard anyway.
  void wakeAudio() {
    if (!audioEnabled || _audioReady) return;
    try {
      for (final n in ['jump', 'hoe', 'straw', 'stomp', 'hurt', 'win']) {
        _sfx[n] = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
      }
    } catch (_) {
      // no audio on this phone: the game plays on, silently
      audioEnabled = false;
      return;
    }
    for (final n in [
      'voice_jump',
      'voice_attack',
      'voice_straw',
      'voice_stomp',
      'voice_win',
      'voice_milestone'
    ]) {
      _sfx[n] = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
    }
    _audioReady = true;
    _startMusic();
  }

  // ---------------------------------------------------------------- music
  // One loop under the level. The switch lives in the pause panel and in the
  // save file, so it stays off until he turns it back on.
  void _startMusic() {
    if (!Save.musicOn) return;
    _music ??= AudioPlayer()..setReleaseMode(ReleaseMode.loop);
    _music!.play(AssetSource('music/desert_mystic.ogg'), volume: _musicVol);
  }

  bool _audioGone = false;

  /// Frees every player and the recorded backdrop. Called when the game leaves
  /// the widget tree and again when the page is disposed, so a level can never
  /// keep playing over the home screen or leave twelve players behind.
  void disposeAudio() {
    if (_audioGone) return;
    _audioGone = true;
    for (final p in _sfx.values) {
      try {
        p.stop();
      } catch (_) {}
      try {
        p.dispose();
      } catch (_) {}
    }
    _sfx.clear();
    final m = _music;
    _music = null;
    if (m != null) {
      try {
        m.stop();
      } catch (_) {}
      try {
        m.dispose();
      } catch (_) {}
    }
    _audioReady = false;
  }

  @override
  void onRemove() {
    disposeAudio();
    _bgPic?.dispose();
    _bgPic = null;
    super.onRemove();
  }

  /// Music steps back under a voice line and comes back when it ends, so the
  /// words are never competing with the loop or with a wall of effects.
  void _setMusicVolume(double v) {
    try {
      _music?.setVolume(v);
    } catch (_) {}
  }

  void setSound(bool on) {
    Save.write(music: on);
    Save.flush();
    if (on) {
      _startMusic();
    } else {
      _music?.pause();
    }
  }

  void pauseMusic() => _music?.pause();
  void resumeMusic() {
    if (Save.musicOn) _music?.resume();
  }
  void stopMusic() => _music?.stop();

  /// Everything silent, now. Used when a level restarts or a screen opens over
  /// the game, so nothing keeps playing under a banner or a menu.
  void stopAllAudio() {
    _voiceBusy = 0;
    _voiceNow = '';
    _busyUntil.clear();
    _lastAt.clear();
    for (final p in _sfx.values) {
      try {
        p.stop();
      } catch (_) {}
    }
  }

  Future<void> _play(String name, [double volume = 0.9]) async {
    if (!_audioReady) return;
    if (!Save.musicOn) return;
    final p = _sfx[name];
    if (p == null) return;
    final pri = _sfxPri[name] ?? 1;
    final gap = _gap[name] ?? 0.08;
    if (t - (_lastAt[name] ?? -99) < gap) return; // same sound retriggered too soon
    final len = _clipLen[name] ?? 0.5;
    // still sounding and not a "you did something" cue: drop it, do not restart
    if (!_restartOk.contains(name) && t < (_busyUntil[name] ?? -99)) return;
    // how many one-shots are in the air, and which of them may be dropped
    final live = <String>[];
    for (final e in _busyUntil.entries) {
      if (e.value > t) live.add(e.key);
    }
    if (pri < 3) {
      // low priority: two at a time is already a crowd, and a high-priority
      // sound already in the air means this one waits
      if (live.length >= 2) return;
      for (final n in live) {
        if ((_sfxPri[n] ?? 1) >= 3) return;
      }
    } else if (live.length >= 2) {
      // high priority: make room by stopping the oldest low-priority sound
      String? victim;
      var oldest = double.infinity;
      for (final n in live) {
        if ((_sfxPri[n] ?? 1) >= 3) continue;
        final at = _lastAt[n] ?? 0;
        if (at < oldest) {
          oldest = at;
          victim = n;
        }
      }
      if (victim != null) {
        _busyUntil.remove(victim);
        try {
          _sfx[victim]?.stop();
        } catch (_) {}
      }
    }
    _lastAt[name] = t;
    // a sound that is allowed to restart only holds its slot briefly, or one
    // coin would block the mixer for the length of its whole clip
    _busyUntil[name] = t + (_restartOk.contains(name) ? math.min(len, 0.3) : len);
    // headroom: effects sit under the music rather than on top of it, and they
    // step back further while a voice line is talking
    final ducked = (_voiceBusy > t ? volume * 0.40 : volume * 0.72);
    try {
      if (!_loaded.contains(name)) {
        await p.play(AssetSource('sfx/$name.ogg'), volume: ducked);
        _loaded.add(name);
      } else {
        await p.stop();
        await p.setVolume(ducked);
        await p.resume(); // same element rewound: no new decoder mid-run
      }
    } catch (_) {
      try {
        await p.play(AssetSource('sfx/$name.ogg'), volume: ducked);
      } catch (_) {}
    }
  }

  /// The two rules that decide whether a spoken line may start, kept as a pure
  /// function so a test can prove the timing without a speaker: the same line
  /// again too soon, and a less important line cutting in over one that is
  /// still talking.
  @visibleForTesting
  static bool voiceAllowed(String name, double t, Map<String, double> lastAt,
      double busyUntil, String now) {
    final gap = _voiceGap[name] ?? 2.0;
    if (t - (lastAt[name] ?? -99) < gap) return false; // the same line again too soon
    if (busyUntil > t) {
      final mine = _voicePri[name] ?? 0;
      final theirs = _voicePri[now] ?? 0;
      if (mine <= theirs) return false;
    }
    return true;
  }

  @visibleForTesting
  static Map<String, double> get clipLenForTest => _clipLen;

  @visibleForTesting
  static Map<String, double> get voiceGapForTest => _voiceGap;

  @visibleForTesting
  static Map<String, int> get voicePriForTest => _voicePri;

  Future<void> _say(String name) async {
    if (!_audioReady) return;
    if (!Save.musicOn) return;
    final p = _sfx[name];
    if (p == null) return;
    if (!voiceAllowed(name, t, _lastAt, _voiceBusy, _voiceNow)) return;
    // the line this one is replacing has to actually stop: two voices at once
    // is the worst of the muddle, because the words themselves collide
    final prev = _voicePlayer;
    if (prev != null && prev != p) {
      try {
        await prev.stop();
      } catch (_) {}
    }
    _lastAt[name] = t;
    _voiceNow = name;
    _voicePlayer = p;
    _voiceBusy = t + (_clipLen[name] ?? 1.0);
    _setMusicVolume(_musicDuck);
    try {
      if (!_loaded.contains(name)) {
        await p.play(AssetSource('voice/$name.ogg'), volume: 0.9);
        _loaded.add(name);
      } else {
        await p.stop();
        await p.setVolume(0.9);
        await p.resume();
      }
    } catch (_) {
      try {
        await p.play(AssetSource('voice/$name.ogg'), volume: 1.0);
      } catch (_) {}
    }
  }

  // ------------------------------------------------------------ feel
  // Small, cheap effects: every one is a handful of dots on the same frame, no
  // extra widgets and no images, so the frame rate does not move.
  void _spark(double x, double y, double vx, double vy, double life, double size,
      int kind, Color col) {
    if (sparks.length > 150) sparks.removeRange(0, 50);
    sparks.add(_Spark(x, y, vx, vy, life, size, kind, col));
  }

  void _dust(double x, double y, double impact) {
    final n = impact > 700 ? 14 : 10;
    for (var i = 0; i < n; i++) {
      final f = i / (n - 1);
      final dir = f < 0.5 ? -1.0 : 1.0;
      _spark(x + dir * (8 + 22 * (1 - (f - 0.5).abs() * 2)), y - 3 - (i % 3) * 3.0,
          dir * (45 + 70 * (i % 3)), -25.0 - 45.0 * (i % 3),
          0.30 + 0.05 * (i % 3), 4.0 + (i % 3) * 1.6, 0,
          i.isEven ? const Color(0xFFF2E7C4) : const Color(0xFFC9B98A));
    }
  }

  void _splinters(double x, double y, double dir) {
    for (var i = 0; i < 11; i++) {
      final spread = (i - 5) * 8.0;
      _spark(x + spread, y - 24 + (i % 3) * 6.0, dir * (150 + 70 * (i % 4)) + spread,
          -220.0 - 90 * (i % 3), 0.5 + 0.08 * (i % 3), 9.0 + (i % 3) * 3.0, 1,
          i.isEven ? const Color(0xFFE3B778) : const Color(0xFF9C6A33));
    }
  }

  void _splash(double x, double y, int n, double power) {
    for (var i = 0; i < n; i++) {
      final a = math.pi * (0.1 + 0.8 * i / math.max(1, n - 1));
      _spark(x + math.cos(a) * 12, y, math.cos(a) * 90 * power,
          -math.sin(a) * (140 + 130 * power), 0.45 + 0.1 * (i % 3), 5.5, 2,
          i.isEven ? const Color(0xFFBFE9FF) : const Color(0xFF7FC8EE));
    }
  }

  void _sparkle(Offset at) {
    for (var i = 0; i < 4; i++) {
      final a = math.pi * 2 * i / 4 + t;
      _spark(at.dx, at.dy, math.cos(a) * 60, math.sin(a) * 60 - 30, 0.3, 4.2, 0,
          const Color(0xFFFFF0A8));
    }
  }

  // ------------------------------------------------------------ input
  // Controls live in a reserved tray under the game view, so they never sit on
  // the art and are always reachable by a thumb. Hit-tested as circles.
  double get _trayBottom => size.y - insetBottom;

  // the play area is the whole screen: the field, the crops and the water run
  // to the bottom edge, and the controls lie on top of the scene rather than in
  // a strip cut out of it
  Rect _gameRect(Size sz) =>
      Rect.fromLTWH(0, 0, sz.width, sz.height - insetBottom);

  double _bandHeight(Size sz) {
    final portrait = sz.height > sz.width;
    return portrait
        ? (sz.height * 0.205).clamp(138.0, 186.0)
        // landscape: enough for a thumb-sized button, the word under it and a
        // margin that clears the gesture bar, and no more than that - the tray
        // was taking a quarter of the screen for two buttons and a stick
        : (sz.height * 0.21).clamp(88.0, 132.0);
  }

  double _viewWidth(Size sz) => sz.height > sz.width ? 640.0 : 1180.0;

  double _scaleFor(Size sz) => _gameRect(sz).width / _viewWidth(sz);

  double _camYFor(Size sz) {
    // framing is unchanged: the camera still frames the world as if the bottom
    // band were reserved, so the ground line sits above the controls and the
    // scene simply carries on underneath them
    final viewH =
        (sz.height - insetBottom - _bandHeight(sz)) / _scaleFor(sz);
    // landscape: the ground sits a little higher than it used to, because the
    // controls now cover the bottom of the screen and a canal cut below the
    // grass line has to stay in view to be a canal he can judge
    final groundFrac = sz.height > sz.width ? 0.76 : 0.72;
    return groundY - viewH * groundFrac;
  }

  // ------------------------------------------------------------- gestures
  // No buttons on the screen at all. He touches the half he wants to walk
  // toward, swipes up to jump and double-taps to swing. The three rules that
  // make that feel right instead of fighting him:
  //   - a tap never moves him: the walk starts after the touch has been held
  //     for a moment, or the moment the thumb slides sideways, so a tap and a
  //     double-tap cost him nothing,
  //   - a swipe up is a jump and nothing else: once it is read, that touch
  //     stops steering, so a jump cannot drag him sideways,
  //   - a double-tap is one swing, never a swing plus a step.
  // the demonstration: the game plays itself for a few seconds, showing each
  // gesture where a thumb would do it, then hands over where it stopped
  bool demo = false;
  bool demoRequested = false; // the شوف إزاي button on the front door
  double demoT = 0;
  String demoHint = '';
  double demoHintT = 0;
  String _bossHint = '';
  double _bossHintT = 0;
  int demoPhase = 0; // 0 left, 1 right, 2 swipe up, 3 double tap
  double demoPhaseT = 0;
  bool demoJumped = false;
  bool demoStruck = false;
  int? touchId;
  Offset touchStart = Offset.zero;
  Offset touchPos = Offset.zero;
  double touchHeld = 0; // seconds this thumb has been down
  bool touchSwiped = false; // the swipe-up already fired for this touch
  bool touchSlid = false; // the thumb moved sideways, so it is a walk
  double lastTapAt = -10; // game clock of the previous tap
  bool jumpTap = false;
  bool strikeTap = false;
  // the thrown prop: the melon, the pot and the bucket leave the hand in an
  // arc, kill the first bug they touch, and come back to the hand on their own
  // after about three seconds. While it is out he cannot throw again, which is
  // the whole cost of the throw.
  double propOut = 0; // seconds left in the throw, 0 means it is in his hand
  double propX = 0, propY = 0, propVx = 0, propVy = 0;
  bool propBack = false;
  // where the prop has just been, so the eye can follow it: a short trail that
  // fades, and on the way home a warmer one, so the return reads as the prop
  // coming back to him rather than as another throw
  final List<List<double>> propTrail = [];

  // how long a thumb rests before it counts as a walk, and how far it has to
  // slide to count at once
  // how far he drags for full speed, in logical pixels
  static const double _fullTilt = 58.0;
  static const double _slideWalk = 9.0;
  static const double _swipeUp = 34.0;
  static const double _tapLen = 0.28;
  static const double _doubleGap = 0.36;

  void _beginDemo() {
    demo = true;
    demoT = 0;
    demoPhase = 0;
    demoPhaseT = 0;
    demoJumped = false;
    demoStruck = false;
    analog = 0;
    Save.seenDemo = true;
    Save.write(straw: straw, owned: ownedMask, charIndex: charIndex);
    Save.flush();
  }

  // a touch hands him the controls on the spot: the level carries on from
  // exactly where the demonstration had got to
  void _endDemo() {
    if (!demo) return;
    demo = false;
    demoPhase = 0;
    demoPhaseT = 0;
    analog = 0;
    jumpTap = false;
    strikeTap = false;
    lastSafeX = hx;
    checkpointX = hx;
    invuln = math.max(invuln, 1.2);
    Save.seenDemo = true;
    Save.write(straw: straw, owned: ownedMask, charIndex: charIndex);
    Save.flush();
  }

  /// the شوف إزاي button: play the demonstration again, from the top of the
  /// first level, whenever he asks for it
  void replayDemo() {
    startLevel(0);
    _beginDemo();
  }

  // ------------------------------------------------------- the demonstration
  // It plays the level the way a thumb would, and the line it takes is chosen
  // to teach something: it walks, it jumps a canal, it comes down on a bug, and
  // it swings. Each action lights the gesture that causes it.
  void _runDemo(double dt) {
    demoT += dt;
    demoPhaseT += dt;
    invuln = math.max(invuln, 0.8); // a bug cannot end it

    // four beats, one gesture each: left, right, the swipe up, the double tap
    const beats = [2.0, 2.2, 2.4, 2.2];
    // the words that go with the gesture, so the demonstration teaches the
    // hand movement and not only the result
    demoHint = switch (demoPhase) {
      0 => 'حط صباعك واسحبه شمال، وهو بيمشي',
      1 => 'واسحبه يمين، وهو بيمشي الناحية التانية',
      2 => 'واهو رفع صباعه لفوق، فنط',
      _ => 'ودوس مرتين على الشاشة، فضرب',
    };
    switch (demoPhase) {
      case 0:
        analog = -1.0; // a thumb dragged left
        break;
      case 1:
        analog = 1.0; // and dragged right
        break;
      case 2:
        // still walking right, and the jump comes out of the same thumb
        analog = 1.0;
        final overCanal = level.water.any((w) =>
            hx + 150 > w[0] && hx < w[0] + 10 && w[1] > hx);
        if (!demoJumped && onGround && (overCanal || demoPhaseT > 0.85)) {
          jumpTap = true;
          demoJumped = true;
        }
        break;
      case 3:
        analog = 0;
        if (!demoStruck && demoPhaseT > 0.45) {
          strikeTap = true;
          demoStruck = true;
        }
        break;
    }
    if (demoPhaseT > beats[demoPhase]) {
      demoPhase += 1;
      demoPhaseT = 0;
      demoJumped = false;
      demoStruck = false;
      if (demoPhase > 3) _endDemo();
    }
  }

  void _requestJump() {
    if (dead) return;
    jumpTap = true;
  }

  void _requestStrike() {
    if (dead) return;
    strikeTap = true;
  }

  /// The prop leaves his hand in an arc, and comes back to it on its own. Same
  /// double tap as the swing, same reach: it is a rhythm, not a second control.
  void _throwProp() {
    if (propOut > 0) return; // it is still out there: nothing happens
    propOut = 3.0;
    propBack = false;
    propX = hx + (facingRight ? 26 : -26);
    propY = hy - 46;
    propVx = (facingRight ? 1 : -1) * 520.0;
    propVy = -110.0;
    swingCd = 0.5;
    propTrail.clear();
    _dust(hx + (facingRight ? 10 : -10), hy - 4, 200); // his feet kick up dust
    _play('hoe', 0.7);
    _say('voice_attack');
  }

  void _updateProp(double dt) {
    if (propOut <= 0) return;
    propOut -= dt;
    propTrail.add([propX, propY, 0.0]);
    for (final p in propTrail) {
      p[2] += dt;
    }
    propTrail.removeWhere((p) => p[2] > 0.22);
    if (propTrail.length > 14) propTrail.removeAt(0);
    if (!propBack) {
      propX += propVx * dt;
      propY += propVy * dt;
      propVy += 1200 * dt;
      for (var i = 0; i < level.insects.length; i++) {
        if (killed.contains(i)) continue;
        final b = level.insects[i];
        final bx = b.dx + (insOff[i] ?? 0.0);
        final by = b.dy - (insLift[i] ?? 0.0);
        if ((Offset(propX, propY) - Offset(bx, by)).distance < 36) {
          killed.add(i);
          // the bug is squashed, not erased, and the hit throws dust, so the
          // moment of impact is a thing he can see rather than a disappearance
          insSquash[i] = 0.42;
          hitFx.add([propX, propY, 0.0]);
          _dust(propX, propY, 300);
          _sparkle(Offset(propX, propY));
          _play('stomp');
          propBack = true; // the moment it hits, it turns for home
          break;
        }
      }
      if (propY > hy + 4 || propOut < 1.9) propBack = true;
    }
    if (propBack) {
      final tx = hx + (facingRight ? 18 : -18);
      final ty = hy - 46;
      final k = math.min(1.0, dt * 7.0);
      propX += (tx - propX) * k;
      propY += (ty - propY) * k;
      if ((Offset(propX, propY) - Offset(tx, ty)).distance < 12 || propOut <= 0) {
        propOut = 0;
        propBack = false;
      }
    }
  }

  void onPointer(Map<int, Offset> points, bool isDown) {
    left = right = jumpHeld = attackHeld = false;
    analog = 0;
    final sz = size.toSize();

    if (demo) {
      // a stray thumb during the demonstration is ignored; only the marked
      // skip button ends it, so it always gets to show all four gestures
      // any touch hands it over where it stands, and that same thumb starts
      // driving him straight away: the skip button is the marked one, but a
      // thumb anywhere means he wants to play now
      if (isDown) {
        _endDemo();
      } else {
        return;
      }
    }

    if (points.isEmpty) {
      // the last thumb came up: decide what that touch was
      if (touchId != null) {
        final tap = !touchSwiped &&
            !touchSlid &&
            touchHeld < _tapLen;
        if (tap) {
          if (t - lastTapAt < _doubleGap) {
            _requestStrike();
            lastTapAt = -10;
          } else {
            lastTapAt = t;
          }
        }
        touchId = null;
        touchHeld = 0;
        touchSwiped = false;
        touchSlid = false;
      }
      return;
    }
    if (dead) {
      // a tap only skips the wait; the level would have carried on by itself
      if (isDown) _respawn();
      return;
    }
    // one thumb drives him; a second one is ignored rather than fighting it
    if (touchId == null || !points.containsKey(touchId)) {
      touchId = points.keys.first;
      touchStart = points[touchId]!;
      touchPos = touchStart;
      touchHeld = 0;
      touchSwiped = false;
      touchSlid = false;
    }
    final p = points[touchId]!;
    touchPos = p;
    final dx = p.dx - touchStart.dx;
    final up = touchStart.dy - p.dy;

    // a swipe up is a jump, and the same thumb keeps steering: jumping
    // straight up is useless for crossing anything
    if (!touchSwiped && up > _swipeUp) {
      touchSwiped = true;
      _requestJump();
    }
    if (dx.abs() > _slideWalk) touchSlid = true;
  }

  // The walk is decided every frame from the thumb that is down, not only when
  // the finger moves: a thumb that just rests on one half has to keep him
  // walking, and a tap that is already over has to leave him still.
  void _applyTouch(Size sz) {
    if (touchId == null || dead) {
      analog = 0;
      return;
    }
    // The thumb is a stick that works anywhere on the screen: the distance he
    // has dragged from where he first put it is the speed, and the side he
    // dragged to is the way he faces. Half a screen was a button; this is a
    // stick, so a small nudge is a slow walk and a long drag is a run.
    final dx = touchPos.dx - touchStart.dx;
    var a = (dx / _fullTilt).clamp(-1.0, 1.0);
    if (a.abs() < 0.16) a = 0; // a resting thumb does not creep
    analog = a;
  }

  // He comes back two steps behind where he fell, with a moment of grace and
  // the flash running, so a death costs him the last couple of steps and not
  // the level.
  void _respawn() {
    if (lives <= 0) lives = 3;
    startLevel(levelIndex, at: respawnX);
  }

  // ------------------------------------------------------------------ boss
  // One fight per land, and the field's is a horned beetle: it watches him,
  // paws the ground so the charge is something he can see coming, runs at him
  // until it hits the edge of its stretch of field, then stands there spent.
  // That spent beat is when it can be hit.
  void _updateBoss(double dt, double prevHy, double fallVy) {
    if (!level.boss) return;
    if (bossFlash > 0) bossFlash = math.max(0.0, bossFlash - dt);
    if (bossDown) {
      bossDownT += dt;
      return;
    }
    if (bossHintT > 0) bossHintT = math.max(0.0, bossHintT - dt);
    // ---- before the fight: the warning, then it breaks out of the ground
    if (!bossArose) {
      if (bossIntroT < 1.9) {
        bossIntroT += dt;
        return;
      }
      bossEntryT += dt;
      if (bossEntryT < 0.15) {
        _play('stomp');
        shake = 0.2;
        shakeAmp = 4.0;
      }
      if ((bossEntryT * 40).floor() % 2 == 0) {
        _dust(bossX + (bossEntryT * 140 % 90) - 45, groundY - 4, 240);
      }
      if (bossEntryT >= 0.95) {
        bossArose = true;
        bossPhase = 0;
        bossT = 0;
        _dust(bossX, groundY - 6, 800);
        shake = 0.2;
        shakeAmp = 7.0;
        _play('stomp');
      }
      return;
    }
    bossT += dt;
    if (level.bossKind == 4) {
      // The lizard king. It crouches, hisses, and comes at him along the
      // ground faster than he can walk - the only way past is over it. After
      // the charge it is spent and open, which is the whole fight.
      bossFace = hx < bossX ? -1 : 1;
      switch (bossPhase) {
        case 0: // standing, tail swishing
          bossVx = 0;
          if (bossT > 0.9) {
            bossPhase = 1;
            bossT = 0;
          }
          break;
        case 1: // crouch and hiss: the tell
          bossVx = 0;
          if (bossT > 0.5) {
            bossPhase = 2;
            bossT = 0;
            bossVx = bossFace * 360.0;
            _dust(bossX - bossFace * 40, groundY - 6, 320);
            _play('stomp');
          }
          break;
        case 2: // the charge
          bossX += bossVx * dt;
          if (bossX <= level.bossMin) {
            bossX = level.bossMin;
            bossPhase = 3;
            bossT = 0;
            _dust(bossX, groundY - 6, 400);
          } else if (bossX >= level.bossMax) {
            bossX = level.bossMax;
            bossPhase = 3;
            bossT = 0;
            _dust(bossX, groundY - 6, 400);
          } else if (bossT > 1.5) {
            bossPhase = 3;
            bossT = 0;
          }
          break;
        case 3: // skidded to a stop, and open
          bossVx = 0;
          if (bossT > 1.05) {
            bossPhase = 0;
            bossT = 0;
          }
          break;
      }
      _bossHitTest(prevHy, fallVy);
      return;
    }
    if (level.bossKind == 3) {
      // The bat of النخل. It hangs above the flag, drops on him, and is only
      // open while it is down on the ground getting its breath back. The wings
      // spreading is the tell, and it always comes from above, so the way out
      // is to keep moving rather than to stand and swing.
      bossFace = hx < bossX ? -1 : 1;
      final high = groundY - 140.0;
      switch (bossPhase) {
        case 0: // hanging, wings folded
          bossVx = 0;
          bossY += (high - bossY) * math.min(1.0, dt * 3.0);
          if (bossT > 0.95) {
            bossPhase = 1;
            bossT = 0;
          }
          break;
        case 1: // the wings spread: the tell
          bossVx = 0;
          bossY += (high - bossY) * math.min(1.0, dt * 3.0);
          if (bossT > 0.55) {
            bossPhase = 2;
            bossT = 0;
            _play('stomp');
          }
          break;
        case 2: // the drop
          bossX += bossFace * 210.0 * dt;
          bossX = bossX.clamp(level.bossMin, level.bossMax);
          final k = (bossT / 0.62).clamp(0.0, 1.0);
          bossY = high + (groundY - 66.0 - high) * (k * k);
          if ((hx - bossX).abs() < 78 && (hy - bossY).abs() < 96 && invuln <= 0) {
            _hurt();
          }
          if (bossT > 0.62) {
            bossPhase = 3;
            bossT = 0;
            bossY = groundY - 66.0;
            _dust(bossX, groundY - 6, 420);
            shake = math.max(shake, 0.22);
            shakeAmp = math.max(shakeAmp, 2.2);
          }
          break;
        case 3: // down, wings dragging: open
          bossVx = 0;
          if (bossT > 1.2) {
            bossPhase = 0;
            bossT = 0;
          }
          break;
      }
      _bossHitTest(prevHy, fallVy);
      return;
    }
    if (level.bossKind == 2) {
      // The scorpion king. It closes in slowly, lifts the tail, and drives the
      // stinger into the ground in front of it. The lift is the tell: it takes
      // long enough to see, and the ground it stings stays dangerous for a
      // moment after the slam. Then the stinger is stuck and it is open.
      bossFace = hx < bossX ? -1 : 1;
      switch (bossPhase) {
        case 0: // walking him down, tail half up
          bossVx = 0;
          if ((hx - bossX).abs() > 200) {
            bossX += bossFace * 62.0 * dt;
            bossX = bossX.clamp(level.bossMin, level.bossMax);
          }
          if (bossT > 1.05) {
            bossPhase = 1;
            bossT = 0;
            bossSting = false;
            _play('stomp');
          }
          break;
        case 1: // the tail comes up: the tell
          bossVx = 0;
          if (bossT > 0.62) {
            bossPhase = 2;
            bossT = 0;
          }
          break;
        case 2: // the sting comes down
          bossVx = 0;
          if (bossT > 0.17 && !bossSting) {
            bossSting = true;
            _dust(bossX + bossFace * 118, groundY - 6, 520);
            shake = math.max(shake, 0.3);
            shakeAmp = math.max(shakeAmp, 3.0);
            final dx = (hx - bossX) * bossFace;
            if (dx > -20 && dx < 150 && hy > groundY - 90 && invuln <= 0) {
              _hurt();
            }
          }
          if (bossT > 0.5) {
            bossPhase = 3;
            bossT = 0;
          }
          break;
        case 3: // stuck in the ground, and open to a hit
          bossVx = 0;
          if (bossT > 1.15) {
            bossPhase = 0;
            bossT = 0;
          }
          break;
      }
      _bossHitTest(prevHy, fallVy);
      return;
    }
    if (level.bossKind == 1) {
      // She stands where she is and calls. The call drags him in, and while it
      // is going she cannot be touched: swinging at her then costs a heart.
      // When the call stops she is only a woman standing in the field, and
      // that silence is the whole fight.
      bossFace = hx < bossX ? -1 : 1;
      switch (bossPhase) {
        case 0: // calling
          bossVx = 0;
          final dx = bossX - hx;
          if (dx.abs() > 150) {
            hx += dx.sign * 86.0 * dt;
            vx = 0;
            shake = math.max(shake, 0.12);
            shakeAmp = math.max(shakeAmp, 1.6);
          }
          if (bossT > 2.7) {
            bossPhase = 1;
            bossT = 0;
          }
          break;
        case 1: // silent, and open
          bossVx = 0;
          if (bossT > 1.9) {
            bossPhase = 0;
            bossT = 0;
            _play('voice_attack');
          }
          break;
      }
      _bossHitTest(prevHy, fallVy);
      return;
    }
    switch (bossPhase) {
      case 0: // sizing him up
        bossVx = 0;
        bossFace = hx < bossX ? -1 : 1;
        if (bossT > 1.25) {
          bossPhase = 1;
          bossT = 0;
        }
        break;
      case 1: // paws the ground: the tell before the charge
        bossVx = 0;
        bossFace = hx < bossX ? -1 : 1;
        if (bossT > 0.55) {
          bossPhase = 2;
          bossT = 0;
          bossVx = bossFace * 320.0;
          _dust(bossX - bossFace * 40, groundY - 6, 300);
          _play('stomp');
        }
        break;
      case 2: // the charge
        bossX += bossVx * dt;
        if (bossX <= level.bossMin) {
          bossX = level.bossMin;
          bossPhase = 3;
          bossT = 0;
          _dust(bossX, groundY - 6, 400);
        } else if (bossX >= level.bossMax) {
          bossX = level.bossMax;
          bossPhase = 3;
          bossT = 0;
          _dust(bossX, groundY - 6, 400);
        } else if (bossT > 1.4) {
          bossPhase = 3;
          bossT = 0;
        }
        break;
      case 3: // spent, and open to a hit
        bossVx = 0;
        if (bossT > 1.0) {
          bossPhase = 0;
          bossT = 0;
        }
        break;
    }
    _bossHitTest(prevHy, fallVy);
  }

  // He is on it. One rule decides the whole fight: it can only be hurt in the
  // beat after it has spent itself and gone quiet. Swinging at it while it is
  // still working costs him a heart, and so does letting it run into him.
  // Stomping its head and swinging the naboot both land a hit.
  void _bossHitTest(double prevHy, double fallVy) {
    final reach = level.bossKind == 1
        ? 44.0
        : (level.bossKind == 2
            ? 62.0
            : (level.bossKind == 3 ? 72.0 : (level.bossKind == 4 ? 66.0 : 54.0)));
    final top = level.bossKind == 1
        ? groundY - 158.0
        : (level.bossKind == 2
            ? groundY - 128.0
            : (level.bossKind == 3
                ? bossY - 46.0
                : (level.bossKind == 4 ? groundY - 104.0 : groundY - 92.0)));
    final floor = level.bossKind == 3 ? bossY + 52.0 : groundY + 12;
    // the 44 px of grace above its head is for a boss he lands on: his feet
    // count as on it even a little above. The lizard king is 104 px tall and
    // the only way past its charge is over it, and his jump reaches 163 px -
    // with the grace the band came to 148 px, so the jump he is meant to make
    // did not clear it and the fight's one answer did not work
    final grace = level.bossKind == 4 ? 0.0 : 44.0;
    if ((hx - bossX).abs() < reach && hy > top - grace && hy < floor) {
      final fromAbove = fallVy > 60 && prevHy <= top + 20;
      final open = bossOpen;
      if (fromAbove) {
        // Coming down on a boss's head is the move everyone tries first, so it
        // must never be the move that kills you: he bounces either way, and it
        // only counts when the fight says the boss is open. Landing on a
        // calling نداهة used to cost a heart, which taught the wrong thing.
        vy = -420;
        onGround = false;
        if (open) {
          _hitBoss();
        } else {
          _bossHint = level.bossKind == 1 ? 'مش وقته — استنى لما تسكت' : 'مش وقته';
          _bossHintT = 1.2;
        }
      } else if (swing > 0.05) {
        if (open) {
          _hitBoss();
        } else if (invuln <= 0) {
          _hurt();
        }
      } else if (!open && invuln <= 0) {
        // standing next to it while it is spent and quiet costs nothing: the
        // quiet beat is the moment the fight hands him, and a swing has a
        // cooldown shorter than the walk in, so a thumb that reached it one
        // frame late used to lose a heart for arriving at the right time
        _hurt();
      }
    }
  }

  void _hitBoss() {
    if (bossDown || bossFlash > 0) return;
    // Any of the cast can finish this: the naboot is enough on its own. What
    // the ones with a special ability get is one hit more out of it, so the
    // fight is shorter for them without ever needing a particular character.
    bossHp -= me.ab == 'متوازن' ? 1 : 2;
    bossFlash = 0.5;
    hitStop = 0.08;
    _play('stomp');
    _say('voice_stomp');
    for (var i = 0; i < 10; i++) {
      final a = i * 0.63;
      sparks.add(_Spark(bossX + math.cos(a) * 30, groundY - 60 + math.sin(a) * 24,
          math.cos(a) * 120, math.sin(a) * 120 - 60, 0.5, 3.0, 0, const Color(0xFF3A2A18)));
    }
    if (bossHp <= 0) {
      bossDown = true;
      bossDownT = 0;
      bossPhase = 3;
      hitStop = 0.12;
      _dust(bossX, groundY - 10, 700);
      _play('win');
      _say('voice_win');
    }
  }

  // ------------------------------------------------------------ update
  @override
  void update(double dt) {
    super.update(dt);
    if (paused) return;
    // a frame that comes back from the background can carry seconds of elapsed
    // time in it; one step is never allowed to move him more than a 20th of a
    // second, so nothing can throw him across the level or into a canal
    if (dt > 0.05) dt = 0.05;
    // hit stop: the world holds still for a beat when he lands a stomp
    if (hitStop > 0) {
      hitStop -= dt;
      return;
    }
    if (finished) {
      bannerT += dt;
      if (bannerT > 1.6) {
        if (isFinalLevel) {
          if (!ended) {
            ended = true;
            onEnded?.call();
          }
        } else {
          nextLevel();
        }
      }
      return;
    }
    if (endPhase > 0) {
      // the level is over but he is still finishing it: nothing else moves
      _updateEnd(dt);
      _updateCamera(dt);
      return;
    }
    if (dead) {
      // he is down: the level stops where it is for a short beat, then carries
      // on by itself. He never has to tap to keep playing.
      bannerT += dt;
      analog = 0;
      vx = 0;
      if (heartBlink > 0) heartBlink = math.max(0.0, heartBlink - dt);
      if (deathT > 0) {
        deathT -= dt;
        if (deathT <= 0) _respawn();
      }
      return;
    }
    if (dieAt > 0) {
      dieAt -= dt;
      if (dieAt <= 0) {
        hearts = 1;
        _hurt();
        return;
      }
    }
    t += dt;
    // the voice line has finished: bring the music back up
    if (_voiceBusy > 0 && t > _voiceBusy) {
      _voiceBusy = 0;
      _voiceNow = '';
      _voicePlayer = null;
      _setMusicVolume(_musicVol);
    }
    if (invuln > 0) invuln -= dt;
    if (touchId != null) touchHeld += dt;
    if (!demo) _applyTouch(size.toSize());
    if (swingCd > 0) swingCd -= dt;
    if (swing > 0) swing -= dt;
    if (_bossHintT > 0) _bossHintT = math.max(0.0, _bossHintT - dt);
    if (shake > 0) shake -= dt;
    if (shoutCd > 0) shoutCd -= dt;
    if (splashCd > 0) splashCd -= dt;
    if (wadeT > 0) wadeT -= dt;
    if (streakPop > 0) streakPop -= dt;
    if (abPulse > 0) abPulse -= dt;
    if (streakT > 0) {
      streakT -= dt;
      if (streakT <= 0) streak = 0;
    }

    // horizontal
    final bool honey = powerKind == 0 && powerT > 0;
    final bool cane = powerKind == 2 && powerT > 0;
    final bool beans = powerKind == 1 && powerT > 0;
    final bool magnet = powerKind == 3 && powerT > 0;
    if (demo) _runDemo(dt);

    // one pace, and a brisk one: an old Flash game did not ask him to hold a
    // run button, it just moved
    final speed = 315.0 * me.speedMul * (honey ? 1.25 : 1.0);
    if (_autoWalk) {
      right = true;
      // hop continuously so the capture clears the canals instead of falling in
      jumpHeld = onGround && (t * 3).floor() % 2 == 0;
      for (var ci = 0; ci < level.crates.length; ci++) {
        final cr = level.crates[ci];
        if (opened.contains(ci)) continue;
        if ((cr.dx - hx).abs() < 110) {
          attackHeld = (t * 4).floor() % 2 == 0;
        }
      }
    }
    final targetVx = _autoWalk ? speed : analog * speed;
    if (oldControls) {
      vx = targetVx;
    } else {
      // Momentum, not a cursor: he leans into a run over about half a second,
      // skids when he turns against it, and keeps most of his speed in the air.
      // near-instant: the press is the movement, not the start of a lean. This
      // is the old Flash feel, where he answers the button on the same frame.
      final accel = onGround ? 5200.0 : 3600.0;
      final decel = onGround ? 6000.0 : 3600.0;
      final skid = onGround ? 7000.0 : 4200.0;
      final turning = targetVx.abs() > 1 && vx.abs() > 1 &&
          targetVx.sign != vx.sign;
      final rate = turning ? skid : (targetVx.abs() < 1 ? decel : accel);
      if (targetVx.abs() < 1) {
        if (vx.abs() <= rate * dt) {
          vx = 0;
        } else {
          vx -= vx.sign * rate * dt;
        }
      } else if ((targetVx - vx).abs() <= rate * dt) {
        vx = targetVx;
      } else {
        vx += (targetVx - vx).sign * rate * dt;
      }
      // he cannot outrun his own top speed, even coming out of a skid
      vx = vx.clamp(-speed, speed);
    }
    // obstacles: solid from the ground up, so he has to go over them. Low
    // enough that a jump clears them, and never placed across a canal, so they
    // ask for a decision rather than blocking the only way through.
    for (final ob in level.obstacles) {
      final ox = ob[0], ow = ob[1], oh = ob[2];
      final top = groundY - oh;
      final within = hx + 15 > ox - ow / 2 && hx - 15 < ox + ow / 2;
      // coming down on top of it: he lands on it, the way he lands on a
      // platform. Without this a jump that ended over the obstacle was pushed
      // back to the side he came from, which is what made the straw pile look
      // impossible to pass.
      if (within && vy >= 0 && hy <= top + 14 && hy - vy * dt <= top + 20) {
        hy = top;
        vy = 0;
        onGround = true;
      } else if (within && hy > top + 2) {
        hx = vx >= 0 ? ox - ow / 2 - 15 : ox + ow / 2 + 15;
        // his speed is kept: he is stopped by the pile, not emptied of the run
        // that will carry him over it once he is above the top
      }
    }
    if (wadeT > 0) vx *= 0.4; // climbing out of the canal: slow, and that is the cost
    if (vx.abs() < 12 && targetVx.abs() < 1) vx = 0;
    if (vx != 0) facingRight = vx > 0;
    hx += vx * dt;

    // a swipe up asks for a jump; a double tap asks for a swing
    if (jumpTap) {
      jumpBuf = 0.18;
      jumpTap = false;
    }
    if (strikeTap) {
      strikeTap = false;
      if (swingCd <= 0 && me.thrower) {
        _throwProp();
      } else if (swingCd <= 0) {
        if (flower) {
          shots.add(_Shot(hx + (facingRight ? 26 : -26), hy - 42,
              facingRight ? 640.0 : -640.0));
          swingCd = 0.30;
          _play('hoe', 0.55);
        } else {
          swing = 0.34;
          swingCd = beans ? 0.26 : 0.5;
          _play('hoe');
          _say('voice_attack');
        }
      }
    }
    // jump with coyote time and buffer
    if (onGround) coyote = 0.15; else if (coyote > 0) coyote -= dt;
    if (jumpHeld && !prevJump) jumpBuf = 0.18; else if (jumpBuf > 0) jumpBuf -= dt;
    if (jumpBuf > 0 && coyote > 0) {
      // one jump, the same height every time: a jump that changes with his
      // speed is a jump he cannot aim. 700 with 1500 up is about 163 px high
      // and 0.87 s in the air, which is 287 px of ground at walking pace: the
      // widest canal in the field is 136 px, so a run-and-jump clears it with
      // room, and he is not floating over the level.
      var jv = -700.0;
      if (cane) jv *= 1.15;
      vy = jv * me.jumpMul;
      onGround = false;
      coyote = 0;
      jumpBuf = 0;
      _play('jump');
      _say('voice_jump');
    }
    if (attackHeld && !prevAttack && swingCd <= 0 && me.thrower) {
      _throwProp();
    } else if (attackHeld && !prevAttack && swingCd <= 0) {
      if (flower) {
        // the flower throws instead of swinging
        shots.add(_Shot(hx + (facingRight ? 26 : -26), hy - 42,
            facingRight ? 640.0 : -640.0));
        swingCd = 0.30;
        _play('hoe', 0.55);
      } else {
        swing = 0.34;
        swingCd = beans ? 0.26 : 0.5;
        _play('hoe');
        _say('voice_attack');
      }
    }
    // let go of jump while he is still rising and the jump is cut short, so a
    // tap hops and a hold goes full height
    if (!jumpHeld && prevJump && vy < 0) vy *= 0.42;
    prevJump = jumpHeld;
    prevAttack = attackHeld;

    // gravity + vertical collision
    // where his feet were before this step: a stomp is decided by coming down
    // onto a bug from above, and by the time the collision has snapped him to
    // the ground that history is gone
    final prevHy = hy;
    // the way down is quicker than the way up: the arc has a peak he can aim at
    // lighter than it was: 1400 up and 2100 down gives him Mario's floaty
    // rise and a quick fall, where the old 2200/3960 cut the jump short
    vy += (vy < 0 ? 1500.0 : 2050.0) * dt;
    hy += vy * dt;
    final wasOnGround = onGround;
    final fallVy = vy;
    onGround = false;
    for (final s in level.ground) {
      if (hx + 15 > s[0] && hx - 15 < s[1]) {
        if (hy >= groundY && vy >= 0 && hy - vy * dt <= groundY + 24) {
          hy = groundY;
          vy = 0;
          onGround = true;
        }
      }
    }
    for (final p in level.platforms) {
      final px = p[0], py = p[1], pw = p[2];
      if (hy <= py + 12 && hy - vy * dt >= py - 6 && hx + 15 > px - pw / 2 && hx - 15 < px + pw / 2 && vy >= 0) {
        hy = py - 2;
        vy = 0;
        onGround = true;
      }
    }
    // Mario's blocks: solid on every side. He lands on top of them, his head
    // bumps them from below, and a bumped one hands over its coin or its item.
    for (var i = 0; i < level.blocks.length; i++) {
      if (blockUsed.contains(i) && level.blockKind[i] == 2) continue;
      final b = level.blocks[i];
      const half = 31.0;
      final top = b.dy - half, bottom = b.dy + half;
      final left = b.dx - half, right = b.dx + half;
      if (hx + 15 <= left || hx - 15 >= right) continue;
      // standing on it
      if (vy >= 0 && hy >= top && hy - vy * dt <= top + 22) {
        hy = top;
        vy = 0;
        onGround = true;
        continue;
      }
      // his head into it
      if (vy < 0 && hy - 78 <= bottom + 2 && hy - 78 - vy * dt >= bottom - 18) {
        hy = bottom + 78;
        vy = 40;
        _bumpBlock(i);
        continue;
      }
      // and he cannot walk through the side of one
      if (hy - 78 < bottom - 4 && hy > top + 6) {
        hx = hx < b.dx ? left - 15 : right + 15;
      }
    }

    // land 2: the planks. Each one takes his weight, sags and cracks for
    // _plankGive seconds, then drops him in; it comes back after _plankBack so a
    // crossing he got wrong can be walked again instead of ending the run.
    for (var i = 0; i < level.planks.length; i++) {
      final pl = level.planks[i];
      final px = pl[0], py = pl[1], pw = pl[2];
      final goneAt = plankGone[i];
      if (goneAt != null) {
        if (t - goneAt > _plankBack) {
          plankGone.remove(i);
          plankAge.remove(i);
        }
        continue;
      }
      final age = plankAge[i];
      final sag = age == null
          ? 0.0
          : 8.0 * ((t - age) / _plankGive).clamp(0.0, 1.0);
      // the catch window is measured against the plank he is arriving at, not
      // against how far he already fell: a plank that gives way under him drags
      // him down a few pixels a frame, and the old "he was above the surface
      // last frame" test stopped matching after 6 px of that fall, so a plank
      // giving way took him into the canal even with the next one right there
      final prevHy = hy - vy * dt;
      if (hy >= py - 12 + sag &&
          prevHy <= py + 12 + sag &&
          hx + 15 > px - pw / 2 &&
          hx - 15 < px + pw / 2 &&
          vy >= 0) {
        hy = py - 2 + sag;
        vy = 0;
        onGround = true;
        if (age == null) {
          plankAge[i] = t;
          _play('hoe', 0.16);
        } else if (t - age >= _plankGive) {
          plankGone[i] = t;
          plankAge.remove(i);
          _splash(px, py + 26, 12, 0.8);
          _play('stomp', 0.26);
        }
      }
    }
    // landing: dust under his feet, a cane rustle, and a small nudge when he
    // comes down hard
    if (!wasOnGround && onGround && fallVy > 240) {
      _dust(hx, hy, fallVy);
      if (fallVy > 800) {
        shake = 0.2;
        shakeAmp = 5.0;
        _play('stomp', 0.45);
      } else if (fallVy > 420) {
        _play('hoe', 0.22);
      }
    }

    // canal: a splash when he goes in or skims the surface, and he wades slow
    final overWater = level.water.any((w) => hx > w[0] - 4 && hx < w[1] + 4);
    // remember only ground that is a clear step back from the lip, so a respawn
    // is never on the edge he just fell off
    if (onGround &&
        !overWater &&
        level.water.every((w) => hx < w[0] - 90 || hx > w[1] + 90)) {
      lastSafeX = hx;
      // half way through the level is the checkpoint he comes back to
      if (hx > level.endX * 0.5) checkpointX = hx;
    }
    if (overWater && splashCd <= 0) {
      if (hy > groundY + 24 && vy > 0) {
        _splash(hx, groundY + 34, 16, 1.0);
        splashCd = 0.6;
      } else if (vy > 120 && hy > groundY - 24) {
        _splash(hx, groundY + 34, 7, 0.55);
        splashCd = 0.5;
      }
    }
    if (overWater && hy > groundY + 20) vx *= 0.45;

    // falling in the canal costs a heart and puts him back on the last ground he
    // stood on. It is resolved 30px under the grass line, so he dips into the
    // water in view and is never drawn below the visible band.
    if (!dead && hy > groundY + 30) {
      _splash(hx, groundY + 30, 14, 1.0);
      _play('stomp', 0.3);
      final costs = invuln <= 0;
      // the crossing resets with him: every plank back in place, so a mistake
      // costs a heart and a walk back, never a hole he cannot cross
      plankAge.clear();
      plankGone.clear();
      hx = lastSafeX;
      hy = groundY;
      vy = 0;
      onGround = true;
      vx = 0;
      analog = 0;
      stickKnob = Offset.zero;
      if (costs) {
        _hurt();
      } else {
        // already blinking from the last fall: this one is free, and the blink
        // restarts, so a thumb held at the canal cannot take a second heart
        invuln = math.max(invuln, 1.0);
        haptics.buzz(20);
      }
    }

    // coins
    for (var i = 0; i < level.coins.length; i++) {
      if (eaten.contains(i)) continue;
      if ((level.coins[i] - Offset(hx, hy - 34)).distance <
            (magnet ? 150 : 46) * me.magnetMul) {
        eaten.add(i);
        streak++;
        streakT = 2.0 * me.streakMul;
        streakPop = 0.3;
        straw += streak >= 6 ? 3 : (streak >= 3 ? 2 : 1);
        Save.write(straw: straw);
        _sparkle(level.coins[i]);
        _play('straw');
        _say('voice_straw');
      }
    }

    // crates: hit from below with the head, or swung open with the hoe
    for (var i = 0; i < level.crates.length; i++) {
      if (opened.contains(i)) continue;
      final cr = level.crates[i];
      final dx = (hx - cr.dx).abs();
      final headY = hy - 78;
      final headHit = vy < 0 && dx < 42 && headY < cr.dy + 28 && headY > cr.dy - 14;
      // the hoe has to actually reach it: a crate above his head is opened by
      // jumping into it, not by swinging at the air under it
      final hoeHit = swing > 0.16 &&
          dx < (beans ? 108 : 76) * me.reachMul &&
          (hy - 34 - cr.dy).abs() < (beans ? 84 : 62);
      final bodyHit = me.crateTouch &&
          dx < 44 * me.wScale &&
          (hy - 34 - cr.dy).abs() < 140;
      if (headHit || hoeHit || bodyHit) {
        if (bodyHit) abPulse = 0.45;
        opened.add(i);
        crateHit[i] = 0.5;
        _splinters(cr.dx, cr.dy, facingRight ? 1.0 : -1.0);
        pickups.add(_Pickup(cr.dx, cr.dy - 56, -320, level.crateKind[i],
            facingRight ? 90.0 : -90.0));
        if (headHit) vy = 40;
        _play('stomp');
      }
    }
    for (final k in blockBump.keys.toList()) {
      final v = blockBump[k]! - dt;
      if (v <= 0) {
        blockBump.remove(k);
      } else {
        blockBump[k] = v;
      }
    }
    for (final k in crateHit.keys.toList()) {
      final v = crateHit[k]! - dt;
      if (v <= 0) {
        crateHit.remove(k);
      } else {
        crateHit[k] = v;
      }
    }

    // shells: still ones can be kicked, moving ones clear the field
    for (final sh in shells) {
      sh.age += dt;
      if (sh.vx.abs() < 1) {
        // he kicks it by walking into it or swinging at it
        final near = (hx - sh.x).abs() < 34 && (hy - sh.y).abs() < 72;
        if (near && (swing > 0.05 || vx.abs() > 70)) {
          sh.vx = (sh.x >= hx ? 1.0 : -1.0) * 620.0;
          _play('hoe', 0.6);
        }
      } else {
        sh.x += sh.vx * dt;
        sh.spin += dt * 14;
        // it bounces off a canal instead of sinking
        for (final w in level.water) {
          if (sh.x > w[0] - 18 && sh.x < w[1] + 18) {
            sh.x = sh.vx > 0 ? w[0] - 18 : w[1] + 18;
            sh.vx = -sh.vx;
            _play('hoe', 0.3);
          }
        }
        // and it bowls over every bug it meets
        for (var i = 0; i < level.insects.length; i++) {
          if (killed.contains(i)) continue;
          final bx = level.insects[i].dx + (insOff[i] ?? 0.0);
          if ((sh.x - bx).abs() < 40) {
            killed.add(i);
            _play('stomp');
          }
        }
        // a shell that is coming at him hurts him. One that is running away
        // from him does not: kicking a shell used to cost a heart, because the
        // kick and the hit were decided in the same frame, so the reward for
        // walking into a still shell was the same as being hit by a flying one
        final comingAtHim = (sh.x - hx) * sh.vx < 0;
        if (invuln <= 0 &&
            comingAtHim &&
            (hx - sh.x).abs() < 30 &&
            (hy - sh.y).abs() < 66) {
          _hurt();
        }
      }
      if (sh.age > 7 || sh.x < camX - 400 || sh.x > camX + designW + 600) {
        sh.dead = true;
      }
    }
    shells.removeWhere((sh) => sh.dead);

    _updateProp(dt);

    // thrown fireballs
    for (final sh in shots) {
      sh.x += sh.vx * dt;
      if (sh.x < camX - 200 || sh.x > camX + designW + 400) sh.dead = true;
      for (var i = 0; i < level.insects.length; i++) {
        if (killed.contains(i)) continue;
        final b = level.insects[i];
        final bx = b.dx + (insOff[i] ?? 0.0);
        final by = b.dy - (insLift[i] ?? 0.0);
        if ((Offset(sh.x, sh.y) - Offset(bx, by)).distance < 44) {
          killed.add(i);
          sh.dead = true;
          _sparkle(Offset(sh.x, sh.y));
          _play('stomp');
          break;
        }
      }
    }
    shots.removeWhere((sh) => sh.dead);

    // power-ups: they come out the way a block always sends them out, and
    // never two ways in the same level
    for (final pk in pickups) {
      pk.vy += 1500 * dt;
      pk.y += pk.vy * dt;
      if (pk.vx != 0) {
        pk.x += pk.vx * dt;
        // the step to one side stops once it is on the ground, so it always
        // comes to rest in the same place relative to the block it came from
        if (pk.y > groundY - 32) pk.vx = 0;
      }
      if (pk.y > groundY - 30) {
        pk.y = groundY - 30;
        pk.vy = 0;
      }
      if ((Offset(pk.x, pk.y) - Offset(hx, hy - 34)).distance < 54) {
        if (pk.kind == 4) {
          // the mushroom: he grows, and stays grown until something hits him
          big = true;
          tipText = 'كبرت';
          pk.dead = true;
          _sparkle(Offset(pk.x, pk.y));
          _play('win');
          haptics.buzz(30);
          continue;
        }
        if (pk.kind == 5) {
          // the flower: he can throw
          flower = true;
          big = true;
          tipText = 'بقيت تقدر ترمي';
          pk.dead = true;
          _sparkle(Offset(pk.x, pk.y));
          _play('win');
          haptics.buzz(30);
          continue;
        }
        powerKind = pk.kind;
        powerT = 12;
        tipText = _pwWhat(pk.kind);
        tipT = 2.2;
        pk.dead = true;
        _sparkle(Offset(pk.x, pk.y));
        _play('win');
        if (shoutCd <= 0) {
          _say('voice_milestone');
          shoutCd = 6;
        }
        haptics.buzz(30);
      }
    }
    pickups.removeWhere((pk) => pk.dead);
    if (powerT > 0) {
      powerT -= dt;
      if (powerT <= 0) {
        powerT = 0;
        powerKind = -1;
      }
    }
    if (tipT > 0) {
      tipT -= dt;
      if (tipT <= 0) tipT = 0;
    }

    // الجرن's straw fires: only the burning beat hurts, and it goes through the
    // same _hurt a bug does, so a heart costs him the same everywhere
    for (final f in level.fires) {
      if (_firePhase(t, f[2]) != 1) continue;
      if (hx + 13 < f[0] - f[1] / 2 || hx - 13 > f[0] + f[1] / 2) continue;
      if (hy < 560.0 - 54) continue; // he is over it, not in it
      if (invuln <= 0) _hurt();
    }

    // الصحراوي's soft sand: it only pulls at him while he stands still in it,
    // so crossing at a run is the whole answer, and the pit under his feet is
    // the clock he can see
    if (level.sink.isNotEmpty) {
      final inPatch = onGround &&
          !dead &&
          level.sink.any((r) => hx > r[0] && hx < r[1]);
      final still = inPatch && vx.abs() < 40;
      if (still) {
        sinkT += dt;
        if (sinkT > 1.25) {
          sinkT = 0;
          _hurt();
          hx = math.max(26.0, hx - (facingRight ? 60.0 : -60.0));
        }
      } else {
        sinkT = math.max(0.0, sinkT - dt * 2.5);
      }
    }

    // النخل's date clusters: only the falling beat hurts, and only where the
    // cluster actually is, so standing under a palm that is shaking is safe
    for (final d in level.drops) {
      if (_dropPhase(t, d[1]) != 1) continue;
      final q = ((t + d[1]) % _dropCycle - _dropShake) / _dropFall;
      final cy = 418.0 + (556.0 - 418.0) * q.clamp(0.0, 1.0);
      if ((hx - d[0]).abs() > 20) continue;
      if (cy + 15 < hy - 80 || cy - 15 > hy) continue;
      if (invuln <= 0) _hurt();
    }

    // insects
    for (var i = 0; i < level.insects.length; i++) {
      if (killed.contains(i)) {
        final q = insSquash[i] ?? 0.0;
        if (q > 0) insSquash[i] = math.max(0.0, q - dt);
        continue;
      }
      // A patrol, not a hunt: every bug paces its own stretch of field and
      // turns at the ends of it. Each kind moves its own way - a crawler walks,
      // a hopper hops and rests, a flyer hovers and drifts - and each faces the
      // way it is going, so nothing moonwalks across the field.
      final kind = i < level.insectKind.length ? level.insectKind[i] : 0;
      // Every bug is its own creature: its own pace, its own stretch of
      // ground, its own clock, its own moods. The seed is fixed per bug, so a
      // level behaves the same way every time he plays it.
      final seed = insSeed[i] ??= _bugSeed(i, level.insects.length);
      final pace = 0.82 + seed * 0.42;
      final reach = 62.0 + seed * 78.0;
      var off = insOff[i] ?? 0.0;
      var dir = insDir[i] ??= (seed >= 0.5 ? 1.0 : -1.0);
      var turn = insTurn[i] ?? 0.0;
      var anim = insAnim[i] ??= seed * 6.2831;
      var hop = insHop[i] ??= seed * 0.62;
      var wait = insWait[i] ?? 0.0;
      var nextIdle = insNextIdle[i] ??= 1.4 + seed * 2.6;
      var alert = insAlert[i] ?? 0.0;
      var calm = insCalm[i] ?? 0.0;

      final home = level.insects[i];
      final cruise = (kind == 2 ? 34.0 : (kind == 1 ? 52.0 : 30.0)) * pace;
      final patrol = reach;
      final here = home.dx + off;
      final gap = (hx - here).abs();
      final below = (hy - 34 - home.dy).abs();

      var speed = cruise;

      // Mario's rule: a walking bug comes at him once he is near. It still
      // keeps its own pace and its own clock, so two of them never march in
      // step, and it still turns at the end of its ground instead of walking
      // off it. Flyers keep hovering and never chase.
      alert = 0.0;
      calm = 0.0;
      if (kind != 2 && gap < 320 && below < 96) {
        final want = hx < here ? -1.0 : 1.0;
        if (want != dir && turn <= 0) turn = 1.0;
        insDir[i] = want;
      }
      // no ground ahead, or a canal: turn at the edge rather than walk off it
      if (kind != 2 && turn <= 0) {
        final ahead = here + dir * 30.0;
        final solid = level.ground.any((g) => ahead > g[0] && ahead < g[1]);
        final wet = level.water.any((w) => ahead > w[0] - 20 && ahead < w[1] + 20);
        if (!solid || wet) turn = 1.0;
      }

      // turning: it slows to a stop, swings round at the halfway mark, and
      // sets off again. Never an instant flip.
      if (turn > 0 && alert <= 0) {
        final prev = turn;
        turn = math.max(0.0, turn - dt / 0.42);
        final k = 1.0 - turn; // 0 at the start of the turn, 1 at the end
        speed *= k < 0.5 ? (1.0 - k * 2.0) : ((k - 0.5) * 2.0);
        if (prev > 0.5 && turn <= 0.5) {
          dir = -dir;
          insDir[i] = dir;
        }
      }

      // a walking bug stops for a moment now and then, and its legs stop too
      if (kind != 1 && alert <= 0 && turn <= 0) {
        if (wait > 0) {
          wait = math.max(0.0, wait - dt);
          speed = 0.0;
        } else {
          nextIdle -= dt;
          if (nextIdle <= 0) {
            wait = 0.5 + seed * 0.9;
            nextIdle = 1.6 + math.sin(anim * 2.7 + seed * 19.0).abs() * 2.4;
            speed = 0.0;
          }
        }
      }

      // a hopper does not slide: it hops for a bit, then sits still
      double hopLift = 0.0;
      if (kind == 1) {
        hop += dt;
        final hopLen = 0.58 + seed * 0.26; // one hop, including the landing
        final hopAir = hopLen * 0.68; // the part of it off the ground
        final inHop = hop % hopLen;
        if (inHop > hopAir) {
          speed = 0.0; // feet down, catching its breath
        } else if (alert <= 0) {
          final u = inHop / hopAir;
          hopLift = math.sin(u * math.pi) * (26.0 + seed * 12.0);
          speed = cruise * (0.7 + 0.6 * math.sin(u * math.pi));
        }
      }
      insHop[i] = hop;
      insWait[i] = wait;
      insNextIdle[i] = nextIdle;
      insAlert[i] = alert;
      insCalm[i] = calm;

      // how far this bug may walk before it turns: its own reach, trimmed so
      // it never walks into a canal. A bug that comes to a bank turns round
      // there, the same as at the end of its stretch - it does not press
      // against the water and shake.
      var loBound = -patrol;
      var hiBound = patrol;
      if (kind != 2) {
        for (final w in level.water) {
          final left = w[0] - 46 - home.dx;
          final right = w[1] + 46 - home.dx;
          if (hiBound > left && loBound < right) {
            if (0.0 <= left) {
              hiBound = math.min(hiBound, left);
            } else if (0.0 >= right) {
              loBound = math.max(loBound, right);
            }
          }
        }
      }

      var step = off + dir * speed * dt;
      if (step > hiBound || step < loBound) {
        step = step.clamp(loBound, hiBound);
        if (turn <= 0) {
          turn = 1.0;
        }
      }
      insTurn[i] = turn;

      // Nothing that walks stands on water. A ground bug that would step into
      // a canal stops at the bank instead, so he never has to jump through one
      // hanging in the middle of the gap. The flyer is the exception: it is
      // meant to be over the water.
      if (kind != 2) {
        var base = home.dx + step;
        for (final w in level.water) {
          if (base > w[0] - 46 && base < w[1] + 46) {
            base = (base - (w[0] - 46)) < ((w[1] + 46) - base)
                ? w[0] - 46
                : w[1] + 46;
          }
        }
        step = (base - home.dx).clamp(-320.0, 320.0);
      }
      off = step;
      insOff[i] = off;

      // the animation clock follows the ground the bug covers, so the legs
      // never skate: a bug standing still has still legs
      anim += dt * (speed.abs() / 30.0);
      insAnim[i] = anim;

      // a flyer hangs on its own small circle instead of marching a line
      final wob = kind == 2
          ? math.sin(anim * (0.55 + seed * 0.5) + seed * 6.2831) *
              (6.0 + seed * 8.0)
          : 0.0;
      final ix = home.dx + wob + off;
      double iy = home.dy;
      if (kind == 1) {
        iy -= hopLift;
      } else if (kind == 2) {
        iy -= (76.0 + seed * 22.0) +
            math.sin(anim * 1.6 + seed * 6.2831) * 8.0;
      } else {
        // a walking bug's body rises a little on each step
        iy -= (math.sin(anim * 7.0 + i) * 1.6).abs();
      }
      insLift[i] = home.dy - iy;
      insWobX[i] = wob;
      final ins = Offset(ix, iy);
      // A stomp is his feet coming down on the top of the bug, and it has to
      // hold whatever the bug is doing that frame. The old test compared his
      // previous feet against the bug's CENTRE plus 8, which only works for a
      // bug standing flat on the ground: a hopper lifts itself 26 to 38 px, so
      // his feet were never above that line when he landed on it and the frame
      // fell through to the damage branch. That is the stomp that killed him.
      // The window below is generous on purpose: within 70 px above the bug's
      // top, within 16 px below it, and 46 px either side.
      // ANY contact from above is a stomp: if his feet are at or above the
      // bug's middle it dies and he bounces, whatever the bug is doing and
      // whatever his speed is. The old rule wanted him falling and inside a
      // narrow band of heights, so a jump that landed a frame late put him
      // beside the bug instead of on it, and the branch below killed him.
      // Coming down onto a bug is a stomp wherever on it he lands: above its
      // middle, or on its lower half while it is mid-hop, or the frame after a
      // fast fall crossed it. Only a hit from the side, at its own height or
      // below, is a hit.
      // A stomp is a real fall onto the bug: he has to be coming DOWN and his
      // feet have to be at or above the bug's middle. The old rule also took
      // any frame where his feet were within 16 px of the bug's line while the
      // gravity of that frame counted as falling, which on a bug that sits on
      // the ground line is every frame he walks past it: bugs died from him
      // getting close, with nothing pressed.
      // The stomp box, measured against the bug's own sprite: its dome is 40
      // wide and 26 tall, centred on iy, so its top is iy-13 and its bottom is
      // iy+13. His feet have to be inside that vertical band (a few px of grace
      // above the top for a fast fall) and within the bug's own width, and he
      // has to be coming down. Before this it was 44 px either side of the
      // centre and "anywhere above the bug's top", so a long jump sailing 100
      // px over a bug flattened it without touching it.
      final bugTop = iy - 13;
      final bugBottom = iy + 13;
      final stomp = (hx - ix).abs() < 24 &&
          hy >= bugTop - 8 &&
          hy <= bugBottom &&
          (fallVy > 60 || prevHy <= bugTop);
      // a side hit only counts when his body really overlaps the bug, not when
      // he passes inside a circle drawn round its middle
      final bodyHit = (hx - ix).abs() < 28 && hy > iy - 14 && hy - 76 < iy + 14;
      if (stomp || bodyHit) {
        if (stomp) {
          killed.add(i);
          insSquash[i] = 0.24;
          // a beetle leaves its shell behind; a hopper does not
          if (kind == 0) shells.add(_Shell(ix, home.dy));
          vy = -420;
          onGround = false;
          hitStop = 0.07;
          _play('stomp');
          _say('voice_stomp');
        } else if (swing > 0.05) {
          killed.add(i);
          _play('stomp');
        } else if (invuln <= 0) {
          _hurt();
        }
      }
      if (swing > 0.05 &&
          (ins - Offset(hx + (facingRight ? 46 : -46), hy - 34)).distance <
              (beans ? 108 : 52)) {
        if (!killed.contains(i)) {
          killed.add(i);
          _play('stomp');
        }
      }
    }

    _updateBoss(dt, prevHy, fallVy);

    // flag: the land's boss stands in front of it, so the level is not over
    // while it is still up
    if (!dead && endPhase == 0 && hx > level.flagX - 20 && (!level.boss || bossDown)) {
      _startEnd();
      return;
    }
    for (final h in hitFx) {
      h[2] += dt;
    }
    hitFx.removeWhere((h) => h[2] > 0.20);
    for (final sp in sparks) {
      sp.life -= dt;
      sp.vy += (sp.kind == 1 ? 1500 : (sp.kind == 2 ? 1300 : 420)) * dt;
      sp.x += sp.vx * dt;
      sp.y += sp.vy * dt;
      if (sp.kind == 2 && sp.y > groundY + 34) sp.life = 0;
    }
    sparks.removeWhere((sp) => sp.life <= 0);

    // the fight is an arena: while the boss is standing, the far side of its
    // stretch of ground is as far as he can go. He could walk straight past her
    // during the few seconds she takes to break out of the ground, reach the
    // end wall and be stuck there with the fight behind him - nothing left to
    // do and no way forward. The wall is only there while she is alive, and it
    // says why when he leans on it.
    if (level.boss && !bossDown && bossArose) {
      final wall = level.bossMax + 8;
      if (hx > wall) {
        hx = wall;
        if (vx > 0) vx = 0;
        if (_bossHintT <= 0) {
          _bossHint = level.bossKind == 1 ? 'لازم تسكتها الأول' : 'لازم تقتله الأول';
          _bossHintT = 1.2;
        }
      }
    }

    _updateCamera(dt);
  }

  // ------------------------------------------------------- the end of a level
  void _startEnd() {
    endPhase = 1;
    endT = 0;
    analog = 0;
    vx = 0;
    stickKnob = Offset.zero;
    facingRight = true;
    _play('win');
    _say('voice_win');
  }

  void _updateEnd(double dt) {
    endT += dt;
    switch (endPhase) {
      case 1: // run the last step to the pole and stop against it
        facingRight = true;
        vx = 240;
        if (hx < level.flagX - 1.0) {
          hx = math.min(level.flagX, hx + 240.0 * dt);
        } else {
          hx = level.flagX;
          vx = 0;
          endPhase = 2;
          endT = 0;
        }
        break;
      case 2: // both hands on it, the beat before he lets himself down
        vx = 0;
        if (endT > 0.28) {
          endPhase = 3;
          endT = 0;
          endFromY = hy;
          endToY = groundY + 70.0;
        }
        break;
      case 3: // down the pole: slow at first, then it takes him
        vx = 0;
        final k = (endT / 0.55).clamp(0.0, 1.0);
        hy = endFromY + (endToY - endFromY) * (k * k);
        if (k >= 1) {
          endPhase = 4;
          endT = 0;
        }
        break;
      case 4: // the last of him settles onto the floor of it
        final k = (endT / 0.22).clamp(0.0, 1.0);
        hy = endToY + 12.0 * k;
        if (k >= 1) {
          endPhase = 5;
          _finishLevel();
        }
        break;
    }
  }

  void _finishLevel() {
    finished = true;
    banner = 'عدينا!';
    bannerT = 0;
    _play('hoe', 0.2);
    Save.write(
      straw: straw,
      owned: ownedMask,
      charIndex: charIndex,
      done: land == 0 ? Save.doneMask | (1 << levelIndex) : null,
      done2: land == 1 ? Save.done2Mask | (1 << levelIndex) : null,
      done3: land == 2 ? Save.done3Mask | (1 << levelIndex) : null,
      done4: land == 3 ? Save.done4Mask | (1 << levelIndex) : null,
      done5: land == 4 ? Save.done5Mask | (1 << levelIndex) : null);
    Save.flush();
  }

  // ------------------------------------------------------------ camera
  // Follows the hero with a dead zone in the middle of the view, eases toward
  // its target instead of snapping, and stops at the level's two ends so the
  // view never shows past the start or past the flag.
  void _updateCamera(double dt) {
    final sz = size.toSize();
    final gr = _gameRect(sz);
    final s = _scaleFor(sz);
    final vw = gr.width / s; // world units visible across the view
    final maxCam = math.max(0.0, level.endX + 40.0 - vw);

    final deadL = camX + vw * 0.38;
    final deadR = camX + vw * 0.62;
    var target = camX;
    if (hx > deadR) {
      target = hx - vw * 0.62;
    } else if (hx < deadL) {
      target = hx - vw * 0.38;
    }
    target = target.clamp(0.0, maxCam);
    camX += (target - camX) * math.min(1.0, dt * 9.0);
    camX = camX.clamp(0.0, maxCam);

    // he can never leave the frame, even while the camera is pinned at an edge
    final margin = 26.0 / s;
    hx = hx.clamp(camX + margin, camX + vw - margin);
  }

  void _hurt() {
    if (demo) return; // the demonstration never costs him a life
    if (invuln > 0 || dead) return;
    if (big) {
      // Mario's rule: the first hit only takes the size off him
      big = false;
      flower = false;
      invuln = 1.6;
      _play('hurt');
      haptics.buzz(60);
      return;
    }
    final deathX = hx; // where he actually fell, before any knockback
    hearts--;
    invuln = 1.2;
    _play('hurt');
    haptics.buzz(60);
    // losing a heart costs him ground, not the level: one step back, away from
    // the way he is facing, but never back into the canal he just came out of
    var nx = hx + (facingRight ? -72.0 : 72.0);
    if (level.water.any((w) => nx > w[0] - 8 && nx < w[1] + 8)) nx = hx;
    hx = math.max(26.0, nx);
    // a life, the way Mario counts them: he comes back at the checkpoint if he
    // has one left, and only the last one ends the run
    lives--;
    hearts = lives; // the old health counter follows the lives, never stale
    // he comes back two steps behind where he fell, never at the top of the
    // level, and never inside the canal he fell into
    var back = deathX - 130.0;
    for (final w in level.water) {
      if (back > w[0] - 30 && back < w[1] + 30) back = w[0] - 44;
    }
    respawnX = math.max(26.0, math.min(back, level.endX - 60));
    dead = true;
    vx = 0;
    vy = 0;
    analog = 0;
    stickKnob = Offset.zero;
    banner = lives > 0 ? 'خسرت قلب' : 'خلصت';
    bannerT = 0;
    // no tap: the level carries on by itself after a short beat
    deathT = lives > 0 ? 1.1 : 1.6;
    // he flashes as he goes down and again when he comes back: the character
    // is what shows the hit, never a heart in the corner
    invuln = 1.4;
    haptics.buzz(140);
  }

  // A bumped block gives up what it holds, then stays quiet. A brick breaks
  // and is gone. This is Mario's rule, wearing our field.
  void _bumpBlock(int i) {
    if (i < 0 || i >= level.blocks.length) return;
    final b = level.blocks[i];
    blockBump[i] = 0.26;
    if (blockUsed.contains(i)) {
      _play('hoe', 0.2);
      return;
    }
    final kind = level.blockKind[i];

    if (kind == blockBrick) {
      blockUsed.add(i);
      _splinters(b.dx, b.dy, facingRight ? 1.0 : -1.0);
      _play('stomp', 0.3);
      // one brick in four was holding a coin: he only finds out by breaking it
      if (((b.dx * 7 + level.index * 13).round()) % 4 == 0) {
        straw += 3;
        Save.write(straw: straw);
        _sparkle(Offset(b.dx, b.dy - 44));
        _play('straw');
      }
      return;
    }

    blockUsed.add(i);
    switch (kind) {
      case blockCoin:
        // a run of coins: three, straight up, the way Mario spills them
        straw += 3;
        Save.write(straw: straw);
        for (var k = 0; k < 3; k++) {
          _sparkle(Offset(b.dx + (k - 1) * 16.0, b.dy - 52 - k * 6));
        }
        _play('straw');
        _say('voice_straw');
        break;
      case blockStraw:
        straw += 8;
        Save.write(straw: straw);
        _sparkle(Offset(b.dx, b.dy - 46));
        tipText = 'حزمة قش: ٨';
        tipT = 1.8;
        _play('straw');
        break;
      case blockLife:
        lives = math.min(5, lives + 1);
        _sparkle(Offset(b.dx, b.dy - 46));
        tipText = 'حياة زيادة';
        tipT = 2.0;
        _play('win');
        haptics.buzz(40);
        break;
      case blockBuff:
        // honey, beans or cane, picked by where the block stands
        powerKind = (i + level.index) % 3;
        powerT = 14;
        tipText = _pwWhat(powerKind);
        tipT = 2.2;
        _sparkle(Offset(b.dx, b.dy - 46));
        _play('win', 0.5);
        break;
      default: // blockItem
        // a mushroom early in the level, the flower once he is deeper in
        pickups.add(
            _Pickup(b.dx, b.dy - 56, -320, level.index >= 2 ? 5 : 4,
                facingRight ? 90.0 : -90.0));
        _play('win', 0.4);
    }
  }

  // verification hook: put an item in the level for a capture
  void debugSpawnPickup(int kind, double x, double y) =>
      pickups.add(_Pickup(x, y, 0, kind));

  // verification hook: bump a block the way his head does
  void debugBump(int i) => _bumpBlock(i);

  // verification hook: the insects' middles, as the collision sees them
  List<double> debugInsectYs() => [
        for (var i = 0; i < level.insects.length; i++)
          level.insects[i].dy - (insLift[i] ?? 0.0)
      ];

  // verification hook: where the insects are right now
  List<double> debugInsectXs() => [
        for (var i = 0; i < level.insects.length; i++)
          level.insects[i].dx + (insOff[i] ?? 0.0)
      ];

  // verification hook: take a death through the same path a real one takes
  void debugDie() {
    hearts = 1;
    invuln = 0;
    _hurt();
  }

  // verification hook: opens a crate through the same path a real hit takes
  void debugHitCrate(int i) {
    if (i < 0 || i >= level.crates.length || opened.contains(i)) return;
    opened.add(i);
    crateHit[i] = 0.5;
    _splinters(level.crates[i].dx, level.crates[i].dy, facingRight ? 1.0 : -1.0);
    pickups.add(_Pickup(level.crates[i].dx, level.crates[i].dy - 56, -320,
        level.crateKind[i], facingRight ? 90.0 : -90.0));
  }

  void startLevel(int index, {double? at}) {
    stopAllAudio();
    levelIndex = index.clamp(0, fieldLevelCount - 1);
    level = buildLevel(levelIndex, land);
    // a restart or a respawn builds a fresh level, so the boss has to go back
    // to its start too: without this the fight kept the old boss position and
    // phase, and dying on a boss came back to a fight that was already broken
    _resetBoss();
    hx = at ?? 120;
    hy = groundY;
    lastSafeX = hx;
    checkpointX = hx;
    hearts = lives;
    // he comes back with a moment of grace, so a bug standing at the checkpoint
    // cannot kill him again before he has moved
    invuln = 1.6;
    vx = 0;
    vy = 0;
    hearts = me.hearts;
    eaten.clear();
    killed.clear();
    opened.clear();
    crateHit.clear();
    pickups.clear();
    shots.clear();
    shells.clear();
    plankAge.clear();
    plankGone.clear();
    powerKind = me.startPower;
    powerT = me.startPower >= 0 ? 9 : 0;
    tipText = '';
    tipT = 0;
    // the camera opens on him, not on the top of the level: coming back two
    // steps behind where he fell must not drag him to the frame edge
    final sz0 = size.toSize();
    final gr0 = _gameRect(sz0);
    final s0 = _scaleFor(sz0);
    final vw0 = s0 > 0 ? gr0.width / s0 : 0.0;
    final maxCam0 = math.max(0.0, level.endX + 40.0 - vw0);
    camX = vw0 > 0 ? (hx - vw0 * 0.38).clamp(0.0, maxCam0) : 0.0;
    finished = false;
    endPhase = 0;
    endT = 0;
    dead = false;
    banner = '';
    bannerT = 0;
    t = 0;
    abPulse = 0;
    _bgPic?.dispose();
    _bgPic = null;
    _bgBandStart = double.negativeInfinity;
  }

  void nextLevel() {
    // On to the next level of this land; off the end of a land, on to the first
    // level of the next one. Twenty levels to a land, so the old `% 3` sent him
    // back to level one after level three and levels four to twenty could never
    // be reached by playing straight through.
    if (levelIndex + 1 < fieldLevelCount) {
      levelIndex += 1;
    } else if (land + 1 < landNames.length) {
      land += 1;
      levelIndex = 0;
    }
    camX = 0;
    _bgPic?.dispose();
    _bgPic = null;
    _bgBandStart = double.negativeInfinity;
    level = buildLevel(levelIndex, land);
    _resetBoss();
    eaten.clear();
    killed.clear();
    opened.clear();
    crateHit.clear();
    pickups.clear();
    powerKind = me.startPower;
    powerT = me.startPower >= 0 ? 9 : 0;
    tipText = '';
    tipT = 0;
    hx = 120;
    hy = groundY;
    lastSafeX = 120;
    vy = 0;
    finished = false;
    endPhase = 0;
    endT = 0;
    banner = '';
    abPulse = 0;
  }

  // ------------------------------------------------------------ render
  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final sz = size.toSize();
    final gr = _gameRect(sz);
    final s = _scaleFor(sz);
    final camY = _camYFor(sz);

    canvas.drawRect(Offset.zero & sz, Paint()..color = const Color(0xFF0B0F14));
    canvas.save();
    canvas.clipRect(gr);
    final sky = Paint()
      ..shader = ui.Gradient.linear(
          Offset(0, gr.top), Offset(0, gr.bottom), [fieldPal.skyTop, fieldPal.skyBottom]);
    canvas.drawRect(gr, sky);
    canvas.scale(s);
    final nudge = shake > 0 ? (shake / 0.2).clamp(0.0, 1.0) : 0.0;
    canvas.translate(-camX + math.sin(t * 92) * shakeAmp * nudge,
        -camY + math.cos(t * 77) * shakeAmp * 0.6 * nudge);
    _ensureBackdrop(camY);
    final pic = _bgPic;
    if (pic != null) {
      canvas.save();
      canvas.translate(_bgBandStart, 0);
      canvas.drawPicture(pic);
      canvas.restore();
    } else {
      _viewX = camX;
      _viewW = designW;
      _drawSceneStatic(canvas, camY);
    }
    _drawSceneLive(canvas);
    canvas.restore();

    _drawHud(canvas, sz, gr);
    _drawDemo(canvas, sz, gr);
    _drawPowerHud(canvas, sz);
    _drawTip(canvas, sz, gr);
  }

  void _ensureBackdrop(double camY) {
    final inside = _bgPic != null &&
        camX >= _bgBandStart &&
        camX + designW <= _bgBandStart + _bandW &&
        camY == _bgCamY;
    if (inside) return;
    // the band must contain the whole view, so it is aligned to the camera and
    // rebuilt only when the view would run off its right edge
    final start = (camX / _bandW).floor() * _bandW;
    final rec = ui.PictureRecorder();
    final pc = Canvas(rec);
    pc.translate(-start, 0); // record in band-local coordinates
    _viewX = start;
    _viewW = _bandW;
    _drawSceneStatic(pc, camY);
    final made = rec.endRecording();
    _bgPic?.dispose();
    _bgPic = made;
    _bgBandStart = start;
    _bgCamY = camY;
  }

  void _drawSceneStatic(Canvas c, double camY) {
    final p = level.land == 4 ? sahraPal : fieldPal;
    c.drawCircle(Offset(camX + 1010, camY + 130), 58, Paint()..color = const Color(0xFFFFF6D0));
    c.drawCircle(Offset(camX + 1010, camY + 130), 72, Paint()..color = const Color(0x33FFFFFF));

    _drawHills(c);
    _drawDecor(c);
    _drawMidDecor(c);

    // ground segments
    for (final seg in level.ground) {
      final x0 = seg[0], x1 = seg[1];
      if (x1 < _viewX - 100 || x0 > _viewX + _viewW + 100) continue;
      final w = x1 - x0;
      c.drawRect(Rect.fromLTWH(x0, groundY, w, 400), Paint()..color = p.soil);
      c.drawRect(Rect.fromLTWH(x0, groundY + 180, w, 220), Paint()..color = p.soilDark);
      for (var r = 0; r < 4; r++) {
        c.drawRect(Rect.fromLTWH(x0, groundY + 52 + r * 44, w, 3),
            Paint()..color = p.soilDark.withValues(alpha: 0.5));
      }
      c.drawRect(Rect.fromLTWH(x0, groundY, w, 22), Paint()..color = p.grass);
      c.drawRect(Rect.fromLTWH(x0, groundY + 18, w, 7), Paint()..color = p.grassDark);
      // grass blades
      for (var x = x0; x < x1; x += 13) {
        final h = 7 + ((x.toInt() * 7) % 9);
        c.drawPath(
          Path()
            ..moveTo(x - 3, groundY + 2)
            ..lineTo(x + (((x.toInt()) % 2 == 0) ? 3 : -3), groundY + 2 - h)
            ..lineTo(x + 3, groundY + 2)
            ..close(),
          Paint()..color = p.grass,
        );
      }
    }

    // obstacles: a palm or a pile of straw, standing on the ground
    for (final ob in level.obstacles) {
      final ox = ob[0], ow = ob[1], oh = ob[2];
      final kind = ob[3];
      if (ox < _viewX - 200 || ox > _viewX + _viewW + 200) continue;
      if (kind == 0) {
        // A palm that is OBVIOUSLY in the play space: it leans, its trunk is
        // twice as thick as the ones in the backdrop, its fronds droop instead
        // of fanning out in a circle, and it stands on a hard shadow. If a
        // player cannot tell it from the scenery, it is a trap, not an obstacle.
        const lean = 16.0;
        final base = Offset(ox, groundY + 2);
        final crown = Offset(ox + lean, groundY - oh);
        c.drawOval(
            Rect.fromCenter(
                center: Offset(ox + 30, groundY + 8), width: 104, height: 20),
            Paint()..color = const Color(0x59000000));
        final trunk = Path()
          ..moveTo(base.dx - 16, base.dy)
          ..quadraticBezierTo(base.dx - 4 + lean * 0.5, groundY - oh * 0.5,
              crown.dx - 9, crown.dy)
          ..lineTo(crown.dx + 9, crown.dy)
          ..quadraticBezierTo(base.dx + 10 + lean * 0.5, groundY - oh * 0.5,
              base.dx + 16, base.dy)
          ..close();
        c.drawPath(trunk, Paint()..color = const Color(0xFF5E3A1E));
        final ring = Paint()
          ..color = const Color(0xFF5E3D22)
          ..strokeWidth = 2.5;
        for (var i = 1; i < 6; i++) {
          final f = i / 6;
          final cx = base.dx + lean * f * f;
          final cy = groundY - oh * f;
          c.drawLine(Offset(cx - 10 + 4 * f, cy), Offset(cx + 10 - 4 * f, cy),
              ring);
        }
        c.drawCircle(Offset(crown.dx - 5, crown.dy + 8), 6,
            Paint()..color = const Color(0xFF5A3A1E));
        c.drawCircle(Offset(crown.dx + 6, crown.dy + 10), 5,
            Paint()..color = const Color(0xFF5A3A1E));
        for (var i = 0; i < 5; i++) {
          final a = -2.5 + i * 0.62;
          final tip = Offset(crown.dx + math.cos(a) * 62,
              crown.dy + math.sin(a) * 30 + 26);
          final mid = Offset(crown.dx + math.cos(a) * 34,
              crown.dy + math.sin(a) * 18 - 8);
          final leaf = Path()
            ..moveTo(crown.dx, crown.dy)
            ..quadraticBezierTo(mid.dx - 10, mid.dy - 12, tip.dx, tip.dy)
            ..quadraticBezierTo(mid.dx + 12, mid.dy + 6, crown.dx, crown.dy)
            ..close();
          c.drawPath(leaf, Paint()..color = const Color(0xFF245F2C));
          c.drawPath(
              Path()
                ..moveTo(crown.dx, crown.dy)
                ..quadraticBezierTo(mid.dx, mid.dy - 2, tip.dx, tip.dy),
              Paint()
                ..color = const Color(0xFF3C8A3F)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.5);
        }
      } else {
        final mound = Rect.fromLTWH(ox - ow / 2, groundY - oh, ow, oh);
        c.drawPath(
            Path()
              ..moveTo(mound.left, groundY + 2)
              ..quadraticBezierTo(
                  mound.center.dx, mound.top - 10, mound.right, groundY + 2)
              ..close(),
            Paint()..color = const Color(0xFFD9A93F));
        c.drawPath(
            Path()
              ..moveTo(mound.left + 6, groundY + 2)
              ..quadraticBezierTo(
                  mound.center.dx, mound.top + 6, mound.right - 6, groundY + 2)
              ..close(),
            Paint()..color = const Color(0xFFEFC968));
        final strand = Paint()
          ..color = const Color(0xFFB8872E)
          ..strokeWidth = 2.5;
        for (var i = 0; i < 7; i++) {
          final t = i / 6;
          final sx = mound.left + 10 + t * (ow - 20);
          c.drawLine(Offset(sx, groundY - 2),
              Offset(sx + 10 - 20 * t, groundY - oh * 0.9 - 6), strand);
        }
      }
    }

    // canal: a real cut with walls, water inside and reeds on the lip
    for (final wtr in level.water) {
      final x0 = wtr[0], x1 = wtr[1], w = x1 - x0;
      if (x1 < _viewX - 100 || x0 > _viewX + _viewW + 100) continue;
      // the water surface sits a little ABOVE the grass line, so the canal
      // reads as a notch cut out of the ground with water in it rather than as
      // a dark slot below the grass, most of which the controls would cover
      const lip = groundY - 14;
      // The canal has to be obvious from a standing start, because the whole of
      // this land is the jump over it. So: a cut you can see the sides of, a
      // water surface brighter than anything else on the ground, depth that
      // darkens as it goes down, and a lit lip on both banks.
      c.drawRect(Rect.fromLTWH(x0, groundY, w, 360),
          Paint()..color = const Color(0xFF2A1B10));
      c.drawRect(Rect.fromLTWH(x0, groundY - 6, 18, 366),
          Paint()..color = const Color(0xFF6B4A2A));
      c.drawRect(Rect.fromLTWH(x1 - 18, groundY - 6, 18, 366),
          Paint()..color = const Color(0xFF6B4A2A));
      c.drawRect(Rect.fromLTWH(x0, groundY - 6, 18, 5),
          Paint()..color = const Color(0xFF9A6E3F));
      c.drawRect(Rect.fromLTWH(x1 - 18, groundY - 6, 18, 5),
          Paint()..color = const Color(0xFF9A6E3F));
      // The bright part of the water has to survive the framing: the control
      // band covers the bottom of the screen, so the first 50 px under the
      // grass line are the part he actually sees.
      final waterRect = Rect.fromLTWH(x0 + 18, lip, w - 36, 334);
      c.drawRect(
          waterRect,
          Paint()
            ..shader = ui.Gradient.linear(
                Offset(0, lip), Offset(0, lip + 200), [
              p.waterTop,
              const Color(0xFF6FC7E4),
              p.water,
              const Color(0xFF123A52),
            ], [0.0, 0.16, 0.5, 1.0]));
      c.drawRect(Rect.fromLTWH(x0 + 18, lip, w - 36, 6),
          Paint()..color = const Color(0xFFF2FCFF));
      for (var i = 0; i < 3; i++) {
        final dx = x0 + 26 + i * ((w - 52) / 3);
        c.drawRect(Rect.fromLTWH(dx, lip + 16, (w - 52) / 5, 4),
            Paint()..color = const Color(0xAAFFFFFF));
      }
      c.drawRect(Rect.fromLTWH(x0 - 16, groundY - 8, 34, 16),
          Paint()..color = p.grass);
      c.drawRect(Rect.fromLTWH(x1 - 18, groundY - 8, 34, 16),
          Paint()..color = p.grass);
      c.drawRect(Rect.fromLTWH(x0 + 14, groundY - 4, 6, 60),
          Paint()..color = const Color(0x66000000));
      c.drawRect(Rect.fromLTWH(x1 - 20, groundY - 4, 6, 60),
          Paint()..color = const Color(0x66000000));
      for (var i = 0; i < 4; i++) {
        c.drawRect(Rect.fromLTWH(x0 - 10 + i * 6.0, groundY - 40, 3, 40),
            Paint()..color = p.reed);
        c.drawRect(Rect.fromLTWH(x1 - 8 + i * 6.0, groundY - 40, 3, 40),
            Paint()..color = p.reed);
      }
    }

    // platforms
    for (final pl in level.platforms) {
      final px = pl[0], py = pl[1], pw = pl[2];
      if (px < _viewX - 200 || px > _viewX + _viewW + 200) continue;
      c.drawRect(Rect.fromLTWH(px - pw / 2, py - 16, pw, 32), Paint()..color = p.platform);
      c.drawRect(Rect.fromLTWH(px - pw / 2, py - 22, pw, 8),
          Paint()..color = const Color(0xFFFFE28A));
    }

  }

  void _drawSceneLive(Canvas c) {
    // land 2: the planks, sagging and cracking before they go, so a fall is
    // something he can see coming
    for (var i = 0; i < level.planks.length; i++) {
      final pl = level.planks[i];
      final px = pl[0], py = pl[1], pw = pl[2];
      if (px < camX - 200 || px > camX + designW + 200) continue;
      final goneAt = plankGone[i];
      if (goneAt != null) {
        final peg = Paint()..color = const Color(0xFF6B4A26);
        c.drawRect(Rect.fromLTWH(px - pw / 2 + 6, py - 6, 6, 26), peg);
        c.drawRect(Rect.fromLTWH(px + pw / 2 - 12, py - 6, 6, 26), peg);
        continue;
      }
      final age = plankAge[i];
      final k = age == null
          ? 0.0
          : ((t - age) / _plankGive).clamp(0.0, 1.0);
      final sag = 8.0 * k;
      final wob = k <= 0 ? 0.0 : math.sin(t * 40) * 2.4 * k;
      final r = Rect.fromCenter(
          center: Offset(px + wob, py + sag), width: pw, height: 18);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)),
          Paint()..color = const Color(0xFFB07A3C));
      c.drawRect(Rect.fromLTWH(r.left, r.top, r.width, 5),
          Paint()..color = const Color(0xFFD9A05B));
      if (k > 0.1) {
        final crack = Path()
          ..moveTo(r.left + r.width * 0.30, r.top)
          ..lineTo(r.left + r.width * 0.36, r.top + r.height * 0.55)
          ..lineTo(r.left + r.width * 0.31, r.bottom);
        c.drawPath(
            crack,
            Paint()
              ..color = const Color(0xFF4A2C12)
              ..strokeWidth = 2
              ..style = PaintingStyle.stroke);
      }
      if (k > 0.55) {
        final crack2 = Path()
          ..moveTo(r.left + r.width * 0.66, r.top)
          ..lineTo(r.left + r.width * 0.61, r.top + r.height * 0.5)
          ..lineTo(r.left + r.width * 0.68, r.bottom);
        c.drawPath(
            crack2,
            Paint()
              ..color = const Color(0xFF4A2C12)
              ..strokeWidth = 2
              ..style = PaintingStyle.stroke);
      }
    }

    // The blocks: mud brick and plaster, the same family as the house and the
    // crates. One frame, one outline, one bevel on both kinds, so a brick and a
    // question block read as two things made by the same hand.
    for (var i = 0; i < level.blocks.length; i++) {
      final b = level.blocks[i];
      if (b.dx < camX - 100 || b.dx > camX + designW + 100) continue;
      final kind = level.blockKind[i];
      final isBrick = kind == blockBrick;
      if (isBrick && blockUsed.contains(i)) continue;
      final used = blockUsed.contains(i);
      final bump = blockBump[i] ?? 0.0;
      final lift = bump > 0 ? -math.sin((1 - bump / 0.26) * math.pi) * 12 : 0.0;
      _drawBlock(c,
          Rect.fromCenter(
              center: Offset(b.dx, b.dy + lift), width: 62, height: 62),
          kind,
          used);
    }

    // crates
    for (var i = 0; i < level.crates.length; i++) {
      final cr = level.crates[i];
      if (cr.dx < camX - 140 || cr.dx > camX + designW + 140) continue;
      final isOpen = opened.contains(i);
      final sh = crateHit[i] ?? 0.0;
      // it rattles when he is close enough to swing, and shakes hard when hit
      final near = !isOpen && (hx - cr.dx).abs() < 95;
      final ox = (sh > 0 ? math.sin(sh * 60) * 7 : 0.0) + (near ? math.sin(t * 26) * 2.4 : 0.0);
      final r = Rect.fromCenter(center: Offset(cr.dx + ox, cr.dy), width: 78, height: 62);
      if (!isOpen) {
        c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(9)),
            Paint()..color = const Color(0xFF8A5A2B));
        c.drawRRect(RRect.fromRectAndRadius(r.deflate(5), const Radius.circular(7)),
            Paint()..color = const Color(0xFFC68C4A));
        c.drawRect(Rect.fromLTWH(r.left + 5, r.top + 11, r.width - 10, 7),
            Paint()..color = const Color(0xFF9A6631));
        c.drawRect(Rect.fromLTWH(r.left + 5, r.bottom - 18, r.width - 10, 7),
            Paint()..color = const Color(0xFF9A6631));
        c.drawRect(Rect.fromLTWH(r.center.dx - 3.5, r.top + 5, 7, r.height - 10),
            Paint()..color = const Color(0xFF9A6631));
        c.drawCircle(Offset(r.center.dx, r.center.dy), 8,
            Paint()..color = const Color(0xFFFFE7A8));
      } else {
        // broken crate: the inside is open, the rim is splintered, and the lid
        // has been knocked off and is still falling away
        final inside = r.deflate(5);
        c.drawRect(inside, Paint()..color = const Color(0xFF2A190B));
        c.drawRect(Rect.fromLTWH(inside.left, inside.bottom - 16, inside.width, 16),
            Paint()..color = const Color(0xFF1B0F06));
        // walls
        c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(9)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 8
              ..color = const Color(0xFF8A5A2B));
        // jagged splintered rim across the top
        final spl = Path()..moveTo(r.left + 2, r.top + 16);
        var sx = r.left + 2.0;
        var up = true;
        while (sx < r.right - 2) {
          spl.lineTo(sx + 8, up ? r.top + 1 : r.top + 13);
          sx += 8;
          up = !up;
        }
        spl
          ..lineTo(r.right - 2, r.top + 18)
          ..lineTo(r.left + 2, r.top + 18)
          ..close();
        c.drawPath(spl, Paint()..color = const Color(0xFFB57A3C));
        // the knocked-off lid, tilting away above the crate
        final fly = sh > 0 ? (0.5 - sh) * 40 : 26.0;
        c.save();
        c.translate(r.center.dx + 26, r.top - 10 - fly);
        c.rotate(-0.5);
        c.drawRect(Rect.fromCenter(center: Offset.zero, width: 58, height: 10),
            Paint()..color = const Color(0xFFC68C4A));
        c.drawRect(Rect.fromCenter(center: const Offset(0, 3), width: 52, height: 3),
            Paint()..color = const Color(0xFF9A6631));
        c.restore();
        // splinters knocked loose
        final spill = Paint()..color = const Color(0xFFB57A3C);
        c.drawRect(Rect.fromLTWH(r.left - 12, r.bottom + 2, 12, 4), spill);
        c.drawRect(Rect.fromLTWH(r.right + 2, r.bottom + 6, 9, 4), spill);
        if (sh > 0) {
          c.drawCircle(
              Offset(cr.dx, cr.dy),
              30 + (0.5 - sh) * 60,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3
                ..color = const Color(0xFFFFE7A8).withValues(alpha: (sh * 1.6).clamp(0.0, 1.0)));
        }
      }
    }

    // shells
    for (final sh in shells) {
      if (sh.x < camX - 80 || sh.x > camX + designW + 80) continue;
      final moving = sh.vx.abs() > 1;
      c.save();
      c.translate(sh.x, sh.y + 4);
      if (moving) c.rotate(sh.spin);
      // the dome
      final dome = Path()
        ..moveTo(-24, 10)
        ..quadraticBezierTo(-24, -18, 0, -18)
        ..quadraticBezierTo(24, -18, 24, 10)
        ..close();
      c.drawPath(dome, Paint()..color = const Color(0xFF6B6A2E));
      c.drawPath(
          dome,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xFF3F3D18));
      // the rim and the seam
      c.drawOval(
          Rect.fromCenter(center: const Offset(0, 10), width: 48, height: 13),
          Paint()..color = const Color(0xFF454418));
      c.drawLine(const Offset(-2, -17), const Offset(-2, 10),
          Paint()
            ..color = const Color(0xFF454418)
            ..strokeWidth = 2);
      c.restore();
    }

    // the thrown prop, spinning as it goes and coming back
    if (propOut > 0) {
      // the trail, oldest and faintest first. Warm gold on the way back, so the
      // return leg looks different from the throw.
      for (var k = 0; k < propTrail.length; k++) {
        final tp = propTrail[k];
        final fade = (1.0 - tp[2] / 0.22).clamp(0.0, 1.0);
        if (fade <= 0.02) continue;
        c.drawCircle(
            Offset(tp[0], tp[1]),
            10.0 * fade + 3.0,
            Paint()
              ..color = (propBack
                      ? const Color(0xFFFFE7A8)
                      : const Color(0xFFF2E6C8))
                  .withValues(alpha: 0.34 * fade));
      }
      c.save();
      c.translate(propX, propY);
      c.rotate(t * 13 * (facingRight ? 1 : -1));
      // a size up in the air: in the hand it is a prop, out there it is the
      // thing he has to keep his eye on
      c.scale(1.45);
      _drawWeapon(
          c,
          me.weapon,
          Paint()
            ..color = const Color(0xFF2A1A10)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
      c.restore();
    }

    // thrown fireballs
    for (final sh in shots) {
      c.drawCircle(Offset(sh.x, sh.y), 15,
          Paint()..color = const Color(0x66FF8A3D));
      c.drawCircle(Offset(sh.x, sh.y), 9,
          Paint()..color = const Color(0xFFFFC24A));
      c.drawCircle(Offset(sh.x, sh.y), 4.5,
          Paint()..color = const Color(0xFFFFF3D2));
    }

    // power-up pickups
    for (final pk in pickups) {
      if (pk.kind == 4 || pk.kind == 5) {
        // the mushroom and the flower are drawn as themselves, not as tokens
        final o = Offset(pk.x, pk.y);
        c.drawCircle(o, 27, Paint()..color = const Color(0x33FFF3D2));
        if (pk.kind == 4) {
          _drawMushroom(c, o);
        } else {
          _drawFlowerItem(c, o);
        }
        continue;
      }
      final pw = _pwColor(pk.kind);
      c.drawCircle(Offset(pk.x, pk.y), 26,
          Paint()..color = pw.withValues(alpha: 0.28));
      c.drawCircle(Offset(pk.x, pk.y), 19, Paint()..color = pw);
      c.drawCircle(Offset(pk.x, pk.y), 19,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xFFFFF3D2));
      _pwIcon(c, pk.kind, Offset(pk.x, pk.y));
    }

    // coins
    for (var i = 0; i < level.coins.length; i++) {
      if (eaten.contains(i)) continue;
      final co = level.coins[i];
      if (co.dx < camX - 60 || co.dx > camX + designW + 60) continue;
      c.drawCircle(co, 13, Paint()..color = const Color(0xFFFFD23F));
      c.drawCircle(co, 8, Paint()..color = const Color(0xFFFFF0A8));
    }

    // الصحراوي's soft sand: a paler patch with ripples, so it is never the
    // same colour as the ground he can stand on
    for (final r in level.sink) {
      if (r[1] < camX - 80 || r[0] > camX + designW + 80) continue;
      final rect = Rect.fromLTWH(r[0], 528, r[1] - r[0], 44);
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(18));
      c.drawRRect(rr, Paint()..color = const Color(0xFFF2E3BE));
      c.drawRRect(
          rr.deflate(1),
          Paint()
            ..color = const Color(0xFF8A6B3A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5);
      for (var k = 0; k < 3; k++) {
        final yy = 538.0 + k * 11.0;
        final wave = Path()
          ..moveTo(rect.left + 10, yy)
          ..quadraticBezierTo(rect.center.dx, yy - 5, rect.right - 10, yy);
        c.drawPath(
            wave,
            Paint()
              ..color = const Color(0xFFB99A63)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      }
      // the pit opens under him while he stands in it
      if (sinkT > 0) {
        final k = (sinkT / 1.25).clamp(0.0, 1.0);
        c.drawOval(
            Rect.fromCenter(
                center: Offset(hx, 556), width: 20 + 34 * k, height: 8 + 10 * k),
            Paint()..color = Color.fromRGBO(90, 68, 36, 0.35 + 0.5 * k));
      }
    }

    // النخل's palms: one frond per palm, and the frond is always there so the
    // cluster always has a visible source. Only the palms that drop something
    // are drawn, so nothing overhead is decoration competing with the hazard.
    for (final d in level.drops) {
      final dx = d[0];
      if (dx < camX - 160 || dx > camX + designW + 160) continue;
      final ph = _dropPhase(t, d[1]);
      final shake = ph == 0 ? math.sin(t * 34.0 + d[1]) * 7.0 : 0.0;
      final spine = Path()
        ..moveTo(dx + shake, 250)
        ..quadraticBezierTo(dx + 12 + shake, 340, dx + shake, 418);
      c.drawPath(
          spine,
          Paint()
            ..color = const Color(0xFF2C6130)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7);
      for (var k = 0; k < 6; k++) {
        final yy = 258.0 + k * 28.0;
        final side = k.isEven ? 1.0 : -1.0;
        final leafP = Path()
          ..moveTo(dx + shake + side * 3, yy)
          ..quadraticBezierTo(dx + shake + side * 40, yy + 12,
              dx + shake + side * 56, yy + 34);
        c.drawPath(
            leafP,
            Paint()
              ..color = const Color(0xFF357A3A)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 10
              ..strokeCap = StrokeCap.round);
      }
      final clusterAt = ph == 1
          ? 418.0 +
              (556.0 - 418.0) *
                  (((t + d[1]) % _dropCycle - _dropShake) / _dropFall)
                      .clamp(0.0, 1.0)
          : 418.0;
      if (ph == 2) {
        c.drawOval(Rect.fromCenter(center: Offset(dx, 556), width: 44, height: 13),
            Paint()..color = const Color(0xFF7A4A18));
        c.drawOval(Rect.fromCenter(center: Offset(dx - 7, 553), width: 24, height: 9),
            Paint()..color = const Color(0xFFA8631F));
        continue;
      }
      if (ph == 3) continue;
      if (ph == 1) {
        c.drawRect(
            Rect.fromLTWH(dx - 4, 418, 8, clusterAt - 418),
            Paint()..color = const Color(0x55E0B85E));
      }
      for (var k = 0; k < 5; k++) {
        final ox = (k - 2) * 8.0;
        final oy = (k.isEven ? 0.0 : 6.0);
        c.drawCircle(Offset(dx + ox + shake, clusterAt + oy), 8.0,
            Paint()..color = const Color(0xFF8C3B1E));
        c.drawCircle(Offset(dx + ox + shake - 2, clusterAt + oy - 2), 2.6,
            Paint()..color = const Color(0xFFC97A3E));
      }
    }

    // الجرن's straw fires: the smoke is the warning, the flame is the danger,
    // the ash is the crossing. Drawn before the insects so nothing he must
    // read is hidden behind them.
    for (final f in level.fires) {
      final fx = f[0], fw = f[1];
      if (fx < camX - 140 || fx > camX + designW + 140) continue;
      final ph = _firePhase(t, f[2]);
      final bed = Rect.fromCenter(
          center: Offset(fx, 554), width: fw * 1.5, height: 13);
      if (ph == 2) {
        // ash: the floor he can walk on, darker than the grass but flat
        c.drawOval(bed, Paint()..color = const Color(0xFF4E4A44));
        c.drawOval(
            Rect.fromCenter(
                center: Offset(fx - fw * 0.22, 552), width: fw * 0.6, height: 6),
            Paint()..color = const Color(0xFF6C665D));
        continue;
      }
      // straw under the fire, present in every beat so the patch is always
      // something he can see coming rather than a hole that appears
      c.drawOval(bed, Paint()..color = const Color(0xFF9A7634));
      c.drawOval(
          Rect.fromCenter(
              center: Offset(fx, 552), width: fw * 1.1, height: 7),
          Paint()..color = const Color(0xFFC49A46));
      if (ph == 0) {
        // the warning has to carry from across the screen, so it is dark and
        // tall rather than a pale wisp against a pale sky
        final q = ((t + f[2]) % _fireCycle) / _fireSmoke;
        for (var k = 0; k < 4; k++) {
          final u = ((q + k * 0.25) % 1.0);
          c.drawCircle(
              Offset(fx + math.sin((u + k) * 6.0) * 7.0, 552.0 - 62.0 * u),
              6.0 + 12.0 * u,
              Paint()
                ..color = Color.fromRGBO(
                    84, 78, 72, (0.85 * (1.0 - u * 0.5)).clamp(0.0, 1.0)));
        }
        // and a few straw ends sticking out of the bed, so the patch reads as
        // straw and not as a rock
        final straw = Paint()
          ..color = const Color(0xFFE0B85E)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        for (var k = 0; k < 4; k++) {
          final sx = fx - fw * 0.6 + k * (fw * 0.4);
          c.drawLine(Offset(sx, 556), Offset(sx + 7, 547), straw);
        }
      } else {
        final q = ((t + f[2]) % _fireCycle - _fireSmoke) / _fireFlame;
        final grow = math.sin(q * math.pi).clamp(0.15, 1.0);
        final hgt = (24.0 + 20.0 * grow) * 1.0;
        final wob = math.sin(t * 9.0 + f[2]) * 2.4;
        Path tongue(double w, double h, double tip) => Path()
          ..moveTo(fx - w / 2, 556)
          ..quadraticBezierTo(fx - w / 2, 556 - h * 0.55, fx + tip, 556 - h)
          ..quadraticBezierTo(fx + w / 2, 556 - h * 0.55, fx + w / 2, 556)
          ..close();
        c.drawOval(
            Rect.fromCenter(
                center: Offset(fx, 552), width: fw * 2.1, height: 18),
            Paint()..color = const Color(0x33FF8A2B));
        c.drawPath(tongue(fw * 1.05, hgt, wob),
            Paint()..color = const Color(0xFFD9481A));
        c.drawPath(tongue(fw * 0.68, hgt * 0.74, wob * 0.7),
            Paint()..color = const Color(0xFFFF9A1E));
        c.drawPath(tongue(fw * 0.34, hgt * 0.44, wob * 0.4),
            Paint()..color = const Color(0xFFFFE38A));
      }
    }

    // insects
    for (var i = 0; i < level.insects.length; i++) {
      if (killed.contains(i) && (insSquash[i] ?? 0.0) <= 0) continue;
      final kind = i < level.insectKind.length ? level.insectKind[i] : 0;
      // the numbers the update stepped it with, not a second copy of the
      // wobble: the bug is drawn exactly where it can hurt him
      final dir = insDir[i] ?? 1.0;
      final anim = insAnim[i] ?? t;
      final ix = level.insects[i].dx +
          (insWobX[i] ?? 0.0) +
          (insOff[i] ?? 0.0);
      final squashed = (insSquash[i] ?? 0.0) > 0.0;
      final iy = squashed
          ? level.insects[i].dy
          : level.insects[i].dy - (insLift[i] ?? 0.0);
      // face the way it is going: the whole bug is mirrored about its own
      // middle, so every leg and wing it already has points the right way
      c.save();
      if (squashed) {
        // a stomped bug is pressed flat into the ground for a beat, and it is
        // drawn on the ground line even if it died in the air
        c.translate(ix, level.insects[i].dy + 6);
        c.scale(1.35, 0.30);
        c.translate(-ix, -(level.insects[i].dy + 6));
      }
      if (dir < 0) {
        c.translate(ix, 0);
        c.scale(-1, 1);
        c.translate(-ix, 0);
      }
      _gait = anim;
      if (level.land == 0) {
        _drawFieldBug(c, kind, ix, iy, t, i);
      } else if (level.land == 1) {
        _drawCanalBug(c, kind, ix, iy, t, i);
      } else if (level.land == 2) {
        _drawGranBug(c, kind, ix, iy, t, i);
      } else if (level.land == 3) {
        _drawNakhlBug(c, kind, ix, iy, t, i);
      } else if (level.land == 4) {
        _drawSahraBug(c, kind, ix, iy, t, i);
      }
      c.restore();
      if (level.land <= 4) continue;
      if (kind == 2) {
        // a flyer: dark body, two wings beating, up where a jump can reach
        final flap = math.sin(t * 18.0 + i) * 6.0;
        c.drawOval(
            Rect.fromCenter(
                center: Offset(ix - 16, iy - 10 - flap), width: 24, height: 11),
            Paint()..color = const Color(0x66E8F3FF));
        c.drawOval(
            Rect.fromCenter(
                center: Offset(ix + 16, iy - 10 - flap), width: 24, height: 11),
            Paint()..color = const Color(0x66E8F3FF));
        c.drawOval(Rect.fromCenter(center: Offset(ix, iy), width: 34, height: 22),
            Paint()..color = const Color(0xFF3B2A4A));
        c.drawCircle(Offset(ix - 11, iy - 4), 3.5, Paint()..color = const Color(0xFF0E0A12));
        c.drawCircle(Offset(ix + 11, iy - 4), 3.5, Paint()..color = const Color(0xFF0E0A12));
      } else if (kind == 1) {
        // a hopper: green body on long back legs
        final leg = math.sin(t * 12.0 + i) * 4.0;
        c.drawOval(Rect.fromCenter(center: Offset(ix, iy), width: 40, height: 24),
            Paint()..color = const Color(0xFF3E7D33));
        c.drawLine(Offset(ix - 12, iy + 8), Offset(ix - 22, iy + 18 + leg),
            Paint()
              ..color = const Color(0xFF274F20)
              ..strokeWidth = 3.5);
        c.drawLine(Offset(ix + 12, iy + 8), Offset(ix + 22, iy + 18 - leg),
            Paint()
              ..color = const Color(0xFF274F20)
              ..strokeWidth = 3.5);
        c.drawCircle(Offset(ix - 13, iy - 7), 3.5, Paint()..color = const Color(0xFF12200E));
        c.drawCircle(Offset(ix + 13, iy - 7), 3.5, Paint()..color = const Color(0xFF12200E));
      } else {
        c.drawOval(Rect.fromCenter(center: Offset(ix, iy), width: 44, height: 26),
            Paint()..color = const Color(0xFF6B3B22));
        c.drawCircle(Offset(ix - 14, iy - 8), 4, Paint()..color = const Color(0xFF2A1710));
        c.drawCircle(Offset(ix + 14, iy - 8), 4, Paint()..color = const Color(0xFF2A1710));
      }
    }

    _drawBoss(c);

    // flag
    c.drawRect(Rect.fromLTWH(level.flagX - 4, groundY - 120, 8, 120),
        Paint()..color = const Color(0xFFEDEDED));
    c.drawPath(
      Path()
        ..moveTo(level.flagX + 4, groundY - 120)
        ..lineTo(level.flagX + 64, groundY - 102)
        ..lineTo(level.flagX + 4, groundY - 84)
        ..close(),
      Paint()..color = const Color(0xFFD93636),
    );

    // the hole at the foot of the pole, and the pole running down into it.
    // It opens when he takes the pole, so the thing he is heading for is
    // already on screen while he slides.
    if (endPhase >= 2) {
      final hx0 = level.flagX;
      // it opens as he takes the pole, over the same beat as the grip
      final open = endPhase == 2 ? (endT / 0.28).clamp(0.0, 1.0) : 1.0;
      // the pit stops above the grass that stands in front of the camera, so it
      // keeps a floor instead of running off the bottom of the screen
      final deep = groundY - 10 + 82.0 * open;
      // the lip is broken earth, not a cut: the edge goes up and down where the
      // ground gave way, which is what makes it read as dug and not as a void
      final lip = <Offset>[
        Offset(hx0 - 60, groundY + 3),
        Offset(hx0 - 48, groundY - 12),
        Offset(hx0 - 34, groundY - 1),
        Offset(hx0 - 15, groundY - 16),
        Offset(hx0 + 3, groundY - 4),
        Offset(hx0 + 24, groundY - 15),
        Offset(hx0 + 43, groundY - 2),
        Offset(hx0 + 60, groundY + 3),
      ];
      Path alongLip(double dy) {
        final q = Path()..moveTo(lip[0].dx, lip[0].dy + dy);
        for (var i = 1; i < lip.length; i++) {
          q.lineTo(lip[i].dx, lip[i].dy + dy);
        }
        return q;
      }
      final pit = alongLip(0)
        ..quadraticBezierTo(hx0 + 42, deep - 18, hx0 + 26, deep)
        ..lineTo(hx0 - 26, deep)
        ..quadraticBezierTo(hx0 - 42, deep - 18, lip[0].dx, lip[0].dy)
        ..close();
      c.drawPath(pit, Paint()..color = const Color(0xFF0E0903));
      c.save();
      c.clipPath(pit);
      // the far wall, a shade lighter, and the floor catching the light: the
      // pit has to have a bottom to fall into
      c.drawRect(Rect.fromLTWH(hx0 - 10, groundY - 10, 62, deep - groundY + 24),
          Paint()..color = const Color(0xFF231708));
      c.drawOval(
          Rect.fromCenter(center: Offset(hx0, deep - 5), width: 56, height: 18),
          Paint()..color = const Color(0xFF4A3016));
      // the cut face of the earth along the top: the thickness of the ground he
      // broke through, drawn as a band and not a line
      final face = alongLip(0)
        ..lineTo(lip[7].dx, lip[7].dy + 7)
        ..lineTo(lip[6].dx, lip[6].dy + 7)
        ..lineTo(lip[5].dx, lip[5].dy + 7)
        ..lineTo(lip[4].dx, lip[4].dy + 7)
        ..lineTo(lip[3].dx, lip[3].dy + 7)
        ..lineTo(lip[2].dx, lip[2].dy + 7)
        ..lineTo(lip[1].dx, lip[1].dy + 7)
        ..close();
      c.drawPath(face, Paint()..color = const Color(0xFF8A5F39));
      c.restore();
      // loose earth heaped round the lip, and the tufts of grass it pushed up
      for (final sgn in [-1.0, 1.0]) {
        c.drawOval(
            Rect.fromCenter(
                center: Offset(hx0 + sgn * 52, groundY + 2), width: 32, height: 14),
            Paint()..color = const Color(0xFF7A5230));
        c.drawOval(
            Rect.fromCenter(
                center: Offset(hx0 + sgn * 66, groundY + 5), width: 18, height: 9),
            Paint()..color = const Color(0xFF6B4526));
        for (var k = 0; k < 3; k++) {
          final bx = hx0 + sgn * (44.0 + k * 7);
          final bh = 8.0 + (k % 2) * 5;
          c.drawPath(
              Path()
                ..moveTo(bx - 3, groundY - 2)
                ..lineTo(bx, groundY - 2 - bh)
                ..lineTo(bx + 3, groundY - 2)
                ..close(),
              Paint()..color = const Color(0xFF4E8F3C));
        }
      }
      // the pole runs down into it, to the floor
      c.drawRect(Rect.fromLTWH(hx0 - 4, groundY - 8, 8, (deep - groundY - 4) * open),
          Paint()..color = const Color(0xFFD8D8D8));
    }

    _drawHero(c);

    // the impact ring, in front of everything: it is the frame that says a
    // hit happened
    for (final h in hitFx) {
      final k = (h[2] / 0.20).clamp(0.0, 1.0);
      final a = (1.0 - k) * 0.95;
      final cx = h[0], cy = h[1];
      final r = 8 + 30 * k;
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5 - 2.5 * k
        ..color = const Color(0xFFFFF3CE).withValues(alpha: a);
      c.drawCircle(Offset(cx, cy), r, ring);
      for (var i = 0; i < 6; i++) {
        final ang = i * math.pi / 3 + 0.26;
        final p1 = Offset(cx + math.cos(ang) * (r + 2), cy + math.sin(ang) * (r + 2));
        final p2 = Offset(cx + math.cos(ang) * (r + 11), cy + math.sin(ang) * (r + 11));
        c.drawLine(p1, p2, Paint()
          ..strokeWidth = 4.0 - 2.2 * k
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFFE9A8).withValues(alpha: a));
      }
    }

    // dust, splinters and water drops, drawn in front so they read clearly
    for (final sp in sparks) {
      final a = (sp.life / sp.maxLife).clamp(0.0, 1.0);
      final col = sp.color.withValues(alpha: a);
      if (sp.kind == 1) {
        c.drawRect(
            Rect.fromCenter(center: Offset(sp.x, sp.y), width: sp.size, height: sp.size * 0.55),
            Paint()..color = col);
      } else {
        c.drawCircle(Offset(sp.x, sp.y), sp.size, Paint()..color = col);
      }
    }
  }

  // ---- the field's own bugs: a scarab, a grasshopper and a bee. Same three
  // behaviours as everywhere else, but the field has its own three creatures
  // now, in the field's colours, so a level never looks like another land.
  // ---- insects -----------------------------------------------------------
  // Fifteen bugs, three to a land, all built from the same few pieces: a soft
  // shadow that sits them on the ground, a domed shell with a highlight, an eye
  // with a catchlight, and one idle motion each so they read as alive at the
  // small size they are actually drawn at. The shape and the palette change per
  // land; the shadow, the highlight and the catchlight do not, and that is what
  // makes the five sets feel like one set.
  // One wing shape for every flying bug, so a bee's wing and a moth's wing look
  // like they came from the same set: an oval, angled back, with one vein.
  void _wing(Canvas c, Offset at, double w, double h, double angle, Paint fill,
      Paint edge, Paint vein) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(angle);
    final r = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    c.drawOval(r, fill);
    c.drawOval(r, edge);
    c.drawLine(Offset(-w * 0.32, 0), Offset(w * 0.30, 0), vein);
    c.restore();
  }

  void _bugShadow(Canvas c, double ix, double iy, double w) {
    c.drawOval(
        Rect.fromCenter(
            center: Offset(ix, iy + 15), width: w, height: w * 0.20),
        Paint()..color = const Color(0x38000000));
  }

  void _bugDome(Canvas c, Rect r, Color base, Color light, Color rim) {
    c.drawOval(r, Paint()..color = base);
    c.drawOval(
        Rect.fromCenter(
            center: Offset(r.center.dx - r.width * 0.10,
                r.center.dy - r.height * 0.24),
            width: r.width * 0.66,
            height: r.height * 0.46),
        Paint()..color = light);
    c.drawOval(
        r,
        Paint()
          ..color = rim
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
  }

  void _bugEye(Canvas c, Offset p, double r, Color dark, {bool closed = false}) {
    if (closed) {
      c.drawLine(
          p + Offset(-r * 1.1, 0),
          p + Offset(r * 1.1, 0),
          Paint()
            ..color = dark
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round);
      return;
    }
    c.drawCircle(p, r, Paint()..color = dark);
    c.drawCircle(p + Offset(-r * 0.34, -r * 0.38), r * 0.40,
        Paint()..color = const Color(0xFFFBF6E4));
  }

  // every bug blinks now and then, on its own rhythm
  bool _blink(double t, int i) => math.sin(t * 1.1 + i * 2.3) > 0.988;

  Paint _leg(Color col, [double w = 2.6]) => Paint()
    ..color = col
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  // ---- الحقل: a scarab, a grasshopper and a bee.
  // One block, drawn the same way for every kind: a mud body with a plaster
  // face, a lit top edge and a shaded bottom, and a dark umber outline. The
  // brick has courses in the same mud; the question blocks carry their mark in
  // the middle and a small motif in the corner that says what is inside.
  // A mushroom in the farm's own colours: a clay cap with cream spots on a
  // plaster stalk, outlined the way every other solid thing in the game is.
  void _drawMushroom(Canvas c, Offset o) {
    const outline = Color(0xFF5A3A16);
    const cap = Color(0xFFB0663A);
    const capLit = Color(0xFFC9814F);
    const stalk = Color(0xFFE9D3A4);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = outline;
    // stalk
    final st = RRect.fromRectAndRadius(
        Rect.fromCenter(center: o.translate(0, 11), width: 17, height: 20),
        const Radius.circular(6));
    c.drawRRect(st, Paint()..color = stalk);
    c.drawRRect(st, line);
    // cap: a wide dome sitting on the stalk
    final dome = Path()
      ..moveTo(o.dx - 21, o.dy + 3)
      ..quadraticBezierTo(o.dx - 21, o.dy - 20, o.dx, o.dy - 20)
      ..quadraticBezierTo(o.dx + 21, o.dy - 20, o.dx + 21, o.dy + 3)
      ..close();
    c.drawPath(dome, Paint()..color = cap);
    c.drawPath(dome, line);
    // the light along the top of the cap
    c.drawPath(
        Path()
          ..moveTo(o.dx - 14, o.dy - 8)
          ..quadraticBezierTo(o.dx - 6, o.dy - 17, o.dx + 5, o.dy - 16),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = capLit);
    // three cream spots
    for (final d in [const Offset(-10, -5), const Offset(2, -11), const Offset(11, -3)]) {
      c.drawCircle(o.translate(d.dx, d.dy), 4.2, Paint()..color = const Color(0xFFF2E2C4));
    }
    // eyes on the stalk, so it reads as a thing that is alive
    c.drawCircle(o.translate(-4, 11), 2.0, Paint()..color = outline);
    c.drawCircle(o.translate(4, 11), 2.0, Paint()..color = outline);
  }

  // The flower: straw-gold petals round a dark middle on a green stem, the same
  // gold and green the levels already use for straw and cane.
  void _drawFlowerItem(Canvas c, Offset o) {
    const outline = Color(0xFF5A3A16);
    const petal = Color(0xFFE8B94F);
    const petalLit = Color(0xFFF6D784);
    const stem = Color(0xFF4C943D);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = outline;
    // stem and a leaf
    c.drawLine(o.translate(0, 4), o.translate(0, 22),
        Paint()
          ..color = stem
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
    c.drawPath(
        Path()
          ..moveTo(o.dx + 1, o.dy + 15)
          ..quadraticBezierTo(o.dx + 14, o.dy + 10, o.dx + 15, o.dy + 20)
          ..quadraticBezierTo(o.dx + 6, o.dy + 20, o.dx + 1, o.dy + 15)
          ..close(),
        Paint()..color = stem);
    // six petals, lit on the upper side
    for (var k = 0; k < 6; k++) {
      final a = -math.pi / 2 + k * math.pi / 3;
      final centre = o.translate(math.cos(a) * 11, math.sin(a) * 11 - 6);
      final r = Rect.fromCenter(center: centre, width: 15, height: 15);
      c.drawOval(r, Paint()..color = petal);
      c.drawOval(r.deflate(1), line);
      c.drawOval(
          Rect.fromCenter(
              center: centre.translate(-1.5, -2.5), width: 7, height: 6),
          Paint()..color = petalLit);
    }
    // the middle
    c.drawCircle(o.translate(0, -6), 6.5, Paint()..color = const Color(0xFF6B4321));
    c.drawCircle(o.translate(-1.5, -7.5), 2.2, Paint()..color = const Color(0xFFC9A06A));
  }

  void _drawBlock(Canvas c, Rect r, int kind, bool used) {
    const outline = Color(0xFF6B4321);
    const mud = Color(0xFFC9A06A);
    const mudDark = Color(0xFF96703F);
    const mudLight = Color(0xFFE3C79B);
    const plaster = Color(0xFFE9D3A4);
    const strawGold = Color(0xFFE0B85E);
    const rr = Radius.circular(8);

    // the shadow it casts on nothing: just enough to lift it off the sky
    c.drawRRect(
        RRect.fromRectAndRadius(r.translate(0, 3), rr),
        Paint()..color = const Color(0x22000000));
    // a soft shade down the body so it reads as a solid lump, not a sticker
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(r, rr));
    c.drawRect(
        Rect.fromLTWH(r.left, r.top + r.height * 0.55, r.width, r.height * 0.45),
        Paint()..color = const Color(0x1A5A3A16));
    c.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, r.height * 0.35),
        Paint()..color = const Color(0x14FFF6DF));
    c.restore();

    if (kind == blockBrick) {
      // mud brick: three courses, the joints staggered the way a wall is
      // actually laid, in a darker bake than the plaster blocks so the two
      // kinds are told apart at a glance
      c.drawRRect(RRect.fromRectAndRadius(r, rr), Paint()..color = const Color(0xFFB08A5A));
      final face = r.deflate(5);
      c.drawRect(face, Paint()..color = const Color(0xFFA9713F));
      final mortar = Paint()
        ..color = const Color(0xFF6E4A2A)
        ..strokeWidth = 2.4;
      final course = face.height / 3;
      for (var row = 1; row < 3; row++) {
        final y = face.top + row * course;
        c.drawLine(Offset(face.left, y), Offset(face.right, y), mortar);
      }
      for (var row = 0; row < 3; row++) {
        final y0 = face.top + row * course;
        final y1 = y0 + course;
        if (row.isEven) {
          // two bricks: one joint in the middle
          final x = face.left + face.width / 2;
          c.drawLine(Offset(x, y0), Offset(x, y1), mortar);
        } else {
          // three bricks: joints a quarter and three quarters across
          for (final f in [0.25, 0.75]) {
            final x = face.left + face.width * f;
            c.drawLine(Offset(x, y0), Offset(x, y1), mortar);
          }
        }
        // each course catches the light along its top edge
        final lit = Paint()
          ..color = const Color(0xFFC6935E)
          ..strokeWidth = 1.8;
        c.drawLine(Offset(face.left + 2, y0 + 1.6),
            Offset(face.right - 2, y0 + 1.6), lit);
      }
      // the face stays clean: at phone size a few straw strokes read as damage
    } else {
      // plaster face over a mud body
      c.drawRRect(RRect.fromRectAndRadius(r, rr), Paint()..color = mud);
      final faceColor = used
          ? const Color(0xFFB49A72)
          : switch (kind) {
              blockCoin => const Color(0xFFEBCB7E),
              blockStraw => strawGold,
              blockLife => const Color(0xFFF2E2C4),
              blockBuff => const Color(0xFFCFE0A8),
              _ => plaster,
            };
      final face = RRect.fromRectAndRadius(r.deflate(5), const Radius.circular(6));
      c.drawRRect(face, Paint()..color = faceColor);
      c.drawRRect(
          face.deflate(1),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0x5580552B));
      if (!used) {
        TextPainter mark(Color col) => TextPainter(
              text: TextSpan(
                  text: '؟',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: col)),
              textDirection: TextDirection.rtl,
            )..layout();
        final hi = mark(const Color(0x66FFF6DF));
        hi.paint(c,
            Offset(r.center.dx - hi.width / 2,
                r.center.dy - hi.height / 2 + 1.5));
        final tp = mark(const Color(0xFF6B4321));
        tp.paint(c,
            Offset(r.center.dx - tp.width / 2, r.center.dy - tp.height / 2 - 1));
        // the corner motif: what is in it
        final ink = Paint()..color = const Color(0xFF6B4321);
        switch (kind) {
          case blockStraw: // three straw ends
            final st = Paint()
              ..color = const Color(0xFF8A6320)
              ..strokeWidth = 2
              ..strokeCap = StrokeCap.round;
            for (var k = 0; k < 3; k++) {
              c.drawLine(Offset(r.right - 15.0 + k * 3, r.bottom - 9),
                  Offset(r.right - 12.0 + k * 3, r.bottom - 17), st);
            }
            break;
          case blockLife: // a small heart
            final hp = _heartPath(Offset(r.right - 13, r.bottom - 13), 5.5);
            c.drawPath(hp, ink);
            break;
          case blockBuff: // a leaf
            c.drawOval(
                Rect.fromCenter(
                    center: Offset(r.right - 13, r.bottom - 13),
                    width: 13,
                    height: 8),
                ink);
            break;
          case blockCoin: // a coin
            c.drawCircle(Offset(r.right - 13, r.bottom - 13), 5, ink);
            break;
        }
      }
    }

    // the same lit top and shaded bottom on both kinds, then one outline
    final lit = Paint()
      ..color = mudLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(r.left + 7, r.top + 2.5), Offset(r.right - 7, r.top + 2.5), lit);
    final shade = Paint()
      ..color = mudDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(r.left + 7, r.bottom - 2.5), Offset(r.right - 7, r.bottom - 2.5), shade);
    c.drawRRect(
        RRect.fromRectAndRadius(r, rr),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = outline);
  }

  void _drawFieldBug(Canvas c, int kind, double ix, double iy, double t, int i) {
    final step = math.sin(_gait * 14.0 + i) * 1.8;
    final blink = _blink(t, i);
    _bugShadow(c, ix, iy, kind == 2 ? 26 : 40);
    if (kind == 0) {
      // a scarab: domed olive shell with a seam and two ridges, a horned head,
      // six legs that step, and a slow breath in the shell
      final legP = _leg(const Color(0xFF3F3D18));
      final breath = 1.0 + math.sin(t * 2.4 + i) * 0.02;
      for (var k = 0; k < 3; k++) {
        final lx = ix - 13 + k * 9.0;
        c.drawLine(Offset(lx, iy + 7),
            Offset(lx - 3, iy + 15 + (k.isEven ? step : -step)), legP);
        c.drawLine(Offset(lx + 2, iy + 7),
            Offset(lx + 5, iy + 15 + (k.isEven ? -step : step)), legP);
      }
      _bugDome(
          c,
          Rect.fromCenter(
              center: Offset(ix, iy),
              width: 40 * breath,
              height: 26 * breath),
          const Color(0xFF6B6A2E),
          const Color(0xFF8F8E45),
          const Color(0xFF454418));
      // the seam down the shell, and the ridge either side of it
      c.drawLine(Offset(ix - 14, iy - 1), Offset(ix + 12, iy - 1),
          Paint()
            ..color = const Color(0xFF454418)
            ..strokeWidth = 1.4);
      for (final dx in [-6.0, 3.0]) {
        c.drawLine(Offset(ix + dx, iy - 8), Offset(ix + dx + 1, iy + 5),
            Paint()
              ..color = const Color(0x55454418)
              ..strokeWidth = 1.2);
      }
      c.drawCircle(Offset(ix + 17, iy - 1), 7.6,
          Paint()..color = const Color(0xFF3F3D18));
      c.drawPath(
          Path()
            ..moveTo(ix + 20, iy - 5)
            ..lineTo(ix + 28, iy - 13)
            ..lineTo(ix + 23, iy - 4)
            ..close(),
          Paint()..color = const Color(0xFF2B2A10));
      _bugEye(c, Offset(ix + 18, iy - 3), 2.2, const Color(0xFF151407),
          closed: blink);
    } else if (kind == 1) {
      // a grasshopper: long body with a pale stripe, one thick folded hind leg,
      // two antennae that sway, and a wing case line
      final legP = _leg(const Color(0xFF3F7A22), 3.2);
      final sway = math.sin(t * 5.0 + i) * 2.4;
      c.drawPath(
          Path()
            ..moveTo(ix - 10, iy + 1)
            ..lineTo(ix - 19, iy - 8)
            ..lineTo(ix - 12, iy + 15),
          legP);
      c.drawOval(Rect.fromCenter(center: Offset(ix, iy), width: 38, height: 18),
          Paint()..color = const Color(0xFF5F9E34));
      c.drawOval(
          Rect.fromCenter(center: Offset(ix - 1, iy - 5), width: 26, height: 6),
          Paint()..color = const Color(0xFF8DC45C));
      c.drawOval(
          Rect.fromCenter(center: Offset(ix - 2, iy - 3), width: 24, height: 7),
          Paint()..color = const Color(0xFFC9D98A));
      // the wing case, one line along the back
      c.drawLine(Offset(ix - 14, iy + 1), Offset(ix + 8, iy - 1),
          Paint()
            ..color = const Color(0xFF3F7A22)
            ..strokeWidth = 1.2);
      c.drawCircle(Offset(ix + 15, iy - 4), 7.2,
          Paint()..color = const Color(0xFF3F7A22));
      _bugEye(c, Offset(ix + 17, iy - 5), 2.0, const Color(0xFF152009),
          closed: blink);
      final feeler = _leg(const Color(0xFF3F7A22), 1.8);
      c.drawLine(Offset(ix + 19, iy - 9), Offset(ix + 29, iy - 18 + sway), feeler);
      c.drawLine(Offset(ix + 17, iy - 10), Offset(ix + 24, iy - 21 + sway), feeler);
      c.drawLine(Offset(ix + 8, iy + 8), Offset(ix + 6, iy + 15), legP);
      c.drawLine(Offset(ix - 3, iy + 8), Offset(ix - 5, iy + 15), legP);
    } else {
      // a bee: banded abdomen, fuzzy thorax, wings with a vein, a stinger, and
      // wings that beat fast enough to blur the eye
      final flap = math.sin(t * 26.0 + i) * 3.4;
      final bob = math.sin(t * 4.0 + i) * 1.6;
      final y = iy + bob;
      final wingFill = Paint()..color = const Color(0xF2FFF8E4);
      final wingEdge = Paint()
        ..color = const Color(0x99B9C4C8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1;
      final vein = Paint()
        ..color = const Color(0x66B9C4C8)
        ..strokeWidth = 0.9;
      _wing(c, Offset(ix - 4, y - 14 - flap), 26, 9, -0.55, wingFill, wingEdge, vein);
      _wing(c, Offset(ix + 5, y - 11 - flap), 20, 8, -0.30, wingFill, wingEdge, vein);
      c.drawOval(Rect.fromCenter(center: Offset(ix - 7, y), width: 24, height: 16),
          Paint()..color = const Color(0xFFF2C23A));
      for (final dx in [-13.0, -7.0, -1.0]) {
        c.drawRect(Rect.fromLTWH(ix + dx, y - 8, 3.2, 16),
            Paint()..color = const Color(0xFF2F2410));
      }
      c.drawOval(Rect.fromCenter(center: Offset(ix + 7, y - 1), width: 19, height: 17),
          Paint()..color = const Color(0xFF8A6A2A));
      c.drawOval(Rect.fromCenter(center: Offset(ix + 6, y - 5), width: 12, height: 7),
          Paint()..color = const Color(0xFFB08A3A));
      // the fur on its back: three short hairs
      for (final d in [-4.0, 0.0, 4.0]) {
        c.drawLine(Offset(ix + 7 + d, y - 9), Offset(ix + 8 + d, y - 13),
            Paint()
              ..color = const Color(0xFF3A2C10)
              ..strokeWidth = 1.3
              ..strokeCap = StrokeCap.round);
      }
      c.drawCircle(Offset(ix + 12, y - 1), 7.4,
          Paint()..color = const Color(0xFF2F2410));
      _bugEye(c, Offset(ix + 13, y - 3), 2.1, const Color(0xFF100D05),
          closed: blink);
      c.drawLine(Offset(ix - 19, y + 1), Offset(ix - 26, y + 2),
          Paint()
            ..color = const Color(0xFF2F2410)
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round);
    }
  }

  // a fixed 0..1 number per bug, so its pace and moods are its own but the
  // same every time the level is played
  double _bugSeed(int i, int count) {
    final v = math.sin((i + 1) * 12.9898 + (count + 1) * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }

  // ---- الترعة: a water spider, a frog and a dragonfly.
  void _drawCanalBug(Canvas c, int kind, double ix, double iy, double t, int i) {
    final blink = _blink(t, i);
    _bugShadow(c, ix, iy, kind == 2 ? 24 : 42);
    if (kind == 0) {
      // a water spider: flat dark body with a lighter carapace, eight legs with
      // knees, and two front legs that feel the air in front of it
      final legP = _leg(const Color(0xFF26404F), 2.2);
      final sway = math.sin(_gait * 9.0 + i) * 1.6;
      final feel = math.sin(t * 2.6 + i) * 3.0;
      for (var k = 0; k < 4; k++) {
        for (final side in [-1.0, 1.0]) {
          final hx = ix + side * (4 + k * 4.0);
          final kx = ix + side * (16 + k * 3.0);
          final ky = iy - 6 - k * 2.0 + sway;
          c.drawPath(
              Path()
                ..moveTo(hx, iy + 2)
                ..lineTo(kx, ky)
                ..lineTo(ix + side * (22 + k * 4.0), iy + 12),
              legP);
        }
      }
      // the two feelers, out in front, always moving
      for (final side in [-1.0, 1.0]) {
        c.drawPath(
            Path()
              ..moveTo(ix + 8, iy - 2)
              ..lineTo(ix + 20, iy - 10 + side * feel)
              ..lineTo(ix + 28, iy - 4 + side * feel),
            _leg(const Color(0xFF26404F), 1.8));
      }
      _bugDome(
          c,
          Rect.fromCenter(center: Offset(ix - 2, iy + 1), width: 30, height: 17),
          const Color(0xFF2F4D63),
          const Color(0xFF43708A),
          const Color(0xFF1E3444));
      c.drawOval(Rect.fromCenter(center: Offset(ix + 13, iy - 1), width: 13, height: 12),
          Paint()..color = const Color(0xFF3F6B7A));
      _bugEye(c, Offset(ix + 15, iy - 3), 1.9, const Color(0xFF0D1A1F),
          closed: blink);
      c.drawCircle(Offset(ix + 18, iy - 2), 1.1, Paint()..color = const Color(0xFF9FC3D0));
    } else if (kind == 1) {
      // a frog: wide squat body with mottling, eyes on top, folded back legs with
      // toes, and a throat that pulses as it breathes
      final body = Paint()..color = const Color(0xFF3F7A5A);
      final legP = _leg(const Color(0xFF2C5C42), 3.4);
      final pulse = 1.0 + math.sin(t * 3.4 + i) * 0.10;
      for (final side in [-1.0, 1.0]) {
        c.drawPath(
            Path()
              ..moveTo(ix + side * 13, iy + 4)
              ..lineTo(ix + side * 20, iy + 10)
              ..lineTo(ix + side * 14, iy + 16),
            legP);
        c.drawLine(Offset(ix + side * 14, iy + 16),
            Offset(ix + side * 17, iy + 17), legP);
      }
      c.drawOval(Rect.fromCenter(center: Offset(ix, iy + 3), width: 40, height: 20),
          body);
      // mottling: three darker patches on the back
      for (final d in [const Offset(-10, 0), const Offset(0, 2), const Offset(9, -1)]) {
        c.drawOval(
            Rect.fromCenter(
                center: Offset(ix + d.dx, iy + 3 + d.dy), width: 9, height: 6),
            Paint()..color = const Color(0xFF316249));
      }
      c.drawOval(Rect.fromCenter(center: Offset(ix, iy - 3), width: 28, height: 12),
          Paint()..color = const Color(0xFF4E8F6A));
      // the throat, pulsing under the chin
      c.drawOval(
          Rect.fromCenter(
              center: Offset(ix + 2, iy + 9), width: 14, height: 8 * pulse),
          Paint()..color = const Color(0xFFD8E9B8));
      for (final side in [-1.0, 1.0]) {
        c.drawCircle(Offset(ix + side * 9, iy - 9), 5, body);
        _bugEye(c, Offset(ix + side * 9, iy - 10), 2.6, const Color(0xFF0D1A12),
            closed: blink);
      }
      c.drawArc(Rect.fromCenter(center: Offset(ix, iy + 6), width: 14, height: 8),
          0.2, 2.7, false,
          Paint()
            ..color = const Color(0xFF1B3A2A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6);
    } else {
      // a dragonfly: a segmented abdomen, two pairs of long wings, big compound
      // eyes, six legs tucked up, and a tip that flicks as it hovers
      final flap = math.sin(t * 30.0 + i) * 2.5;
      final flick = math.sin(t * 5.0 + i) * 2.0;
      final wing = Paint()..color = const Color(0x99DFF3FF);
      final wingEdge = Paint()
        ..color = const Color(0x55A8CFE0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      final vein = Paint()
        ..color = const Color(0x55A8CFE0)
        ..strokeWidth = 0.9;
      final wings = [
        Rect.fromCenter(
            center: Offset(ix - 2, iy - 8 - flap), width: 34, height: 8),
        Rect.fromCenter(
            center: Offset(ix - 2, iy + 6 + flap), width: 30, height: 7),
        Rect.fromCenter(
            center: Offset(ix + 6, iy - 7 - flap), width: 26, height: 7),
        Rect.fromCenter(
            center: Offset(ix + 6, iy + 5 + flap), width: 24, height: 6),
      ];
      for (final r in wings) {
        c.drawOval(r, wing);
        c.drawOval(r, wingEdge);
        c.drawLine(Offset(r.left + 3, r.center.dy), Offset(r.right - 3, r.center.dy), vein);
      }
      // abdomen: three segments, the last one flicking
      for (var k = 0; k < 3; k++) {
        c.drawOval(
            Rect.fromCenter(
                center: Offset(ix - 8 - k * 7.0, iy + 1 + (k == 2 ? flick : 0)),
                width: 11,
                height: 6.5 - k * 0.8),
            Paint()..color = k.isEven ? const Color(0xFF3F6B7A) : const Color(0xFF2F4D63));
      }
      c.drawOval(Rect.fromCenter(center: Offset(ix + 12, iy - 1), width: 15, height: 13),
          Paint()..color = const Color(0xFF2F4D63));
      for (final side in [-1.0, 1.0]) {
        c.drawCircle(Offset(ix + 14, iy - 4 + side * 3.2), 4.2,
            Paint()..color = const Color(0xFF3F7F96));
        _bugEye(c, Offset(ix + 15, iy - 4 + side * 3.2), 2.0,
            const Color(0xFF0D1A1F), closed: blink);
      }
      final legP = _leg(const Color(0xFF2F4D63), 1.6);
      for (var k = 0; k < 3; k++) {
        c.drawLine(Offset(ix - 2 - k * 5.0, iy + 2), Offset(ix - 4 - k * 5.0, iy + 9),
            legP);
      }
    }
  }

  // ---- الجرن: a scorpion, a cricket and a moth.
  void _drawGranBug(Canvas c, int kind, double ix, double iy, double t, int i) {
    final step = math.sin(_gait * 14.0 + i) * 1.8;
    final blink = _blink(t, i);
    _bugShadow(c, ix, iy, kind == 2 ? 24 : 42);
    if (kind == 0) {
      // a scorpion: a tapered body with a plated back, eight legs, two pincers
      // held out in front, and one continuous tail that curves up over the body
      // with the red sting hanging over its head
      final legP = _leg(const Color(0xFF6B4320), 2.2);
      final lift = math.sin(t * 3.0 + i) * 1.5;
      final open = math.sin(t * 2.2 + i) * 2.0;
      for (var k = 0; k < 4; k++) {
        final lx = ix - 12 + k * 6.0;
        final sway = k.isEven ? step : -step;
        c.drawLine(Offset(lx, iy + 5), Offset(lx - 5, iy + 14 + sway), legP);
      }
      // the tail, one stroke from the back of the body up and over, so it reads
      // as a tail and not as a stack of loose beads
      final tailP = Paint()
        ..color = const Color(0xFF7A4C22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final tail = Path()
        ..moveTo(ix - 17, iy - 1)
        ..quadraticBezierTo(ix - 27, iy - 12 - lift, ix - 22, iy - 25 - lift)
        ..quadraticBezierTo(ix - 17, iy - 34 - lift, ix - 8, iy - 32 - lift);
      c.drawPath(tail, tailP);
      // the tail's segments: two short cuts across the stroke, so it reads as
      // a plated tail instead of one bent wire
      final segP = Paint()
        ..color = const Color(0xFF5E3A18)
        ..strokeWidth = 1.4;
      c.drawLine(Offset(ix - 29, iy - 17 - lift), Offset(ix - 21, iy - 10 - lift), segP);
      c.drawLine(Offset(ix - 25, iy - 28 - lift), Offset(ix - 17, iy - 24 - lift), segP);
      // the sting: a bulb with a point hanging forward over the head
      c.drawCircle(Offset(ix - 6, iy - 33 - lift), 4.0,
          Paint()..color = const Color(0xFFC2542A));
      c.drawPath(
          Path()
            ..moveTo(ix - 4, iy - 36 - lift)
            ..lineTo(ix + 3, iy - 33 - lift)
            ..lineTo(ix - 4, iy - 30 - lift)
            ..close(),
          Paint()..color = const Color(0xFFC2542A));
      c.drawCircle(Offset(ix - 7, iy - 34 - lift), 1.5,
          Paint()..color = const Color(0xFFE08A5A));
      // the body: wide at the front, narrowing to the tail
      c.drawOval(Rect.fromCenter(center: Offset(ix - 6, iy + 1), width: 30, height: 17),
          Paint()..color = const Color(0xFF8A5A2B));
      c.drawOval(Rect.fromCenter(center: Offset(ix + 4, iy - 1), width: 26, height: 20),
          Paint()..color = const Color(0xFF96632E));
      c.drawOval(
          Rect.fromCenter(center: Offset(ix + 2, iy - 6), width: 18, height: 8),
          Paint()..color = const Color(0xFFA8703A));
      // the plated back: two arcs across the abdomen
      for (final dx in [-12.0, -6.0]) {
        c.drawArc(
            Rect.fromCenter(center: Offset(ix + dx, iy + 1), width: 8, height: 16),
            -1.2, 2.4, false,
            Paint()
              ..color = const Color(0xFF5E3A18)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2);
      }
      // the pincers: one out in front of the head, one under it, each a fat palm
      // with two short fingers held apart, and they close a little as it walks
      for (final side in [-1.0, 1.0]) {
        final py = iy - 4 + side * 8;
        final px = ix + 16;
        // the arm out of the body, then the claw on the end of it
        c.drawLine(Offset(ix + 6, iy + 1 + side * 4), Offset(px, py),
            _leg(const Color(0xFF8A5A2B), 5.0));
        c.drawOval(Rect.fromCenter(center: Offset(px, py), width: 13, height: 11),
            Paint()..color = const Color(0xFF8A5A2B));
        c.drawOval(
            Rect.fromCenter(center: Offset(px + 1, py - 2), width: 8, height: 6),
            Paint()..color = const Color(0xFFA8703A));
        final gap = 2.2 + open * 0.7;
        c.drawLine(Offset(px + 4, py - 2),
            Offset(px + 11, py - gap), _leg(const Color(0xFF6B4320), 3.2));
        c.drawLine(Offset(px + 4, py + 2),
            Offset(px + 11, py + gap), _leg(const Color(0xFF6B4320), 3.2));
      }
      // the other four legs, so it is not standing on four
      for (var k = 0; k < 2; k++) {
        c.drawLine(Offset(ix - 2 + k * 8.0, iy + 6),
            Offset(ix - 6 + k * 8.0, iy + 15 - step), legP);
      }
      for (final side in [-1.0, 1.0]) {
        _bugEye(c, Offset(ix + 13, iy - 4 + side * 3.4), 1.7,
            const Color(0xFF2B1A0C), closed: blink);
      }
    } else if (kind == 1) {
      // a cricket: brown, longer than a grasshopper, antennae twice its body,
      // a wing case with a seam, and a hind leg with a knee
      final body = Paint()..color = const Color(0xFF6B4320);
      final legP = _leg(const Color(0xFF5A3719), 3.0);
      final sway = math.sin(t * 4.4 + i) * 3.0;
      final bob = math.sin(t * 3.0 + i) * 1.2;
      c.drawPath(
          Path()
            ..moveTo(ix - 8, iy + 2 + bob)
            ..lineTo(ix - 17, iy - 9)
            ..lineTo(ix - 9, iy + 15),
          legP);
      c.drawOval(Rect.fromCenter(center: Offset(ix, iy + bob), width: 36, height: 16),
          body);
      c.drawOval(
          Rect.fromCenter(center: Offset(ix - 2, iy - 3 + bob), width: 24, height: 7),
          Paint()..color = const Color(0xFF8E6136));
      c.drawLine(Offset(ix - 14, iy + 1 + bob), Offset(ix + 8, iy - 1 + bob),
          Paint()
            ..color = const Color(0xFF4A2C12)
            ..strokeWidth = 1.2);
      c.drawCircle(Offset(ix + 15, iy - 3 + bob), 6.6,
          Paint()..color = const Color(0xFF4A2C12));
      _bugEye(c, Offset(ix + 17, iy - 5 + bob), 2.0, const Color(0xFFF4ECC8),
          closed: blink);
      final feeler = _leg(const Color(0xFF5A3719), 1.6);
      c.drawLine(Offset(ix + 19, iy - 7 + bob), Offset(ix + 34, iy - 20 + sway), feeler);
      c.drawLine(Offset(ix + 18, iy - 8 + bob), Offset(ix + 30, iy - 25 + sway), feeler);
      c.drawLine(Offset(ix + 6, iy + 7), Offset(ix + 4, iy + 14), legP);
      c.drawLine(Offset(ix - 4, iy + 7), Offset(ix - 6, iy + 14), legP);
    } else {
      // a moth: pale wide wings with a darker edge and two eyespots, a furry
      // body, feathery antennae, wings beating slowly
      final flap = math.sin(t * 11.0 + i) * 3.2;
      // a warm tan, not cream: cream wings disappear against this land's pale
      // sky, and a flyer he cannot see is worse than no flyer at all
      final wing = Paint()..color = const Color(0xFFE4CF9C);
      final edge = Paint()
        ..color = const Color(0xFF8F6E36)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      _wing(c, Offset(ix - 13, iy - 6 - flap), 27, 20, -0.28, wing, edge, edge);
      _wing(c, Offset(ix + 12, iy - 6 - flap), 25, 19, 0.28, wing, edge, edge);
      for (final side in [-1.0, 1.0]) {
        c.drawCircle(Offset(ix + side * 13, iy - 6 - flap), 3.2,
            Paint()..color = const Color(0xFF8F6E36));
      }
      c.drawOval(Rect.fromCenter(center: Offset(ix, iy), width: 12, height: 22),
          Paint()..color = const Color(0xFF7A4A1E));
      for (final dy in [-3.0, 2.0, 7.0]) {
        c.drawLine(Offset(ix - 5, iy + dy), Offset(ix + 5, iy + dy),
            Paint()
              ..color = const Color(0xFF6B4320)
              ..strokeWidth = 1.2);
      }
      c.drawCircle(Offset(ix, iy - 13), 5,
          Paint()..color = const Color(0xFF6B4320));
      final feeler = _leg(const Color(0xFF6B4320), 1.5);
      final sway = math.sin(t * 4.0 + i) * 1.6;
      c.drawLine(Offset(ix - 2, iy - 17), Offset(ix - 10, iy - 25 + sway), feeler);
      c.drawLine(Offset(ix + 2, iy - 17), Offset(ix + 10, iy - 25 + sway), feeler);
      _bugEye(c, Offset(ix - 2, iy - 14), 1.8, const Color(0xFF2B1A0C),
          closed: blink);
      _bugEye(c, Offset(ix + 2, iy - 14), 1.8, const Color(0xFF2B1A0C),
          closed: blink);
    }
  }

  // ---- النخل: a palm weevil, a locust and a bat.
  void _drawNakhlBug(Canvas c, int kind, double ix, double iy, double t, int i) {
    final step = math.sin(_gait * 14.0 + i) * 1.8;
    final blink = _blink(t, i);
    _bugShadow(c, ix, iy, kind == 2 ? 24 : 42);
    if (kind == 0) {
      // a palm weevil: a long snout with a knob on the end, a hard shell with
      // ridges, six legs, and a snout that dips as it walks
      final legP = _leg(const Color(0xFF4A3A18), 2.2);
      final dip = math.sin(t * 6.0 + i) * 1.4;
      for (var k = 0; k < 3; k++) {
        final lx = ix - 12 + k * 10.0;
        c.drawLine(Offset(lx, iy + 6),
            Offset(lx - 3, iy + 14 + (k.isEven ? step : -step)), legP);
        c.drawLine(Offset(lx + 4, iy + 6),
            Offset(lx + 7, iy + 14 + (k.isEven ? -step : step)), legP);
      }
      _bugDome(
          c,
          Rect.fromCenter(center: Offset(ix - 4, iy), width: 40, height: 22),
          const Color(0xFF8C6A34),
          const Color(0xFFA98449),
          const Color(0xFF4A3A18));
      for (final dx in [-16.0, -8.0, 0.0]) {
        c.drawLine(Offset(ix + dx, iy - 9), Offset(ix + dx, iy + 9),
            Paint()
              ..color = const Color(0xFF4A3A18)
              ..strokeWidth = 1.8);
      }
      c.drawCircle(Offset(ix + 15, iy - 1), 7.2,
          Paint()..color = const Color(0xFF4A3A18));
      c.drawLine(Offset(ix + 20, iy + 1 + dip), Offset(ix + 31, iy + 7 + dip),
          Paint()
            ..color = const Color(0xFF4A3A18)
            ..strokeWidth = 3.0
            ..strokeCap = StrokeCap.round);
      c.drawCircle(Offset(ix + 31, iy + 7 + dip), 2.4,
          Paint()..color = const Color(0xFF3A2C10));
      _bugEye(c, Offset(ix + 16, iy - 4), 2.0, const Color(0xFFF4ECC8),
          closed: blink);
    } else if (kind == 1) {
      // a locust: longer and darker green than the field's grasshopper, with a
      // pale stripe, a pointed head and a hind leg with a knee
      final body = Paint()..color = const Color(0xFF4E7A2A);
      final legP = _leg(const Color(0xFF33541A), 3.2);
      final sway = math.sin(t * 4.8 + i) * 2.6;
      c.drawPath(
          Path()
            ..moveTo(ix - 12, iy + 2)
            ..lineTo(ix - 22, iy - 9)
            ..lineTo(ix - 13, iy + 15),
          legP);
      c.drawOval(Rect.fromCenter(center: Offset(ix, iy), width: 44, height: 17),
          body);
      c.drawOval(
          Rect.fromCenter(center: Offset(ix - 2, iy - 4), width: 30, height: 5),
          Paint()..color = const Color(0xFFB9D48A));
      c.drawPath(
          Path()
            ..moveTo(ix + 14, iy - 7)
            ..lineTo(ix + 25, iy - 3)
            ..lineTo(ix + 14, iy + 4)
            ..close(),
          body);
      _bugEye(c, Offset(ix + 18, iy - 3), 2.0, const Color(0xFF152009),
          closed: blink);
      final feeler = _leg(const Color(0xFF33541A), 1.8);
      c.drawLine(Offset(ix + 22, iy - 6), Offset(ix + 33, iy - 15 + sway), feeler);
      c.drawLine(Offset(ix + 20, iy - 7), Offset(ix + 28, iy - 18 + sway), feeler);
      c.drawLine(Offset(ix + 6, iy + 7), Offset(ix + 4, iy + 14), legP);
      c.drawLine(Offset(ix - 4, iy + 7), Offset(ix - 6, iy + 14), legP);
      c.drawLine(Offset(ix - 14, iy + 1), Offset(ix + 8, iy - 1),
          Paint()
            ..color = const Color(0xFF33541A)
            ..strokeWidth = 1.1);
    } else {
      // a bat: dark green wings with finger lines, a small furry body, two ears
      // that twitch, and a wingbeat that is slower than the insects' buzz
      final flap = math.sin(t * 13.0 + i) * 7.0;
      final ear = math.sin(t * 7.0 + i) * 1.4;
      final wing = Paint()..color = const Color(0xFF2F4A2A);
      final wingLine = Paint()
        ..color = const Color(0xFF223A20)
        ..strokeWidth = 1.3;
      final bodyP = Paint()..color = const Color(0xFF3B3327);
      c.drawPath(
          Path()
            ..moveTo(ix - 2, iy)
            ..lineTo(ix - 27, iy - 7 - flap)
            ..lineTo(ix - 21, iy + 8 + flap * 0.4)
            ..lineTo(ix - 8, iy + 6)
            ..close(),
          wing);
      c.drawPath(
          Path()
            ..moveTo(ix + 2, iy)
            ..lineTo(ix + 27, iy - 7 - flap)
            ..lineTo(ix + 21, iy + 8 + flap * 0.4)
            ..lineTo(ix + 8, iy + 6)
            ..close(),
          wing);
      for (final side in [-1.0, 1.0]) {
        c.drawLine(Offset(ix + side * 4, iy),
            Offset(ix + side * 22, iy - 5 - flap * 0.85), wingLine);
        c.drawLine(Offset(ix + side * 4, iy + 1),
            Offset(ix + side * 19, iy + 6 + flap * 0.3), wingLine);
      }
      c.drawOval(Rect.fromCenter(center: Offset(ix, iy + 1), width: 16, height: 18),
          bodyP);
      for (final side in [-1.0, 1.0]) {
        c.drawPath(
            Path()
              ..moveTo(ix + side * 4, iy - 7)
              ..lineTo(ix + side * (8 + ear), iy - 15 - ear)
              ..lineTo(ix + side * 10, iy - 6)
              ..close(),
            bodyP);
        _bugEye(c, Offset(ix + side * 4, iy - 4), 1.9, const Color(0xFFF4ECC8),
            closed: blink);
      }
      // the two little fangs, because it is a bat and he will look for them
      for (final side in [-1.0, 1.0]) {
        c.drawLine(Offset(ix + side * 2.4, iy + 8), Offset(ix + side * 2.4, iy + 11),
            Paint()
              ..color = const Color(0xFFF4ECC8)
              ..strokeWidth = 1.6);
      }
    }
  }

  // ---- الحد الصحراوي: a sand lizard, a jerboa and a sand wasp. All three are
  // darker than the sand they stand on: a pale bug on pale sand is a hazard he
  // cannot see.
  void _drawSahraBug(Canvas c, int kind, double ix, double iy, double t, int i) {
    final step = math.sin(_gait * 14.0 + i) * 1.8;
    final blink = _blink(t, i);
    _bugShadow(c, ix, iy, kind == 2 ? 24 : 40);
    if (kind == 0) {
      // a sand lizard: long and low, a tail that swings, four legs out to the
      // sides, and dark spots along its back
      final body = Paint()..color = const Color(0xFFA9793C);
      final dark = Paint()..color = const Color(0xFF7A5325);
      final legP = _leg(const Color(0xFF7A5325), 2.6);
      final swing = math.sin(t * 3.6 + i) * 3.0;
      for (final side in [-1.0, 1.0]) {
        c.drawLine(Offset(ix - 8, iy + 3),
            Offset(ix - 13 + side * 2, iy + 12 + side * step), legP);
        c.drawLine(Offset(ix + 8, iy + 3),
            Offset(ix + 5 + side * 2, iy + 12 - side * step), legP);
      }
      c.drawPath(
          Path()
            ..moveTo(ix - 18, iy)
            ..quadraticBezierTo(ix - 28, iy - 4 + swing, ix - 36, iy - 1 + swing)
            ..lineTo(ix - 30, iy + 4)
            ..close(),
          dark);
      c.drawOval(Rect.fromCenter(center: Offset(ix - 4, iy), width: 34, height: 13),
          body);
      for (final d in [const Offset(-10, -1), const Offset(-2, 1), const Offset(6, -1)]) {
        c.drawCircle(Offset(ix + d.dx, iy + d.dy), 1.9, dark);
      }
      c.drawOval(Rect.fromCenter(center: Offset(ix + 13, iy - 1), width: 18, height: 11),
          body);
      c.drawLine(Offset(ix + 21, iy + 1), Offset(ix + 25, iy + 3),
          Paint()
            ..color = const Color(0xFF7A5325)
            ..strokeWidth = 1.4);
      _bugEye(c, Offset(ix + 16, iy - 3), 2.1, const Color(0xFF221606),
          closed: blink);
    } else if (kind == 1) {
      // a jerboa: round body, two long ears that twitch, a tail with a tuft that
      // swings, whiskers, and the big back foot it hops on
      final body = Paint()..color = const Color(0xFFB98F4E);
      final dark = Paint()..color = const Color(0xFF7A5325);
      final legP = _leg(const Color(0xFF7A5325), 3.0);
      final sway = math.sin(t * 6.0 + i) * 2.0;
      final twitch = math.sin(t * 8.0 + i) * 1.6;
      c.drawPath(
          Path()
            ..moveTo(ix - 14, iy + 4)
            ..lineTo(ix - 30, iy - 4 + sway)
            ..lineTo(ix - 34, iy + 4 + sway),
          Paint()
            ..color = const Color(0xFF7A5325)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      c.drawCircle(Offset(ix - 34, iy + 4 + sway), 3.4, dark);
      _bugDome(
          c,
          Rect.fromCenter(center: Offset(ix, iy), width: 30, height: 24),
          const Color(0xFFB98F4E),
          const Color(0xFFD0A868),
          const Color(0xFF7A5325));
      c.drawOval(
          Rect.fromCenter(center: Offset(ix + 4, iy - 10), width: 18, height: 14),
          body);
      for (final side in [-1.0, 1.0]) {
        c.drawOval(
            Rect.fromCenter(
                center: Offset(ix + 4 + side * 6, iy - 20 - twitch * side),
                width: 9,
                height: 15),
            body);
        c.drawOval(
            Rect.fromCenter(
                center: Offset(ix + 4 + side * 6, iy - 20 - twitch * side),
                width: 5,
                height: 10),
            Paint()..color = const Color(0xFFE0C08A));
      }
      _bugEye(c, Offset(ix + 10, iy - 9), 2.1, const Color(0xFF221606),
          closed: blink);
      for (final side in [-1.0, 1.0]) {
        c.drawLine(Offset(ix + 13, iy - 7),
            Offset(ix + 22, iy - 9 + side * 2), _leg(const Color(0xFF7A5325), 1.0));
      }
      c.drawPath(
          Path()
            ..moveTo(ix - 6, iy + 10)
            ..lineTo(ix - 15, iy + 18)
            ..lineTo(ix - 2, iy + 18),
          legP);
      c.drawLine(Offset(ix + 8, iy + 8), Offset(ix + 10, iy + 17), legP);
    } else {
      // a sand wasp: a banded abdomen, a narrow waist, a dark thorax, pale wings
      // with a vein, antennae and a sting
      final flap = math.sin(t * 28.0 + i) * 3.0;
      final bob = math.sin(t * 4.6 + i) * 1.4;
      final y = iy + bob;
      final wing = Paint()..color = const Color(0xE6FFF6D8);
      final wingEdge = Paint()
        ..color = const Color(0x99C8A86A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1;
      final vein = Paint()
        ..color = const Color(0x66C8A86A)
        ..strokeWidth = 0.9;
      _wing(c, Offset(ix - 4, y - 14 - flap), 30, 8, -0.62, wing, wingEdge, vein);
      _wing(c, Offset(ix + 6, y - 12 - flap), 23, 7, -0.38, wing, wingEdge, vein);
      // a long slim abdomen, striped, tapering to the sting
      c.drawOval(Rect.fromCenter(center: Offset(ix - 9, y), width: 26, height: 12),
          Paint()..color = const Color(0xFFE8A13A));
      for (final dx in [-16.0, -10.0, -4.0]) {
        c.drawRect(Rect.fromLTWH(ix + dx, y - 6, 2.6, 12),
            Paint()..color = const Color(0xFF2B2A1C));
      }
      // the waist: a thin link between the abdomen and the thorax
      c.drawLine(Offset(ix + 3, y), Offset(ix + 8, y - 1),
          Paint()
            ..color = const Color(0xFF2B2A1C)
            ..strokeWidth = 3.0
            ..strokeCap = StrokeCap.round);
      c.drawOval(Rect.fromCenter(center: Offset(ix + 9, y - 1), width: 16, height: 14),
          Paint()..color = const Color(0xFF2B2A1C));
      _bugEye(c, Offset(ix + 12, y - 3), 2.1, const Color(0xFFF9F3D8),
          closed: blink);
      final feeler = _leg(const Color(0xFF2B2A1C), 1.4);
      final sway = math.sin(t * 5.0 + i) * 1.4;
      c.drawLine(Offset(ix + 15, y - 7), Offset(ix + 23, y - 13 + sway), feeler);
      c.drawLine(Offset(ix + 14, y - 8), Offset(ix + 20, y - 15 + sway), feeler);
      c.drawLine(Offset(ix - 20, y + 1), Offset(ix - 26, y + 3),
          Paint()
            ..color = const Color(0xFF2B2A1C)
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round);
    }
  }

  // The field's boss: a horned beetle, drawn side on and heavy, because the
  // thing that can end a run has to be the most legible object on the screen.
  void _drawBoss(Canvas c) {
    if (!level.boss) return;
    if (bossDown && bossDownT > 1.6) return;
    // nothing on the field while the warning holds, and then it comes up out
    // of the ground: the first time he sees it, it is arriving
    if (!bossArose && bossIntroT < 1.9) return;
    // the ground breaks first, so the arrival is the ground breaking
    if (!bossArose) _riseGround(c);
    if (level.bossKind == 1) {
      _drawNaddaha(c);
      return;
    }
    if (level.bossKind == 2) {
      _drawGranBoss(c);
      return;
    }
    if (level.bossKind == 3) {
      _drawNakhlBoss(c);
      return;
    }
    if (level.bossKind == 4) {
      _drawSahraBoss(c);
      return;
    }
    final double rise =
        bossArose ? 0.0 : (1.0 - (bossEntryT / 0.95).clamp(0.0, 1.0)) * 190.0;
    if (rise > 0) {
      c.save();
      c.clipRect(Rect.fromLTWH(_viewX - 400, groundY - 430, _viewW + 800, 430 + rise));
      c.translate(0, rise);
    }
    final dir = bossFace.toDouble();
    var squash = 1.0;
    var alpha = 1.0;
    // spent and quiet: it sags, and a slow warm pulse says this is the moment
    if (bossPhase == 3 && !bossDown) {
      squash = 0.93;
      final k = 0.5 + 0.5 * math.sin(bossT * 9.0);
      _warmGlow(c, Offset(bossX, groundY - 64), 118 + k * 14, k);
    }
    if (bossDown) {
      final k = (bossDownT / 1.6).clamp(0.0, 1.0);
      squash = 1.0 - k * 0.6;
      alpha = 1.0 - k * 0.85;
    }
    var x = bossX;
    if (bossPhase == 1) x += math.sin(bossT * 46) * 3.5;
    if (alpha < 1) {
      c.saveLayer(
          Rect.fromLTWH(x - 180, groundY - 240, 360, 260),
          Paint()..color = Colors.white.withValues(alpha: alpha));
    }
    const shell = Color(0xFF3A3520);
    const shellDark = Color(0xFF17150C);
    const hornCol = Color(0xFF0E0C06);
    final body = Offset(x - dir * 10, groundY - 54 * squash);
    final bodyRect =
        Rect.fromCenter(center: body, width: 140, height: 96 * squash);
    c.drawOval(Rect.fromCenter(center: Offset(x, groundY + 1), width: 140, height: 16),
        Paint()..color = const Color(0x44000000));
    // far legs, then the shell, then the near legs: the three layers are what
    // make it read as something standing rather than a lump on the ground
    final farLeg = Paint()
      ..color = const Color(0xFF0C0A05)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final lx = body.dx - dir * 34 + dir * (i * 26);
      c.drawLine(Offset(lx + dir * 8, body.dy + 14 * squash),
          Offset(lx + dir * 20, groundY - 3), farLeg);
    }
    c.drawOval(bodyRect, Paint()..color = shell);
    c.drawOval(
        bodyRect.deflate(2.5),
        Paint()
          ..color = shellDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    // the shell's own light, from the sky above
    c.drawOval(
        Rect.fromCenter(
            center: Offset(body.dx - dir * 14, body.dy - 22 * squash),
            width: 64,
            height: 30 * squash),
        Paint()..color = const Color(0xFF6E6640));
    c.drawOval(
        Rect.fromCenter(
            center: Offset(body.dx - dir * 18, body.dy - 26 * squash),
            width: 40,
            height: 16 * squash),
        Paint()..color = const Color(0xFF8C8352));
    // wing seam
    c.drawPath(
        Path()
          ..moveTo(body.dx - dir * 6, body.dy - 46 * squash)
          ..quadraticBezierTo(body.dx - dir * 30, body.dy, body.dx - dir * 10,
              body.dy + 46 * squash),
        Paint()
          ..color = const Color(0xFF14120A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    // head, jaw and horn at the front
    final headC = Offset(body.dx + dir * 62, body.dy + 4 * squash);
    c.drawCircle(headC, 31 * squash, Paint()..color = const Color(0xFF23200F));
    c.drawCircle(
        headC,
        31 * squash,
        Paint()
          ..color = shellDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    final jaw = Path()
      ..moveTo(headC.dx + dir * 18, headC.dy + 14 * squash)
      ..lineTo(headC.dx + dir * 40, headC.dy + 10 * squash)
      ..lineTo(headC.dx + dir * 20, headC.dy + 28 * squash)
      ..close();
    c.drawPath(jaw, Paint()..color = hornCol);
    final horn = Path()
      ..moveTo(headC.dx - dir * 10, headC.dy - 26 * squash)
      ..quadraticBezierTo(headC.dx + dir * 58, headC.dy - 48 * squash,
          headC.dx + dir * 42, headC.dy - 98 * squash)
      ..quadraticBezierTo(headC.dx + dir * 30, headC.dy - 54 * squash,
          headC.dx - dir * 30, headC.dy - 4 * squash)
      ..close();
    c.drawPath(horn, Paint()..color = hornCol);
    c.drawPath(
        horn,
        Paint()
          ..color = const Color(0xFF4A4430)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    c.drawCircle(Offset(headC.dx + dir * 12, headC.dy - 2 * squash), 8.0,
        Paint()
          ..color = bossPhase == 3 && !bossDown
              ? const Color(0xFF9A9384)
              : Colors.white);
    c.drawCircle(Offset(headC.dx + dir * 15, headC.dy - 2 * squash), 3.6,
        Paint()..color = const Color(0xFF0E0C06));
    final nearLeg = Paint()
      ..color = const Color(0xFF0E0C06)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 2; i++) {
      final lx = body.dx + dir * (6 + i * 30);
      c.drawLine(Offset(lx, body.dy + 30 * squash),
          Offset(lx + dir * 10, groundY - 2), nearLeg);
    }
    // the fight is readable: one pip per hit left, over its head
    for (var i = 0; i < (rise > 0 ? 0 : bossMaxHp); i++) {
      final px = x - (bossMaxHp - 1) * 13.0 + i * 26.0;
      c.drawCircle(Offset(px, groundY - 132), 9.5,
          Paint()..color = const Color(0xCC14110B));
      c.drawCircle(Offset(px, groundY - 132), i < bossHp ? 6.5 : 4.0,
          Paint()..color = i < bossHp ? const Color(0xFFE8C25A) : const Color(0x66FFFFFF));
    }
    if (bossFlash > 0) {
      c.drawOval(bodyRect,
          Paint()..color = Colors.white.withValues(alpha: bossFlash * 1.4));
    }
    if (alpha < 1) c.restore();
    if (rise > 0) c.restore();
  }

  // The ground breaks before it comes up: a hole, dirt thrown up on both sides
  // and cracks running out from it. Without this the arrival is a figure
  // fading in, which reads as decoration.
  void _riseGround(Canvas c) {
    final t = (bossEntryT / 0.95).clamp(0.0, 1.0);
    final w = 34 + 120 * t;
    final cx = bossX;
    c.drawOval(
        Rect.fromCenter(
            center: Offset(cx, groundY + 2), width: w, height: 16 + 10 * t),
        Paint()..color = const Color(0xFF2A1B10));
    c.drawOval(
        Rect.fromCenter(
            center: Offset(cx, groundY + 3),
            width: w * 0.72,
            height: 10 + 6 * t),
        Paint()..color = const Color(0xFF140C06));
    final lift = math.sin(t * math.pi);
    for (var s = -1.0; s <= 1.0; s += 2.0) {
      final mh = 26 + 40 * lift;
      c.drawPath(
          Path()
            ..moveTo(cx + s * w * 0.55, groundY + 2)
            ..quadraticBezierTo(
                cx + s * w * 0.95, groundY - mh, cx + s * w * 1.5, groundY + 2)
            ..close(),
          Paint()..color = const Color(0xFF6B4A2A));
      c.drawPath(
          Path()
            ..moveTo(cx + s * w * 0.62, groundY + 2)
            ..quadraticBezierTo(cx + s * w * 0.95, groundY - mh * 0.58,
                cx + s * w * 1.24, groundY + 2)
            ..close(),
          Paint()..color = const Color(0xFF835C33));
    }
    final crack = Paint()
      ..color = const Color(0xFF2A1B10)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 5; i++) {
      final s = i.isEven ? 1.0 : -1.0;
      final len = (30 + 70 * t) * (0.5 + 0.14 * i);
      c.drawLine(Offset(cx + s * w * 0.4, groundY + 1),
          Offset(cx + s * (w * 0.4 + len), groundY + 4), crack);
    }
  }

  // A soft disc of light, so "this is the moment to hit it" is a glow and not
  // a flat coin stuck behind the thing.
  void _warmGlow(Canvas c, Offset at, double r, double k) {
    final col = Color.fromRGBO(255, 226, 138, 0.20 + 0.12 * k);
    c.drawCircle(
        at,
        r,
        Paint()
          ..shader = RadialGradient(colors: [col, col.withValues(alpha: 0.0)])
              .createShader(Rect.fromCircle(center: at, radius: r)));
  }

  // ------------------------------------------------------------- النداهة
  // The shape he picked: a woman in a black tarha standing at the edge of the
  // dawn, her face pale and her eyes black. She is drawn as a still figure,
  // not a cartoon: the tarha falls to her waist, the dress is one dark bell to
  // the ground, and the only thing that ever moves is the call.
  // ---- الحد الصحراوي boss: the lizard king
  // Long and low, with a spiny ridge down its back and a tail that drags a
  // line in the sand: it is built to look like it is about to run at him.
  void _drawSahraBoss(Canvas c) {
    final dir = bossFace.toDouble();
    final x = bossX;
    final down = bossDown ? (bossDownT / 1.6).clamp(0.0, 1.0) : 0.0;
    final alpha = bossDown ? 1.0 - down * 0.85 : 1.0;
    final gy = groundY + down * 20;
    final hide = Color(bossVariant == 1
        ? 0xFF8A6B3A
        : (bossVariant == 2 ? 0xFF9C5A2E : 0xFFA9834E));
    final hideDark = Color(bossVariant == 1
        ? 0xFF5E4622
        : (bossVariant == 2 ? 0xFF6B3A18 : 0xFF7A5C2E));
    const edge = Color(0xFF3B2A12);
    const gold = Color(0xFFE8C547);
    const goldEdge = Color(0xFF8A6A12);
    final crouch = bossPhase == 1 ? 8.0 : 0.0;

    if (alpha < 1) {
      c.saveLayer(
          Rect.fromLTWH(_viewX - 60, groundY - 260, _viewW + 120, 320),
          Paint()..color = Colors.white.withValues(alpha: alpha));
    }
    c.drawOval(
        Rect.fromCenter(center: Offset(x, groundY + 2), width: 260, height: 22),
        Paint()..color = const Color(0x44000000));

    final bodyY = gy - 62 + crouch;
    // the tail: a long curve dragging behind, swishing
    final swish = math.sin(t * 2.2) * 10.0 + (bossPhase == 1 ? 16.0 : 0.0);
    final tail = Path()
      ..moveTo(x - dir * 70, bodyY + 6)
      ..quadraticBezierTo(x - dir * 150, bodyY + 22 + swish,
          x - dir * 235, bodyY - 4 + swish * 1.6)
      ..quadraticBezierTo(x - dir * 170, bodyY + 34 + swish,
          x - dir * 76, bodyY + 24)
      ..close();
    c.drawPath(tail, Paint()..color = hide);
    c.drawPath(
        tail,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
    // legs: four, bent, planted
    final legP = Paint()
      ..color = edge
      ..strokeWidth = 17
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final legIn = Paint()
      ..color = hideDark
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final fx in [-46.0, 34.0]) {
      for (final side in [-1.0, 1.0]) {
        final bx = x + dir * fx;
        final kx = bx + side * 38;
        final ky = bodyY + 34;
        final ex = bx + side * 60;
        final path = Path()
          ..moveTo(bx, bodyY + 22)
          ..lineTo(kx, ky)
          ..lineTo(ex, gy - 2);
        c.drawPath(path, legP);
        c.drawPath(path, legIn);
      }
    }
    // body and head
    c.drawOval(
        Rect.fromCenter(
            center: Offset(x, bodyY), width: 186, height: 92 - crouch),
        Paint()..color = hide);
    c.drawOval(
        Rect.fromCenter(
            center: Offset(x, bodyY), width: 186, height: 92 - crouch),
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5);
    final hx0 = x + dir * 96;
    final hy0 = bodyY - 8;
    c.drawOval(Rect.fromCenter(center: Offset(hx0, hy0), width: 92, height: 62),
        Paint()..color = hide);
    c.drawOval(Rect.fromCenter(center: Offset(hx0, hy0), width: 92, height: 62),
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
    // jaw line and mouth
    c.drawPath(
        Path()
          ..moveTo(hx0 + dir * 10, hy0 + 20)
          ..quadraticBezierTo(hx0 + dir * 34, hy0 + 24, hx0 + dir * 44, hy0 + 10),
        Paint()
          ..color = edge
          ..strokeWidth = 3.5);
    // the spiny ridge, one spine per plate
    for (var i = 0; i < 6; i++) {
      final sx = x - dir * (60 - i * 26);
      final sy = bodyY - 34 + (i < 2 ? 6 : 0);
      final spike = Path()
        ..moveTo(sx - 10, sy + 8)
        ..lineTo(sx, sy - 18 - (i == 3 ? 6 : 0))
        ..lineTo(sx + 10, sy + 8)
        ..close();
      c.drawPath(spike, Paint()..color = hideDark);
      c.drawPath(
          spike,
          Paint()
            ..color = edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5);
    }
    // the eye: it goes hot when it is about to come
    final hot = bossPhase == 1 || bossPhase == 2;
    c.drawCircle(Offset(hx0 + dir * 16, hy0 - 8), 12,
        Paint()..color = hot ? const Color(0xFFFF7043) : const Color(0xFFF4D03F));
    c.drawCircle(
        Offset(hx0 + dir * 16, hy0 - 8),
        12,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    c.drawOval(
        Rect.fromCenter(
            center: Offset(hx0 + dir * 18, hy0 - 8), width: 5, height: 14),
        Paint()..color = const Color(0xFF1A1008));
    c.drawCircle(
        Offset(hx0 + dir * 12, hy0 - 14), 2.6, Paint()..color = Colors.white70);
    // what makes it the king: a crown, two horns, or a gold chain
    if (!bossDown && bossVariant == 0) {
      final crown = Path()
        ..moveTo(hx0 - 26, hy0 - 30)
        ..lineTo(hx0 - 26, hy0 - 48)
        ..lineTo(hx0 - 12, hy0 - 36)
        ..lineTo(hx0, hy0 - 56)
        ..lineTo(hx0 + 12, hy0 - 36)
        ..lineTo(hx0 + 26, hy0 - 48)
        ..lineTo(hx0 + 26, hy0 - 30)
        ..close();
      c.drawPath(crown, Paint()..color = gold);
      c.drawPath(
          crown,
          Paint()
            ..color = goldEdge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    } else if (!bossDown && bossVariant == 1) {
      for (final side in [-1.0, 1.0]) {
        final horn = Path()
          ..moveTo(hx0 + side * 14, hy0 - 24)
          ..quadraticBezierTo(hx0 + side * 30, hy0 - 58, hx0 + side * 8, hy0 - 72)
          ..quadraticBezierTo(hx0 + side * 4, hy0 - 46, hx0 + side * 2, hy0 - 28)
          ..close();
        c.drawPath(horn, Paint()..color = gold);
        c.drawPath(
            horn,
            Paint()
              ..color = goldEdge
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3);
      }
    } else if (!bossDown && bossVariant == 2) {
      // a gold chain round the neck, where the head meets the body
      final nx = x + dir * 44;
      final ny = bodyY - 6;
      c.drawArc(
          Rect.fromCenter(center: Offset(nx, ny), width: 54, height: 54),
          0.35,
          2.4,
          false,
          Paint()
            ..color = gold
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5);
      for (var i = 0; i < 3; i++) {
        final a = 0.9 + i * 0.8;
        c.drawCircle(Offset(nx + math.cos(a) * 27, ny + math.sin(a) * 27), 4.5,
            Paint()..color = gold);
      }
    }
    if (alpha < 1) c.restore();
    if (bossPhase == 3 && !bossDown) {
      final k = 0.5 + 0.5 * math.sin(bossT * 9.0);
      _warmGlow(c, Offset(x, bodyY), 160 + k * 16, k);
    }
  }

  // ---- النخل boss: the great bat
  // It hangs above the flag and drops on him, so it is drawn around bossY
  // rather than the ground: wings, a heavy body, two ears, and a crown that
  // says this is the end of the land.
  void _drawNakhlBoss(Canvas c) {
    final x = bossX;
    final y = bossY == 0 ? groundY - 140.0 : bossY;
    final down = bossDown ? (bossDownT / 1.6).clamp(0.0, 1.0) : 0.0;
    final alpha = bossDown ? 1.0 - down * 0.85 : 1.0;
    final body = Color(bossVariant == 1
        ? 0xFF4A3550
        : (bossVariant == 2 ? 0xFF3A2A22 : 0xFF3E3048));
    final membrane = Color(bossVariant == 1
        ? 0xFF6E4A6A
        : (bossVariant == 2 ? 0xFF5C4030 : 0xFF5C4460));
    const edge = Color(0xFF201826);
    const gold = Color(0xFFE8C547);
    const goldEdge = Color(0xFF8A6A12);

    // the shadow tells him how high it is
    final h = (groundY - y).clamp(0.0, 260.0);
    c.drawOval(
        Rect.fromCenter(
            center: Offset(x, groundY + 2),
            width: 210 - h * 0.45,
            height: 20 - h * 0.03),
        Paint()..color = Color.fromRGBO(0, 0, 0, 0.16 + 0.12 * (1 - h / 260)));

    if (alpha < 1) {
      c.saveLayer(
          Rect.fromLTWH(_viewX - 60, y - 220, _viewW + 120, 460),
          Paint()..color = Colors.white.withValues(alpha: alpha));
    }

    // wings: folded while hanging, spread for the tell, swept back in the drop
    double spread;
    double flap;
    if (bossPhase == 1) {
      spread = 1.0;
      flap = math.sin(bossT * 30.0) * 6.0;
    } else if (bossPhase == 2) {
      spread = 0.55;
      flap = -10.0;
    } else if (bossPhase == 3) {
      spread = 0.7;
      flap = 8.0 + math.sin(bossT * 6.0) * 3.0;
    } else {
      spread = 0.45;
      flap = math.sin(t * 3.0) * 4.0;
    }
    for (final side in [-1.0, 1.0]) {
      final wx = x + side * (54 + 66 * spread);
      final wy = y - 26 - flap + (1 - spread) * 34;
      final tip = x + side * (150 * spread + 30);
      final tipy = y - 8 - flap * 1.4 + (1 - spread) * 56;
      final wing = Path()
        ..moveTo(x + side * 26, y - 34)
        ..quadraticBezierTo(wx, wy - 44, tip, tipy)
        ..quadraticBezierTo(wx + side * 10, wy + 40, x + side * 22, y + 26)
        ..close();
      c.drawPath(wing, Paint()..color = membrane);
      c.drawPath(
          wing,
          Paint()
            ..color = edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4);
      for (var i = 0; i < 3; i++) {
        final k = 0.3 + i * 0.24;
        c.drawLine(
            Offset(x + side * 24, y - 24),
            Offset(x + side * (24 + (tip - x - side * 24) * k),
                tipy + (y - tipy) * (1 - k) - 6),
            Paint()
              ..color = edge.withValues(alpha: 0.45)
              ..strokeWidth = 3);
      }
    }
    // body
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 92, height: 108),
        Paint()..color = body);
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 92, height: 108),
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
    c.drawOval(
        Rect.fromCenter(center: Offset(x, y + 16), width: 58, height: 62),
        Paint()..color = const Color(0xFF5A4A66).withValues(alpha: 0.75));
    // feet
    for (final side in [-1.0, 1.0]) {
      c.drawLine(Offset(x + side * 22, y + 44), Offset(x + side * 26, y + 62),
          Paint()
            ..color = edge
            ..strokeWidth = 7
            ..strokeCap = StrokeCap.round);
      for (var i = -1; i <= 1; i++) {
        c.drawLine(Offset(x + side * 26, y + 62),
            Offset(x + side * 26 + i * 8, y + 74),
            Paint()
              ..color = edge
              ..strokeWidth = 4
              ..strokeCap = StrokeCap.round);
      }
    }
    // head
    final hy0 = y - 54;
    c.drawOval(Rect.fromCenter(center: Offset(x, hy0), width: 74, height: 62),
        Paint()..color = body);
    c.drawOval(Rect.fromCenter(center: Offset(x, hy0), width: 74, height: 62),
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
    // ears
    for (final side in [-1.0, 1.0]) {
      final ear = Path()
        ..moveTo(x + side * 18, hy0 - 24)
        ..quadraticBezierTo(x + side * 44, hy0 - 74, x + side * 40, hy0 - 92)
        ..quadraticBezierTo(x + side * 24, hy0 - 62, x + side * 6, hy0 - 30)
        ..close();
      c.drawPath(ear, Paint()..color = body);
      c.drawPath(
          ear,
          Paint()
            ..color = edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5);
      c.drawPath(
          Path()
            ..moveTo(x + side * 22, hy0 - 36)
            ..quadraticBezierTo(x + side * 34, hy0 - 62, x + side * 33, hy0 - 74)
            ..quadraticBezierTo(x + side * 26, hy0 - 56, x + side * 16, hy0 - 38)
            ..close(),
          Paint()..color = const Color(0xFF7A5A72));
    }
    // eyes: the tell turns them hot
    final hot = bossPhase == 1 || bossPhase == 2;
    for (final side in [-1.0, 1.0]) {
      final ex = x + side * 18;
      final ey = hy0 - 6;
      c.drawCircle(
          Offset(ex, ey),
          11,
          Paint()
            ..color = hot ? const Color(0xFFFF7043) : const Color(0xFFFFD166));
      c.drawCircle(
          Offset(ex, ey),
          11,
          Paint()
            ..color = edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5);
      c.drawCircle(Offset(ex + 1, ey), 4.5,
          Paint()..color = const Color(0xFF1A1018));
      c.drawCircle(Offset(ex - 3, ey - 4), 2.4, Paint()..color = Colors.white70);
    }
    // fangs
    for (final side in [-1.0, 1.0]) {
      c.drawPath(
          Path()
            ..moveTo(x + side * 10, hy0 + 22)
            ..lineTo(x + side * 14, hy0 + 34)
            ..lineTo(x + side * 4, hy0 + 24)
            ..close(),
          Paint()..color = Colors.white);
    }
    // what makes it the boss of the grove: a crown, gold rings, or a mask
    if (!bossDown && bossVariant == 0) {
      final crown = Path()
        ..moveTo(x - 30, hy0 - 40)
        ..lineTo(x - 30, hy0 - 58)
        ..lineTo(x - 15, hy0 - 46)
        ..lineTo(x, hy0 - 68)
        ..lineTo(x + 15, hy0 - 46)
        ..lineTo(x + 30, hy0 - 58)
        ..lineTo(x + 30, hy0 - 40)
        ..close();
      c.drawPath(crown, Paint()..color = gold);
      c.drawPath(
          crown,
          Paint()
            ..color = goldEdge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    } else if (!bossDown && bossVariant == 1) {
      for (final side in [-1.0, 1.0]) {
        c.drawCircle(
            Offset(x + side * 34, hy0 - 62),
            7,
            Paint()
              ..color = gold
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4);
      }
    } else if (!bossDown && bossVariant == 2) {
      // a gold collar with a stone in it, round its neck: it still has its
      // face, which is the thing he has to read
      final collar = Path()
        ..moveTo(x - 34, hy0 + 26)
        ..quadraticBezierTo(x, hy0 + 52, x + 34, hy0 + 26)
        ..quadraticBezierTo(x, hy0 + 40, x - 34, hy0 + 26)
        ..close();
      c.drawPath(collar, Paint()..color = gold);
      c.drawPath(
          collar,
          Paint()
            ..color = goldEdge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
      c.drawPath(
          Path()
            ..moveTo(x, hy0 + 40)
            ..lineTo(x + 9, hy0 + 52)
            ..lineTo(x, hy0 + 64)
            ..lineTo(x - 9, hy0 + 52)
            ..close(),
          Paint()..color = const Color(0xFFC0392B));
    }
    if (alpha < 1) c.restore();
    if (bossPhase == 3 && !bossDown) {
      final k = 0.5 + 0.5 * math.sin(bossT * 9.0);
      _warmGlow(c, Offset(x, y), 150 + k * 16, k);
    }
  }

  // ---- الجرن boss: the scorpion king
  // Drawn from the same parts as the land's own scorpion, four times the size:
  // a plated back, a tail that lifts for the tell and drives down for the
  // sting, two pincers, and a crown, because it is the end of the land.
  void _drawGranBoss(Canvas c) {
    final dir = bossFace.toDouble();
    final down = bossDown ? (bossDownT / 1.6).clamp(0.0, 1.0) : 0.0;
    var x = bossX;
    final alpha = bossDown ? 1.0 - down * 0.85 : 1.0;
    final gy = groundY + down * 26;
    final shell = Color(bossVariant == 1
        ? 0xFF8E6B4A
        : (bossVariant == 2 ? 0xFFA0522D : 0xFFB5651D));
    final shellEdge = Color(bossVariant == 1
        ? 0xFF3E2A18
        : (bossVariant == 2 ? 0xFF4A1F08 : 0xFF5A2C0A));
    final shellDark = Color(bossVariant == 1
        ? 0xFF5C412A
        : (bossVariant == 2 ? 0xFF6E3413 : 0xFF7A3E10));
    final shellLight = Color(bossVariant == 1
        ? 0xFFC2AC8E
        : (bossVariant == 2 ? 0xFFC97B4A : 0xFFD98A3D));
    final sting = Color(bossVariant == 2 ? 0xFF8E44AD : 0xFFC0392B);

    // where the stinger is: half up, all the way up on the tell, in the ground
    // on the slam
    double tipX, tipY;
    if (bossPhase == 1) {
      final k = (bossT / 0.62).clamp(0.0, 1.0);
      tipX = x + dir * (10 + 34 * k);
      tipY = gy - (150 + 62 * k);
    } else if (bossPhase == 2) {
      final k = (bossT / 0.22).clamp(0.0, 1.0);
      tipX = x + dir * (44 + 78 * k);
      tipY = gy - 212 + 206 * k;
    } else if (bossPhase == 3) {
      tipX = x + dir * 122;
      tipY = gy - 6;
    } else {
      tipX = x + dir * 10;
      tipY = gy - 150;
    }

    if (alpha < 1) {
      c.saveLayer(
          Rect.fromLTWH(_viewX - 60, groundY - 300, _viewW + 120, 330),
          Paint()..color = Colors.white.withValues(alpha: alpha));
    }
    // shadow
    c.drawOval(
        Rect.fromCenter(center: Offset(x, groundY + 2), width: 250, height: 22),
        Paint()..color = const Color(0x44000000));
    // legs: three a side, bent, behind the shell
    final legP = Paint()
      ..color = shellEdge
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final legIn = Paint()
      ..color = shellLight
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var i = 0; i < 3; i++) {
      final bx = x - dir * 40 + dir * (i * 44);
      for (final side in [-1.0, 1.0]) {
        final kx = bx + side * (70 + i * 6);
        final ky = gy - 98 + i * 4;
        final fx = bx + side * (124 + i * 14);
        c.drawPath(
            Path()
              ..moveTo(bx, gy - 58)
              ..lineTo(kx, ky)
              ..lineTo(fx, gy - 2),
            legP);
        c.drawPath(
            Path()
              ..moveTo(bx, gy - 58)
              ..lineTo(kx, ky)
              ..lineTo(fx, gy - 2),
            legIn);
      }
    }
    // tail: a chain of segments from the back over the top, thinning to the tip
    var px = x - dir * 86;
    var py = gy - 96;
    const segs = 8;
    for (var i = 1; i <= segs; i++) {
      final u = i / segs;
      // a quadratic from the back up over to the tip
      final cx1 = x - dir * 150;
      final cy1 = gy - 230;
      final qx = (1 - u) * (1 - u) * (x - dir * 86) +
          2 * (1 - u) * u * cx1 +
          u * u * tipX;
      final qy = (1 - u) * (1 - u) * (gy - 96) +
          2 * (1 - u) * u * cy1 +
          u * u * tipY;
      final w = 34.0 - 18.0 * u;
      c.drawLine(Offset(px, py), Offset(qx, qy),
          Paint()
            ..color = shellEdge
            ..strokeWidth = w + 6
            ..strokeCap = StrokeCap.round);
      c.drawLine(Offset(px, py), Offset(qx, qy),
          Paint()
            ..color = shell
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round);
      px = qx;
      py = qy;
    }
    // the bulb and the stinger
    c.drawCircle(Offset(px, py), 20, Paint()..color = shell);
    c.drawCircle(Offset(px, py), 20,
        Paint()
          ..color = shellEdge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
    final ang = bossPhase == 3 ? 1.35 : (bossPhase == 2 ? 1.0 : -0.5);
    final sx = px + math.cos(ang + (dir > 0 ? 0 : math.pi)) * 30;
    final sy = py + math.sin(ang) * 30;
    c.drawPath(
        Path()
          ..moveTo(px - 12, py - 4)
          ..quadraticBezierTo(px + (sx - px) * 0.7 - 8, py + (sy - py) * 0.7,
              sx, sy)
          ..quadraticBezierTo(px + (sx - px) * 0.5 + 8, py + (sy - py) * 0.5,
              px + 12, py - 4)
          ..close(),
        Paint()..color = sting);
    // shell
    c.drawOval(Rect.fromCenter(center: Offset(x, gy - 70), width: 196, height: 118),
        Paint()..color = shell);
    c.drawOval(Rect.fromCenter(center: Offset(x, gy - 70), width: 196, height: 118),
        Paint()
          ..color = shellEdge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5);
    c.drawOval(
        Rect.fromCenter(center: Offset(x - dir * 22, gy - 96), width: 96, height: 40),
        Paint()..color = shellLight.withValues(alpha: 0.55));
    for (var i = 0; i < 3; i++) {
      final w = 132.0 - i * 22;
      c.drawPath(
          Path()
            ..moveTo(x - w / 2, gy - 92 + i * 22)
            ..quadraticBezierTo(x, gy - 110 + i * 22, x + w / 2, gy - 92 + i * 22),
          Paint()
            ..color = shellDark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4);
    }
    // head plate and eyes
    final hx0 = x + dir * 78;
    final hy0 = gy - 106;
    c.drawOval(Rect.fromCenter(center: Offset(hx0, hy0), width: 88, height: 66),
        Paint()..color = shell);
    c.drawOval(Rect.fromCenter(center: Offset(hx0, hy0), width: 88, height: 66),
        Paint()
          ..color = shellEdge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);

    // pincers: an arm, a palm and two fingers, held out in front
    for (final k in [0.0, 1.0]) {
      final sy0 = gy - 58 + k * 44;
      final ex = x + dir * (76 + k * 6);
      final ey = sy0 - 6 + k * 26;
      final wx = ex + dir * 52;
      final wy = ey + 10;
      final armP = Paint()
        ..color = shellEdge
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round;
      final armI = Paint()
        ..color = shell
        ..strokeWidth = 15
        ..strokeCap = StrokeCap.round;
      c.drawLine(Offset(x + dir * 40, sy0), Offset(ex, ey), armP);
      c.drawLine(Offset(x + dir * 40, sy0), Offset(ex, ey), armI);
      c.drawLine(Offset(ex, ey), Offset(wx, wy), armP);
      c.drawLine(Offset(ex, ey), Offset(wx, wy), armI);
      c.drawOval(Rect.fromCenter(center: Offset(wx, wy), width: 62, height: 52),
          Paint()..color = shell);
      c.drawOval(Rect.fromCenter(center: Offset(wx, wy), width: 62, height: 52),
          Paint()
            ..color = shellEdge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4);
      final open = bossPhase == 1 || bossPhase == 2 ? 1.0 : 0.65;
      for (final a in [-0.62, 0.5]) {
        final fx = wx + dir * (50 + 6 * a.abs());
        final fy = wy + a * 54 * open;
        final finger = Path()
          ..moveTo(wx + dir * 8, wy + a * 10)
          ..quadraticBezierTo(wx + dir * 34, wy + a * 22 * open, fx, fy)
          ..quadraticBezierTo(
              wx + dir * 36, wy + a * 4 * open, wx + dir * 10, wy - a * 6);
        c.drawPath(finger, Paint()..color = shell);
        c.drawPath(
            finger,
            Paint()
              ..color = shellEdge
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..strokeJoin = StrokeJoin.round);
        c.drawCircle(Offset(fx, fy), 5, Paint()..color = shellEdge);
      }
      c.drawOval(
          Rect.fromCenter(
              center: Offset(wx - dir * 6, wy - 6), width: 30, height: 18),
          Paint()..color = shellLight.withValues(alpha: 0.5));
    }
    // the eyes sit on top of the head, over everything else, so they always
    // read: the whole fight is watching which way it is looking
    final eyeGlow = bossPhase == 1 || bossPhase == 2;
    final eyeCol = eyeGlow ? const Color(0xFFFF7A45) : const Color(0xFFF4D03F);
    for (final e in [
      [hx0 + dir * 14, hy0 - 20, 11.0],
      [hx0 - dir * 12, hy0 - 10, 7.5],
    ]) {
      final ex = e[0], ey = e[1], r = e[2];
      c.drawCircle(Offset(ex, ey), r, Paint()..color = eyeCol);
      c.drawCircle(
          Offset(ex, ey),
          r,
          Paint()
            ..color = const Color(0xFF3B2A14)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5);
      c.drawCircle(
          Offset(ex + 1, ey), r * 0.42, Paint()..color = const Color(0xFF20140A));
      c.drawCircle(Offset(ex - r * 0.3, ey - r * 0.3), r * 0.2,
          Paint()..color = Colors.white70);
    }
    // headgear: the crown, a crest of mud brick, or a pair of horns
    if (!bossDown && bossVariant == 1) {
      for (var i = 0; i < 3; i++) {
        final w = 52.0 - i * 10;
        final rr = RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset(hx0, hy0 - 44 + i * 16), width: w, height: 15),
            const Radius.circular(4));
        c.drawRRect(rr, Paint()..color = const Color(0xFFC2AC8E));
        c.drawRRect(
            rr,
            Paint()
              ..color = const Color(0xFF6B5540)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5);
      }
    } else if (!bossDown && bossVariant == 2) {
      for (final side in [-1.0, 1.0]) {
        final horn = Path()
          ..moveTo(hx0 + side * 16, hy0 - 30)
          ..quadraticBezierTo(
              hx0 + side * 34, hy0 - 68, hx0 + side * 14, hy0 - 82)
          ..quadraticBezierTo(
              hx0 + side * 8, hy0 - 56, hx0 + side * 2, hy0 - 40)
          ..close();
        c.drawPath(horn, Paint()..color = const Color(0xFFE8C547));
        c.drawPath(
            horn,
            Paint()
              ..color = const Color(0xFF8A6A12)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3);
      }
    }
    if (!bossDown && bossVariant == 0) {
      final cw = 62.0;
      final cy0 = hy0 - 46;
      c.drawPath(
          Path()
            ..moveTo(hx0 - cw / 2, cy0 + 16)
            ..lineTo(hx0 - cw / 2, cy0 - 6)
            ..lineTo(hx0 - cw / 4, cy0 + 6)
            ..lineTo(hx0, cy0 - 20)
            ..lineTo(hx0 + cw / 4, cy0 + 6)
            ..lineTo(hx0 + cw / 2, cy0 - 6)
            ..lineTo(hx0 + cw / 2, cy0 + 16)
            ..close(),
          Paint()..color = const Color(0xFFE8C547));
      c.drawPath(
          Path()
            ..moveTo(hx0 - cw / 2, cy0 + 16)
            ..lineTo(hx0 - cw / 2, cy0 - 6)
            ..lineTo(hx0 - cw / 4, cy0 + 6)
            ..lineTo(hx0, cy0 - 20)
            ..lineTo(hx0 + cw / 4, cy0 + 6)
            ..lineTo(hx0 + cw / 2, cy0 - 6)
            ..lineTo(hx0 + cw / 2, cy0 + 16)
            ..close(),
          Paint()
            ..color = const Color(0xFF8A6A12)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5);
    }
    if (alpha < 1) c.restore();
    // open and quiet: the warm pulse says hit it now
    if (bossPhase == 3 && !bossDown) {
      final k = 0.5 + 0.5 * math.sin(bossT * 9.0);
      _warmGlow(c, Offset(x, gy - 70), 150 + k * 16, k);
    }
  }

  void _drawNaddaha(Canvas c) {
    if (bossDown && bossDownT > 1.6) return;
    final double rise =
        bossArose ? 0.0 : (1.0 - (bossEntryT / 0.95).clamp(0.0, 1.0)) * 230.0;
    final calling = !bossDown && bossPhase == 0;
    final double x = bossX + math.sin(t * 1.1) * 1.5;
    const double feet = 562.0;
    const double h = 158.0;
    final double top = feet - h;
    final double shY = top + 46;
    final double waistY = top + 92;
    final double hy = top + 26;
    var alpha = 1.0;
    if (bossDown) alpha = 1.0 - (bossDownT / 1.6).clamp(0.0, 1.0) * 0.85;
    if (rise > 0) {
      c.save();
      c.clipRect(Rect.fromLTWH(_viewX - 400, groundY - 430, _viewW + 800, 430 + rise));
      c.translate(0, rise);
    }
    if (alpha < 1) {
      c.saveLayer(Rect.fromLTWH(x - 200, top - 120, 400, 260),
          Paint()..color = Colors.white.withValues(alpha: alpha));
    }
    // She takes the light out of the field around her, so the silhouette reads
    // against a bright day: a soft dark bloom, and a thin warm edge at dawn.
    c.drawCircle(
        Offset(x, feet - 78),
        136,
        Paint()
          ..shader = const RadialGradient(colors: [
            Color(0x77201226),
            Color(0x33241226),
            Color(0x00000000),
          ]).createShader(
              Rect.fromCircle(center: Offset(x, feet - 78), radius: 136)));
    // the call: rings leaving her, and the ground dust drawn off its feet
    if (calling && bossArose) {
      for (var i = 0; i < 3; i++) {
        final k = ((bossT * 0.85) + i / 3.0) % 1.0;
        c.drawCircle(
            Offset(x, hy + 6),
            30 + k * 150,
            Paint()
              ..color = Color.fromRGBO(226, 232, 255, 0.34 * (1 - k))
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5);
      }
    }
    const black = Color(0xFF07060B);
    const dress = Color(0xFF0C0B12);
    const pale = Color(0xFFC6BEC4);
    // the dress: one dark bell, wider at the hem, with a soft fold either side
    final Path body = Path()
      ..moveTo(x - 26, shY)
      ..quadraticBezierTo(x, shY - 12, x + 26, shY)
      ..quadraticBezierTo(x + 22, waistY - 18, x + 18, waistY)
      ..quadraticBezierTo(x + 31, top + 126, x + 47, feet)
      ..lineTo(x - 47, feet)
      ..quadraticBezierTo(x - 31, top + 126, x - 18, waistY)
      ..quadraticBezierTo(x - 22, waistY - 18, x - 26, shY)
      ..close();
    c.drawPath(body, Paint()..color = dress);
    // arms: thin sleeves, and pale hands at the ends of them
    final sleeve = Paint()
      ..color = dress
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    if (calling) {
      // one hand up at the mouth, the other hanging: this is the call
      c.drawLine(Offset(x + 22, shY + 4), Offset(x + 17, hy + 22), sleeve);
      c.drawLine(Offset(x - 22, shY + 4), Offset(x - 24, top + 124), sleeve);
      c.drawCircle(Offset(x + 16, hy + 24), 5.0, Paint()..color = pale);
      c.drawCircle(Offset(x - 24, top + 128), 5.0, Paint()..color = pale);
    } else {
      c.drawLine(Offset(x + 22, shY + 4), Offset(x + 25, top + 124), sleeve);
      c.drawLine(Offset(x - 22, shY + 4), Offset(x - 25, top + 124), sleeve);
      c.drawCircle(Offset(x + 25, top + 128), 5.0, Paint()..color = pale);
      c.drawCircle(Offset(x - 25, top + 128), 5.0, Paint()..color = pale);
    }
    // the tarha: over the head and down over both shoulders to the waist
    final Path hood = Path()
      ..moveTo(x - 31, waistY - 4)
      ..quadraticBezierTo(x - 36, top + 46, x - 26, top + 28)
      ..quadraticBezierTo(x - 17, top - 4, x, top - 4)
      ..quadraticBezierTo(x + 17, top - 4, x + 26, top + 28)
      ..quadraticBezierTo(x + 36, top + 46, x + 31, waistY - 4)
      ..quadraticBezierTo(x + 14, waistY + 6, x, waistY + 6)
      ..quadraticBezierTo(x - 14, waistY + 6, x - 31, waistY - 4)
      ..close();
    c.drawPath(hood, Paint()..color = black);
    // the face, pale and small inside all that black
    c.drawOval(
        Rect.fromCenter(
            center: Offset(x, hy + 2), width: 27, height: 33),
        Paint()..color = pale);
    // black eyes, and a mouth that is only there while she is calling
    for (final s2 in const [-1.0, 1.0]) {
      c.drawOval(
          Rect.fromCenter(
              center: Offset(x + s2 * 6.4, hy - 1), width: 5.6, height: 7.4),
          Paint()..color = const Color(0xFF0A060E));
    }
    if (calling) {
      c.drawOval(
          Rect.fromCenter(
              center: Offset(x, hy + 13), width: 6.0, height: 8.0),
          Paint()..color = const Color(0xFF1A0E18));
    } else {
      c.drawLine(Offset(x - 4, hy + 14), Offset(x + 4, hy + 14),
          Paint()
            ..color = const Color(0xFF7A6E78)
            ..strokeWidth = 1.6);
    }
    // the beat she is open: a slow warm ring, the same language as the beetle
    if (bossOpen && !bossDown) {
      final k = 0.5 + 0.5 * math.sin(bossT * 9.0);
      _warmGlow(c, Offset(x, feet - 78), 112 + k * 14, k);
    }
    if (bossFlash > 0) {
      c.drawPath(body, Paint()..color = Colors.white.withValues(alpha: bossFlash * 1.2));
    }
    // one pip per hit left, over her head
    if (rise <= 0) {
      for (var i = 0; i < bossMaxHp; i++) {
        final px = x - (bossMaxHp - 1) * 13.0 + i * 26.0;
        c.drawCircle(Offset(px, top - 26), 9.5,
            Paint()..color = const Color(0xCC14110B));
        c.drawCircle(Offset(px, top - 26), i < bossHp ? 6.5 : 4.0,
            Paint()..color = i < bossHp
                ? const Color(0xFFE8C25A)
                : const Color(0x66FFFFFF));
      }
    }
    if (alpha < 1) c.restore();
    if (rise > 0) c.restore();
  }

  // ------------------------------------------------------------ scenery
  // Ported from the approved Godot build so the field reads the same: the
  // scalloped bush row, date palms, sugar cane, crops, the reed fence, the
  // mudbrick farmhouse and the haystacks.
  Color _lighten(Color col, double t) => Color.lerp(col, const Color(0xFFFFFFFF), t)!;
  Color _darken(Color col, double t) => Color.lerp(col, const Color(0xFF000000), t)!;

  void _drawHills(Canvas c) {
    // One flat, desaturated band at the horizon. The sky above it is empty on
    // purpose: everything he can collide with has to be the loudest thing on
    // the screen, and a busy backdrop is what made the palm disappear into it.
    final p = level.land == 4 ? sahraPal : fieldPal;
    final far = _lighten(p.hillA, 0.5);
    c.drawRect(Rect.fromLTWH(_viewX - 400, groundY - 34, _viewW + 800, 34),
        Paint()..color = far);
    c.drawRect(Rect.fromLTWH(_viewX - 400, groundY - 40, _viewW + 800, 7),
        Paint()..color = _lighten(far, 0.25));
  }

  void _drawDecor(Canvas c) {
    // Far away, small, low and washed out: a couple of houses on the horizon
    // and nothing else. The field, the canal and the obstacles are the only
    // things at full contrast, which is what makes them readable at a glance.
    var x = _viewX - 300;
    x -= x % 460;
    while (x < _viewX + _viewW + 300) {
      _farHouse(c, x, 1.0);
      _farHouse(c, x + 150, 0.72);
      x += 460;
    }
  }

  void _farHouse(Canvas c, double x, double sc) {
    final wall = Paint()..color = const Color(0x6690A07E);
    final roof = Paint()..color = const Color(0x66808E6E);
    final base = groundY - 4;
    c.drawRect(
        Rect.fromLTWH(x - 26 * sc, base - 34 * sc, 52 * sc, 34 * sc), wall);
    c.drawPath(
        Path()
          ..moveTo(x - 32 * sc, base - 34 * sc)
          ..lineTo(x, base - 54 * sc)
          ..lineTo(x + 32 * sc, base - 34 * sc)
          ..close(),
        roof);
    c.drawRect(
        Rect.fromLTWH(x - 6 * sc, base - 18 * sc, 12 * sc, 18 * sc),
        Paint()..color = const Color(0x55493A2A));
  }

  // The farm itself, in the middle distance: palms, cane, a house, a fence and
  // haystacks. Painted before the ground so the grass line hides their feet,
  // and at reduced contrast so nothing competes with the things he can hit -
  // an obstacle has to stay the most legible thing on the screen.
  void _drawMidDecor(Canvas c) {
    final end = level.endX;
    // Atmospheric perspective: the middle distance is knocked back with a
    // tinted layer rather than drawn at full contrast, so the farm reads as
    // depth and never as something he can stand on.
    final tint = level.land == 4 ? const Color(0xFFE6D3AE) : const Color(0xFFC3CFC0);
    c.saveLayer(
        null,
        Paint()
          ..color = const Color(0xB0FFFFFF)
          ..colorFilter = ColorFilter.mode(tint, BlendMode.modulate));
    var i = 0;
    for (double x = 180; x < end - 60; x += 230, i++) {
      if (x < _viewX - 320 || x > _viewX + _viewW + 320) continue;
      if (_decorBlocked(x)) continue;
      switch (level.land) {
        case 1: // الترعة: cane on the banks, a palm or a fence between
          if (i % 3 == 0) {
            _canePatch(c, x - 46, x + 46);
          } else if (i % 3 == 1) {
            _palm(c, x, 132 + (i % 4) * 18, 0.85);
          } else {
            _fence(c, x - 60, x + 60);
          }
          break;
        case 2: // الجرن: the yard - a house, a fence, hay, a palm
          if (i % 4 == 0) {
            _house(c, x);
          } else if (i % 4 == 1) {
            _fence(c, x - 70, x + 70);
          } else if (i % 4 == 2) {
            _haystack(c, x);
          } else {
            _palm(c, x, 128, 0.8);
          }
          break;
        case 3: // النخل: palms, but kept shorter than the ones that drop dates
          if (i % 4 == 3) {
            _canePatch(c, x - 40, x + 40);
          } else {
            _palm(c, x, 108 + (i % 4) * 14, 0.68);
          }
          break;
        case 4: // الصحراوي: almost bare - a fence, and nothing else
          if (i % 2 == 0) _fence(c, x - 54, x + 54);
          break;
        default: // الحقل
          if (i % 4 == 0) {
            _house(c, x);
          } else if (i % 4 == 1) {
            _haystack(c, x);
          } else if (i % 4 == 2) {
            _palm(c, x, 150 + (i % 3) * 20, 0.9);
          } else {
            _canePatch(c, x - 44, x + 44);
          }
      }
    }
    c.restore();
  }

  // Nothing in the middle distance may stand where he has to jump, land or hit
  // something, or it reads as a thing he can touch.
  bool _decorBlocked(double x) {
    // A boss fight is him and the monster and nothing else: no palm trunk may
    // grow through the thing he has to read.
    if (level.boss && (x - level.bossX).abs() < 170) return true;
    for (final ob in level.obstacles) {
      if ((x - ob[0]).abs() < 120) return true;
    }
    for (final w in level.water) {
      if (x > w[0] - 50 && x < w[1] + 50) return true;
    }
    for (final cr in level.crates) {
      if ((x - cr.dx).abs() < 70) return true;
    }
    return false;
  }

  void _palm(Canvas c, double x, double h, double sc) {
    c.drawRect(Rect.fromCenter(center: Offset(x, groundY - h * 0.5), width: 13 * sc, height: h),
        Paint()..color = const Color(0xFF805F3D));
    final band = Paint()..color = const Color(0xFF6B4F33);
    for (var i = 0; i < (h / 16).floor(); i++) {
      c.drawRect(Rect.fromCenter(center: Offset(x, groundY - 8 - i * 16), width: 15 * sc, height: 2), band);
    }
    final top = Offset(x, groundY - h);
    const angles = [-2.6, -2.0, -1.4, -0.8, -0.2, 0.4, 1.0, 1.6, 2.2, 2.8];
    for (final a in angles) {
      final dx = math.sin(a), dy = -math.cos(a) * 0.35;
      final mx = dx * 44 * sc, my = dy * 44 * sc;
      final tx = dx * 76 * sc, ty = dy * 76 * sc + 16 * sc;
      final col = (a.abs() * 10).toInt() % 2 == 0
          ? fieldPal.frond
          : _lighten(fieldPal.frond, 0.12);
      c.drawPath(
          Path()
            ..moveTo(top.dx - 6, top.dy)
            ..lineTo(top.dx + mx - 9, top.dy + my + 2)
            ..lineTo(top.dx + tx, top.dy + ty)
            ..lineTo(top.dx + mx + 9, top.dy + my - 2)
            ..lineTo(top.dx + 6, top.dy)
            ..close(),
          Paint()..color = col);
    }
    c.drawCircle(top.translate(0, 5), 7, Paint()..color = const Color(0xFF8F6633));
  }

  void _canePatch(Canvas c, double x0, double x1) {
    final cc = fieldPal.cane;
    var x = x0;
    while (x < x1) {
      final h = 96.0 + ((x.abs() * 7).toInt() % 44);
      c.drawRect(Rect.fromCenter(center: Offset(x, groundY - h * 0.5 - 20), width: 7, height: h),
          Paint()..color = cc);
      c.drawPath(
          Path()
            ..moveTo(x + 2, groundY - h * 0.6)
            ..lineTo(x + 24, groundY - h * 0.6 - 16)
            ..lineTo(x + 26, groundY - h * 0.6 - 6)
            ..close(),
          Paint()..color = _lighten(cc, 0.1));
      c.drawPath(
          Path()
            ..moveTo(x - 2, groundY - h * 0.45)
            ..lineTo(x - 24, groundY - h * 0.45 - 18)
            ..lineTo(x - 26, groundY - h * 0.45 - 8)
            ..close(),
          Paint()..color = _darken(cc, 0.08));
      x += 13;
    }
  }

  void _fence(Canvas c, double x0, double x1) {
    final rc = fieldPal.reed;
    var x = x0;
    while (x < x1) {
      final h = 42.0 + ((x.abs() * 13).toInt() % 18);
      final col = x.abs().toInt() % 3 != 0 ? rc : _darken(rc, 0.14);
      c.drawRect(Rect.fromCenter(center: Offset(x, groundY - h * 0.5), width: 4, height: h),
          Paint()..color = col);
      x += 9;
    }
    final rail = _darken(rc, 0.3);
    final mid = (x0 + x1) / 2;
    c.drawRect(Rect.fromCenter(center: Offset(mid, groundY - 36), width: x1 - x0, height: 4),
        Paint()..color = rail);
    c.drawRect(Rect.fromCenter(center: Offset(mid, groundY - 18), width: x1 - x0, height: 4),
        Paint()..color = rail);
  }

  void _house(Canvas c, double x) {
    final wall = fieldPal.house;
    const base = groundY;
    c.drawRect(Rect.fromCenter(center: Offset(x, base - 95), width: 214, height: 190),
        Paint()..color = wall);
    for (var r = 0; r < 6; r++) {
      c.drawRect(Rect.fromCenter(center: Offset(x, base - 24 - r * 30), width: 210, height: 2),
          Paint()..color = _darken(wall, 0.12));
    }
    c.drawRect(Rect.fromCenter(center: Offset(x, base - 196), width: 234, height: 13),
        Paint()..color = _darken(wall, 0.2));
    for (var i = 0; i < 6; i++) {
      c.drawRect(Rect.fromCenter(center: Offset(x - 100 + i * 40, base - 204), width: 7, height: 7),
          Paint()..color = const Color(0xFF73542F));
    }
    c.drawRect(Rect.fromCenter(center: Offset(x, base - 38), width: 42, height: 76),
        Paint()..color = const Color(0xFF5C4026));
    for (final sx in const [-68.0, 68.0]) {
      c.drawRect(Rect.fromCenter(center: Offset(x + sx, base - 130), width: 34, height: 30),
          Paint()..color = const Color(0xFF4D3823));
    }
    c.drawRect(Rect.fromCenter(center: Offset(x + 132, base - 235), width: 52, height: 90),
        Paint()..color = _darken(wall, 0.08));
    c.drawRect(Rect.fromCenter(center: Offset(x + 132, base - 284), width: 58, height: 9),
        Paint()..color = _darken(wall, 0.2));
    c.drawCircle(Offset(x - 150, base - 16), 16, Paint()..color = const Color(0xFFC7704C));
    c.drawRect(Rect.fromCenter(center: Offset(x - 150, base - 30), width: 26, height: 18),
        Paint()..color = const Color(0xFFDB8F61));
  }

  void _haystack(Canvas c, double x) {
    final hc = fieldPal.platform;
    c.drawPath(
        Path()
          ..moveTo(x - 36, groundY)
          ..lineTo(x - 17, groundY - 48)
          ..lineTo(x + 17, groundY - 48)
          ..lineTo(x + 36, groundY)
          ..close(),
        Paint()..color = hc);
    c.drawPath(
        Path()
          ..moveTo(x - 19, groundY)
          ..lineTo(x - 9, groundY - 42)
          ..lineTo(x + 9, groundY - 42)
          ..lineTo(x + 19, groundY)
          ..close(),
        Paint()..color = _darken(hc, 0.12));
  }

  Path _heartPath(Offset o, double r) => Path()
    ..moveTo(o.dx, o.dy + r * 0.86)
    ..cubicTo(o.dx - r * 1.55, o.dy - r * 0.28, o.dx - r * 0.62, o.dy - r * 1.30,
        o.dx, o.dy - r * 0.38)
    ..cubicTo(o.dx + r * 0.62, o.dy - r * 1.30, o.dx + r * 1.55, o.dy - r * 0.28,
        o.dx, o.dy + r * 0.86)
    ..close();

  void _drawHero(Canvas c) {
    // blink on and off for the length of the invulnerability, so a lost heart
    // is something he sees happen and not just a number changing up top
    if (invuln > 0 && ((invuln * 16).floor() % 2 == 1)) return;
    // in the soft sand he goes down as the pit opens: cut his body off at the
    // sand line so the sinking is something he can see, not a hidden timer
    if (sinkT > 0) {
      final k = (sinkT / 1.25).clamp(0.0, 1.0);
      c.save();
      c.clipRect(Rect.fromLTRB(camX - 300, -800, camX + designW + 300,
          560.0 + 30.0 * k));
      c.translate(0, 30.0 * k);
      _drawHeroNow(c);
      c.restore();
      return;
    }
    _drawHeroNow(c);
  }

  void _drawHeroNow(Canvas c) {
    if (!big) {
      _drawHeroBase(c);
      return;
    }
    // grown: the same hero, drawn a size bigger from his feet up
    c.save();
    c.translate(hx, hy);
    c.scale(1.16, 1.26);
    c.translate(-hx, -hy);
    _drawHeroBase(c);
    c.restore();
  }

  void _drawHeroBase(Canvas c) => drawHeroStyle(c,
        emptyHand: me.thrower && propOut > 0,
        me: me,
        at: Offset(hx, hy),
        t: t,
        vx: vx,
        onGround: endPhase == 0 ? onGround : false,
        facingRight: facingRight,
        swing: swing,
        climb: endPhase >= 2 && endPhase <= 4,
        style: 3);

  // The demonstration's finger: where the thumb goes, what it does, and one
  // short line of Arabic saying what that gesture is. Nothing else on screen:
  // a wall of text is not a demonstration.
  void _drawDemo(Canvas c, Size sz, Rect gr) {
    if (!demo) return;
    final left = gr.left + gr.width * 0.26;
    final right = gr.left + gr.width * 0.74;
    final fy = gr.top + gr.height * 0.66;
    final t = demoT;
    final thumb = Paint()..color = const Color(0x55FFFFFF);
    final ring = Paint()
      ..color = const Color(0xCCFFE7A8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final label = switch (demoPhase) {
      0 => 'المس نص الشاشة الشمال وامشي شمال',
      1 => 'المس نص الشاشة اليمين وامشي يمين',
      2 => 'اسحب صباعك لفوق وانط',
      _ => 'دوس مرتين واضرب بالنبوت',
    };

    if (demoPhase == 2) {
      // the swipe up: the thumb rises out of the right half
      final k = (math.sin(t * 3.2) + 1) / 2;
      final from = Offset(right, fy);
      final to = Offset(right, fy - gr.height * 0.22);
      final at = Offset.lerp(from, to, k)!;
      c.drawLine(from, at, Paint()
        ..color = const Color(0x66FFE7A8)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round);
      c.drawPath(
          Path()
            ..moveTo(at.dx, at.dy - 16)
            ..lineTo(at.dx + 12, at.dy + 4)
            ..lineTo(at.dx - 12, at.dy + 4)
            ..close(),
          Paint()..color = const Color(0xCCFFE7A8));
      c.drawCircle(at, 26, thumb);
      c.drawCircle(at, 26, ring);
    } else if (demoPhase == 3) {
      // the double tap: two rings, one after the other
      for (final d in [0.0, 0.16]) {
        final k = ((t * 1.6 + d) % 1.0);
        c.drawCircle(Offset(right, fy), 24 + 26 * k,
            Paint()
              ..color = Color.fromRGBO(255, 231, 168, (1 - k) * 0.75)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3);
      }
      c.drawCircle(Offset(right, fy), 24, thumb);
      c.drawCircle(Offset(right, fy), 24, ring);
    } else {
      // a touch on the half the phase is walking toward
      final at = Offset(demoPhase == 0 ? left : right, fy);
      final k = (math.sin(t * 2.6) + 1) / 2;
      c.drawCircle(at, 30 + 8 * k, thumb);
      c.drawCircle(at, 30 + 8 * k, ring);
    }

    // the label stays up for the whole beat, so it can be read
    final w = math.min(sz.width * 0.56, 400.0);
    final rect = Rect.fromCenter(
        center: Offset(gr.center.dx, gr.top + gr.height * 0.20),
        width: w,
        height: 42);
    c.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(14)),
        Paint()..color = const Color(0xE614100A));
    _text(c, label, rect.center, 17, const Color(0xFFFFF3D2),
        align: TextAlign.center, weight: FontWeight.w800, maxWidth: w - 18);

    // a deliberate tap here is the only thing that ends it early
    final skip = demoSkipRect(gr);
    c.drawRRect(
        RRect.fromRectAndRadius(skip, const Radius.circular(12)),
        Paint()..color = const Color(0xCC14100A));
    c.drawRRect(
        RRect.fromRectAndRadius(skip, const Radius.circular(12)),
        Paint()
          ..color = const Color(0x88FFE7A8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    _text(c, 'تخطي', skip.center, 14, const Color(0xFFFFF3D2),
        align: TextAlign.center, weight: FontWeight.w700, maxWidth: skip.width - 8);

    _text(c, 'دي تجربة بتلعب لوحدها', Offset(gr.center.dx, gr.top + 8), 13,
        const Color(0xCCFFF3D2),
        align: TextAlign.center, maxWidth: gr.width - 40);
  }

  /// where the skip button sits, so the touch test and the drawing agree
  Rect demoSkipRect(Rect gr) => Rect.fromLTWH(
      gr.right - 96, gr.top + gr.height * 0.20 - 21, 86, 36);

  void _drawHud(Canvas c, Size sz, Rect gr) {
    final band = _bandHeight(sz);
    final trayTop = sz.height - insetBottom - band;

    // The front of the field, standing between him and the camera: a row of
    // cane and crop tufts along the bottom edge, over the field's own soil. The
    // controls sit on this rather than on a bar.
    final bandTop = trayTop;
    c.drawRect(Rect.fromLTWH(0, bandTop, sz.width, sz.height - bandTop),
        Paint()..color = const Color(0xFF6E4A2C));
    c.drawRect(Rect.fromLTWH(0, bandTop, sz.width, 6),
        Paint()..color = const Color(0xFF8A5F39));
    for (var x = -20.0; x < sz.width + 20; x += 26) {
      final h = 26.0 + ((x.toInt() * 13) % 26);
      c.drawLine(
          Offset(x, sz.height),
          Offset(x + 4, sz.height - h),
          Paint()
            ..color = const Color(0xFF3F7A33)
            ..strokeWidth = 4);
      c.drawPath(
          Path()
            ..moveTo(x + 4, sz.height - h * 0.6)
            ..lineTo(x + 16, sz.height - h * 0.8)
            ..lineTo(x + 5, sz.height - h * 0.45)
            ..close(),
          Paint()..color = const Color(0xFF4E8F3C));
      c.drawPath(
          Path()
            ..moveTo(x + 3, sz.height - h * 0.35)
            ..lineTo(x - 10, sz.height - h * 0.55)
            ..lineTo(x + 2, sz.height - h * 0.2)
            ..close(),
          Paint()..color = const Color(0xFF4E8F3C));
    }
    final scrimTop = trayTop - 24;
    c.drawRect(
        Rect.fromLTWH(0, scrimTop, sz.width, sz.height - scrimTop),
        Paint()
          ..shader = ui.Gradient.linear(
              Offset(0, scrimTop), Offset(0, sz.height), [
            const Color(0x00000000),
            const Color(0x2E140C05),
            const Color(0x66140C05),
          ], [0.0, 0.45, 1.0]));
    void pool(Offset at, double r) {
      c.drawCircle(
          at,
          r,
          Paint()
            ..shader = ui.Gradient.radial(
                at, r, [const Color(0x66140C05), const Color(0x00140C05)]));
    }

    // foreground grass at the foot of the field: it now sits at the top of the
    // control band, and the crops below it carry on to the bottom edge
    final fgTop = trayTop - 26;
    c.drawRect(Rect.fromLTWH(0, fgTop, sz.width, 26), Paint()..color = const Color(0xFF27602A));
    final tuft = Paint()..color = const Color(0xFF347F36);
    for (var x = -18.0; x < sz.width + 18; x += 30) {
      c.drawPath(
          Path()
            ..moveTo(x, fgTop + 4)
            ..lineTo(x + 15, fgTop - 13)
            ..lineTo(x + 30, fgTop + 4)
            ..close(),
          tuft);
    }

    // the lives, top-left of the game view, drawn as hearts. The row is three
    // wide because that is how many he starts with.
    for (var i = 0; i < 3; i++) {
      // an empty heart just stays empty: nothing in the corner blinks at him
      final filled = i < lives;
      final ctr = Offset(72 + i * 40, 28 + insetTop);
      final path = _heartPath(ctr, 15);
      if (filled) {
        c.drawPath(path, Paint()..color = const Color(0xFFE23B3B));
        c.drawPath(
            path,
            Paint()
              ..color = const Color(0xFF7E1414)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4);
      } else {
        c.drawPath(path, Paint()..color = const Color(0x33FFFFFF));
        c.drawPath(
            path,
            Paint()
              ..color = const Color(0x99FFFFFF)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4);
      }
    }
    // level label, top centre
    final pillW = math.min(120.0, sz.width * 0.26);
    // level name on its own line under the hearts and the straw pill, so the
    // two never collide and the name never wraps
    _text(c, level.label, Offset(sz.width / 2, 52 + insetTop), 20, Colors.white,
        align: TextAlign.center, weight: FontWeight.w700, maxWidth: sz.width - 28);
    // straw pill, top right
    final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(sz.width - pillW - 16, 12 + insetTop, pillW, 40),
        const Radius.circular(14));
    c.drawRRect(pill, Paint()..color = const Color(0xCC1E1B16));
    _text(c, 'قش $straw', Offset(sz.width - pillW / 2 - 16, 18 + insetTop), 22, Colors.white,
        align: TextAlign.center, weight: FontWeight.w700, maxWidth: pillW);
    // straw streak: a gold x2 / x3 chip while he is picking straw up in a row
    if (streak >= 3) {
      final mul = streak >= 6 ? 3 : 2;
      final pop = 1.0 + streakPop * 2.0;
      const chipW = 46.0;
      final chip = RRect.fromRectAndRadius(
          Rect.fromLTWH(sz.width - pillW - 24 - chipW, 14 + insetTop, chipW, 36),
          const Radius.circular(11));
      c.drawRRect(chip, Paint()..color = const Color(0xCC6B4A12));
      _text(c, 'x$mul', Offset(sz.width - pillW - 24 - chipW / 2, 17 + insetTop), 20 * pop,
          const Color(0xFFFFE28A),
          align: TextAlign.center, weight: FontWeight.w700, maxWidth: chipW);
    }

    // The fight says what it is before it starts: a red warning while the
    // thing is still underground, then one short line on how to hurt it.
    if (level.boss && !bossDown) {
      if (!bossArose && bossIntroT < 1.9) {
        final k = (bossIntroT / 1.9).clamp(0.0, 1.0);
        final a = (k < 0.14 ? k / 0.14 : (k > 0.86 ? (1 - k) / 0.14 : 1.0))
            .clamp(0.0, 1.0);
        final cy = gr.center.dy - 26;
        c.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(
                    center: Offset(sz.width / 2, cy), width: 300, height: 84),
                const Radius.circular(18)),
            Paint()..color = Color.fromRGBO(26, 10, 8, 0.80 * a));
        c.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(
                    center: Offset(sz.width / 2, cy), width: 300, height: 84),
                const Radius.circular(18)),
            Paint()
              ..color = Color.fromRGBO(214, 58, 44, 0.85 * a)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3);
        _text(c, 'فى شر جاي', Offset(sz.width / 2, cy - 26), 34,
            Color.fromRGBO(255, 74, 58, a),
            align: TextAlign.center, weight: FontWeight.w700, maxWidth: 280);
      } else if (bossArose && bossHintT > 0) {
        final a = (bossHintT / 1.2).clamp(0.0, 1.0);
        _text(
            c,
            level.bossKind == 1
                ? 'تسكت فاضربها — 3 ضربات، والنطة على دماغها بتحسب'
                : 'اضربه وهو ساكت — 3 ضربات، والنطة على دماغه بتحسب',
            Offset(sz.width / 2, sz.height - 112),
            16,
            Color.fromRGBO(255, 243, 210, a),
            align: TextAlign.center,
            maxWidth: 420);
      }
    }

    if (_bossHintT > 0 && _bossHint.isNotEmpty) {
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset(sz.width / 2, gr.top + 26), width: 300, height: 30),
          const Radius.circular(15));
      c.drawRRect(r, Paint()..color = const Color(0xCC1E1B16));
      _text(c, _bossHint, Offset(sz.width / 2, gr.top + 26), 14,
          const Color(0xFFFFC24A),
          align: TextAlign.center, weight: FontWeight.w700, maxWidth: 280);
    }

    if (demo && demoHint.isNotEmpty) {
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset(sz.width / 2, gr.top + 26),
              width: 360,
              height: 34),
          const Radius.circular(17));
      c.drawRRect(r, Paint()..color = const Color(0xCC1E1B16));
      _text(c, demoHint, Offset(sz.width / 2, gr.top + 26), 15,
          const Color(0xFFFFF3D2),
          align: TextAlign.center, weight: FontWeight.w700, maxWidth: 340);
    }

    if (finished || dead) {
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(sz.width / 2, gr.center.dy), width: 320, height: 130),
          const Radius.circular(24));
      c.drawRRect(r, Paint()..color = const Color(0xE61E1B16));
      _text(c, banner, Offset(sz.width / 2, gr.center.dy - 44), 38, Colors.white,
          align: TextAlign.center, weight: FontWeight.w700, maxWidth: 300);
      _text(c, dead ? 'بترجع ورا خطوتين' : 'المرحلة اللي بعدها...',
          Offset(sz.width / 2, gr.center.dy + 12), 18,
          const Color(0xCCFFFFFF), align: TextAlign.center, maxWidth: 300);
    }
  }

  static Color _pwColor(int k) => const [
        Color(0xFFE8A33D), // honey
        Color(0xFF9A6A3A), // beans
        Color(0xFF4FA24A), // cane
        Color(0xFF3D7FD6), // magnet
        Color(0xFFE2574C), // mushroom
        Color(0xFFF2A03D), // flower
      ][k];

  static String _pwName(int k) =>
      const ['عسل', 'فول', 'قصب', 'مغناطيس', 'مشروم', 'زهرة'][k];

  // one short line each: what the thing in the crate actually does to him
  static String _pwWhat(int k) => const [
        'عسل: جري أسرع',
        'فول: شطبة أوسع',
        'قصب: نطة أعلى',
        'مغناطيس: بيشد القش',
        'مشروم: كبرت',
        'زهرة: بقت تقدر ترمي',
      ][k];

  static void _pwIcon(Canvas c, int k, Offset o) {
    final ink = Paint()..color = const Color(0xFF1A1208);
    switch (k) {
      case 0: // honey pot
        c.drawRect(Rect.fromCenter(center: o.translate(0, 3), width: 14, height: 16), ink);
        c.drawRect(Rect.fromCenter(center: o.translate(0, -6), width: 18, height: 5), ink);
        break;
      case 1: // bowl of beans
        c.drawArc(Rect.fromCircle(center: o, radius: 10), 0, math.pi, true, ink);
        c.drawCircle(o.translate(-3, -3), 2.6, ink);
        c.drawCircle(o.translate(3, -3), 2.6, ink);
        break;
      case 2: // sugar cane
        c.drawRect(Rect.fromCenter(center: o, width: 7, height: 22), ink);
        c.drawRect(Rect.fromCenter(center: o.translate(0, -3), width: 13, height: 3), ink);
        break;
      case 4: // mushroom: a cap with spots on a stalk
        c.drawArc(Rect.fromCircle(center: o.translate(0, -2), radius: 11),
            math.pi, math.pi, true, ink);
        c.drawRect(Rect.fromCenter(center: o.translate(0, 7), width: 11, height: 10), ink);
        c.drawCircle(o.translate(-5, -6), 2.2, Paint()..color = const Color(0xFFFFF3D2));
        c.drawCircle(o.translate(5, -6), 2.2, Paint()..color = const Color(0xFFFFF3D2));
        break;
      case 5: // flower: petals round a dark middle
        for (var k = 0; k < 6; k++) {
          final a = k * math.pi / 3;
          c.drawCircle(
              o.translate(math.cos(a) * 8, math.sin(a) * 8), 5.2, ink);
        }
        c.drawCircle(o, 5, Paint()..color = const Color(0xFFFFF3D2));
        break;
      default: // horseshoe magnet
        c.drawArc(Rect.fromCircle(center: o, radius: 9), math.pi, math.pi,
            false, Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 6
              ..color = const Color(0xFF1A1208));
        c.drawRect(Rect.fromCenter(center: o.translate(-9, 4), width: 6, height: 8), ink);
        c.drawRect(Rect.fromCenter(center: o.translate(9, 4), width: 6, height: 8), ink);
    }
  }

  // the line that says what he just took out of the crate, big enough to read
  // on a phone while he is still moving
  void _drawTip(Canvas c, Size sz, Rect gr) {
    if (tipT <= 0 || tipText.isEmpty) return;
    final fade = tipT > 1.9 ? (2.2 - tipT) / 0.3 : (tipT < 0.4 ? tipT / 0.4 : 1.0);
    final a = fade.clamp(0.0, 1.0);
    final w = math.min(sz.width - 40, 300.0);
    final cy = gr.top + 150;
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(sz.width / 2, cy), width: w, height: 46),
        const Radius.circular(14));
    c.drawRRect(r, Paint()..color = const Color(0xE61E1B16).withValues(alpha: 0.9 * a));
    c.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFE7A8).withValues(alpha: 0.85 * a));
    _text(c, tipText, Offset(sz.width / 2, cy - 15), 22,
        Colors.white.withValues(alpha: a),
        align: TextAlign.center, weight: FontWeight.w700, maxWidth: w - 16);
  }

  void _drawPowerHud(Canvas c, Size sz) {
    if (powerT <= 0) return;
    final w = 172.0;
    final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(sz.width - w - 16, 82, w, 40), const Radius.circular(14));
    c.drawRRect(r, Paint()..color = const Color(0xCC1E1B16));
    c.drawCircle(Offset(sz.width - 38, 102), 13, Paint()..color = _pwColor(powerKind));
    _pwIcon(c, powerKind, Offset(sz.width - 38, 102));
    _text(c, '${_pwName(powerKind)} ${powerT.ceil()}', Offset(sz.width - 112, 91), 17,
        Colors.white,
        align: TextAlign.center,
        weight: FontWeight.w700,
        maxWidth: 128);
  }

  void _text(Canvas c, String s, Offset at, double size, Color color,
      {TextAlign align = TextAlign.left,
      FontWeight weight = FontWeight.w400,
      double maxWidth = 900}) {
    const f = true;
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: f == null ? null : 'Cairo',
          fontSize: size,
          color: color,
          fontWeight: weight,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
    )..layout(maxWidth: maxWidth);
    final dx = align == TextAlign.center ? at.dx - tp.width / 2 : at.dx;
    tp.paint(c, Offset(dx, at.dy));
  }
}

extension on Color {
  Paint toPaint() => Paint()..color = this;
}


// ------------------------------------------------------------ front door art
class _HomeArt extends StatefulWidget {
  const _HomeArt({required this.spec, required this.groundY});
  final CharSpec spec;
  final double groundY;
  @override
  State<_HomeArt> createState() => _HomeArtState();
}

class _HomeArtState extends State<_HomeArt> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 10))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(
          painter: _HomePainter(t: _c.value * 10.0, spec: widget.spec, groundY: widget.groundY),
          size: Size.infinite,
        ),
      );
}

class _HomePainter extends CustomPainter {
  _HomePainter({required this.t, required this.spec, required this.groundY});
  final double t;
  final CharSpec spec;
  final double groundY;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final sky = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
        sky,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2F79E0), Color(0xFF7FB6F2), Color(0xFFFFF0B8)],
            stops: [0.0, 0.55, 1.0],
          ).createShader(sky));

    final m = math.min(w, h);
    final sun = Offset(w * 0.78, h * 0.22);
    canvas.drawCircle(sun, m * 0.15, Paint()..color = const Color(0x2EFFF6C0));
    canvas.drawCircle(sun, m * 0.115, Paint()..color = const Color(0x55FFF6C0));
    canvas.drawCircle(sun, m * 0.085, Paint()..color = const Color(0xFFFFF6D2));

    canvas.drawCircle(Offset(w * 0.08, groundY - m * 0.06), m * 0.42, Paint()..color = fieldPal.hillA);
    canvas.drawCircle(Offset(w * 0.64, groundY - m * 0.04), m * 0.38, Paint()..color = fieldPal.hillB);

    final cloud = Paint()..color = const Color(0xE6FFFFFF);
    for (final cld in [
      [w * 0.17, groundY * 0.44, 0.9],
      [w * 0.84, groundY * 0.34, 0.78],
    ]) {
      final cx = cld[0], cy = cld[1], cs = cld[2] * (w / 390).clamp(0.7, 2.4);
      canvas.drawCircle(Offset(cx, cy), 26 * cs, cloud);
      canvas.drawCircle(Offset(cx + 26 * cs, cy + 6 * cs), 20 * cs, cloud);
      canvas.drawCircle(Offset(cx - 26 * cs, cy + 8 * cs), 17 * cs, cloud);
      canvas.drawRect(Rect.fromLTWH(cx - 34 * cs, cy + 4 * cs, 70 * cs, 14 * cs), cloud);
    }

    _palm(canvas, w * 0.08, groundY + 6, h * 0.40, 1.0);
    _palm(canvas, w * 0.93, groundY + 6, h * 0.46, 0.92);

    final gy = groundY;
    canvas.drawRect(Rect.fromLTWH(0, gy, w, h - gy), Paint()..color = fieldPal.soil);
    canvas.drawRect(Rect.fromLTWH(0, gy + (h - gy) * 0.42, w, h), Paint()..color = fieldPal.soilDark);
    canvas.drawRect(Rect.fromLTWH(0, gy - 12, w, 20), Paint()..color = fieldPal.grass);
    final tuft = Paint()..color = fieldPal.grassDark;
    for (var x = -10.0; x < w + 20; x += 34) {
      canvas.drawPath(
          Path()
            ..moveTo(x, gy + 8)
            ..lineTo(x + 17, gy - 22)
            ..lineTo(x + 34, gy + 8)
            ..close(),
          tuft);
    }

    final scale =
        ((groundY - (h > w ? h * 0.24 : h * 0.42)) / 100).clamp(0.5, 2.3);
    drawHeroStyle(canvas,
        me: spec, at: Offset(w * 0.5, gy + 4), t: t, vx: 30, scale: scale, style: 3);
  }

  void _palm(Canvas c, double x, double baseY, double height, double sc) {
    c.drawRect(Rect.fromLTWH(x - 11 * sc, baseY - height, 22 * sc, height),
        Paint()..color = const Color(0xFF8A6134));
    final frond = Paint()..color = fieldPal.frond;
    for (var i = 0; i < 9; i++) {
      final a = -math.pi / 2 + (i - 4) * 0.36;
      final len = 96.0 * sc;
      final tipX = x + math.cos(a) * len;
      final tipY = baseY - height + math.sin(a) * len * 0.9;
      c.drawPath(
          Path()
            ..moveTo(x, baseY - height)
            ..quadraticBezierTo((x + tipX) / 2, (baseY - height + tipY) / 2 - 24 * sc, tipX, tipY)
            ..quadraticBezierTo((x + tipX) / 2, (baseY - height + tipY) / 2 + 8 * sc, x, baseY - height),
          frond);
    }
    c.drawCircle(Offset(x, baseY - height), 13 * sc, Paint()..color = const Color(0xFF6B4A28));
  }

  @override
  bool shouldRepaint(covariant _HomePainter old) =>
      old.t != t || old.spec != spec || old.groundY != groundY;
}

Widget geidiButton(String label,
        {bool primary = false,
        bool compact = false,
        double? height,
        double? textSize,
        required VoidCallback onTap}) =>
      ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor:
              primary ? const Color(0xFF2F6B34) : const Color(0xE61A1712),
          foregroundColor:
              primary ? const Color(0xFFF4FFE9) : const Color(0xFFFFF3D2),
          elevation: 0,
          minimumSize:
              Size(0, height ?? (compact ? 50 : (primary ? 62 : 50))),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(primary ? 20 : 16),
            side: BorderSide(
                color: primary
                    ? const Color(0xFF6DB473)
                    : const Color(0xFF3A3227),
                width: primary ? 2 : 1),
          ),
        ),
        child: Text(label,
            style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: textSize ?? (compact ? 19 : (primary ? 24 : 18)),
                fontWeight: FontWeight.w800)),
      );

// ------------------------------------------------------------ pointer probe
// ?probe=N renders one real front-door button inside N of the front door's
// wrappers, so a single deploy can say which layer swallows the tap.
//   1  Scaffold + Center + Column, nothing else
//   2  + a Stack with a full-screen Positioned layer behind
//   3  + Directionality + LayoutBuilder
//   4  + the full-screen CustomPaint (static)
//   5  + the repeating animation driving it
class ProbePage extends StatefulWidget {
  const ProbePage({super.key, required this.layers});
  final int layers;
  @override
  State<ProbePage> createState() => _ProbePageState();
}

class _ProbePageState extends State<ProbePage>
    with SingleTickerProviderStateMixin {
  int _taps = 0;
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 10))
        ..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.layers;
    Widget content = Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('probe $n taps $_taps',
              style: const TextStyle(
                  color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
          const SizedBox(height: 24),
          geidiButton('ابدأ اللعبة',
              primary: true, onTap: () => setState(() => _taps++)),
        ],
      ),
    );

    if (n >= 4) {
      final art = _HomePainter(t: 0, spec: cast[0], groundY: 620);
      content = Stack(
        children: [
          Positioned.fill(
            child: n >= 5
                ? AnimatedBuilder(
                    animation: _c,
                    builder: (_, __) => CustomPaint(
                        painter: _HomePainter(
                            t: _c.value * 10, spec: cast[0], groundY: 620)),
                  )
                : CustomPaint(painter: art),
          ),
          Positioned.fill(child: content),
        ],
      );
    }
    if (n >= 3) {
      content = Directionality(
        textDirection: TextDirection.rtl,
        child: LayoutBuilder(builder: (ctx, box) => content),
      );
    }
    if (n >= 2) {
      content = Stack(
        children: [
          Positioned.fill(child: Container(color: const Color(0xFF101418))),
          Positioned.fill(child: content),
        ],
      );
    }
    return Scaffold(backgroundColor: const Color(0xFF101418), body: content);
  }
}

// ------------------------------------------------------- character thumb
class _PowerIcon extends CustomPainter {
  final int kind;
  const _PowerIcon(this.kind);
  @override
  void paint(Canvas c, Size sz) {
    final o = Offset(sz.width / 2, sz.height / 2);
    c.drawCircle(o, 16, Paint()..color = GeidiGame._pwColor(kind));
    c.drawCircle(
        o,
        16,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFF3D2));
    GeidiGame._pwIcon(c, kind, o);
  }

  @override
  bool shouldRepaint(covariant _PowerIcon old) => old.kind != kind;
}

/// The weapon on its own, small, in the same shapes the character swings in the
/// level: the card says "فأس" and shows a فأس, so the word is never the only
/// thing carrying the mechanic.
class WeaponMark extends CustomPainter {
  WeaponMark({required this.kind, required this.edge});
  final int kind;
  final Color edge;
  @override
  void paint(Canvas c, Size s) {
    final k = math.min(s.width / 50, s.height / 50);
    c.save();
    c.translate(s.width / 2 - 1, s.height * 0.66);
    c.scale(k);
    _drawWeapon(c, kind, Paint()..color = const Color(0xFF1A140C));
    c.restore();
  }

  @override
  bool shouldRepaint(covariant WeaponMark old) =>
      old.kind != kind || old.edge != edge;
}

class CharThumb extends CustomPainter {
  CharThumb({required this.spec, this.big = false, this.lift = 0});
  final CharSpec spec;
  final bool big;
  /// how far off the bottom of the box his feet are drawn, so a name banner
  /// across the bottom of the art does not cut him at the waist
  final double lift;
  @override
  void paint(Canvas c, Size s) {
    // 132 units of height, not 106: the tallest headpiece in the cast (ست
    // فاطمة's dome) reaches above the head, and at 106 it was drawn up into the
    // card's name. Every character is fitted into the same box so the sheet
    // reads as one row of people rather than a row of different sizes.
    // big is the shop card, where the character is the whole point of the card
    final k = big
        ? math.min(s.width / 120, s.height / 150)
        : math.min(s.width / 96, s.height / 132);
    final foot = s.height - 5 - lift;
    c.drawOval(
        Rect.fromCenter(
            center: Offset(s.width / 2, foot),
            width: 54 * k,
            height: 12 * k),
        Paint()..color = const Color(0x33000000));
    drawHeroStyle(c,
        me: spec,
        at: Offset(s.width / 2, foot),
        t: 0,
        vx: 30,
        scale: k,
        style: 3);
  }

  @override
  bool shouldRepaint(covariant CharThumb old) =>
      old.spec != spec || old.lift != lift;
}

// ------------------------------------------------------- roster sheet
// ?roster=1 is the sheet of the ten, so the whole cast can be judged together
// at the size it is drawn on a phone.
class RosterPage extends StatefulWidget {
  const RosterPage({super.key});
  @override
  State<RosterPage> createState() => _RosterPageState();
}

class _RosterPageState extends State<RosterPage> {
  bool _font = true;
  @override
  void initState() {
    super.initState();
    _loadFont();
  }

  Future<void> _loadFont() async {
    if (!GeidiApp.loadFonts) return;
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    await loader.load();
    if (mounted) setState(() => _font = true);
  }

  Widget _cell(int i) {
    final s = cast[i];
    final price = s.price == 0 ? 'من الأول' : '${s.price} قش';
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFBF3DF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: i == 0 ? const Color(0xFF2F6B34) : const Color(0xFFC9A46B),
            width: i == 0 ? 3 : 2),
      ),
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
      child: Column(
        children: [
          Text(s.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontFamily: _font ? 'Cairo' : null,
                  fontSize: 17,
                  height: 1.5,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF2A2018))),
          Text(s.trait,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontFamily: _font ? 'Cairo' : null,
                  fontSize: 11,
                  height: 1.4,
                  color: const Color(0xFF6B5B44))),
          Expanded(
            child: ClipRect(
              child: LayoutBuilder(
                builder: (ctx, box) => CustomPaint(
                    size: Size(box.maxWidth, box.maxHeight),
                    painter: CharThumb(spec: s)),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(
              color:
                  s.price == 0 ? const Color(0xFF2F6B34) : const Color(0xFF6A5326),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(price,
                style: TextStyle(
                    fontFamily: _font ? 'Cairo' : null,
                    fontSize: 12,
                    height: 1.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFFFE7A8))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1C2A1A),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            children: [
              Row(
                children: [
                  Text('عيلة البلد',
                      style: TextStyle(
                          fontFamily: _font ? 'Cairo' : null,
                          fontSize: 25,
                          height: 1.5,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFFFFE7A8))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('عشر شخصيات، كل واحد شكله وحكايته',
                        style: TextStyle(
                            fontFamily: _font ? 'Cairo' : null,
                            fontSize: 13,
                            height: 1.5,
                            color: const Color(0xFFB9AE99))),
                  ),
                  Text('${cast.length}',
                      style: TextStyle(
                          fontFamily: _font ? 'Cairo' : null,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF6DB473))),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: LayoutBuilder(builder: (ctx, box) {
                  final wide = box.maxWidth > box.maxHeight;
                  return GridView.count(
                    crossAxisCount: wide ? 5 : 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: wide ? 0.84 : 0.76,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [for (var i = 0; i < cast.length; i++) _cell(i)],
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------- the hero, drawn properly
// Same character, built from anatomy instead of boxes: shoulders that taper to a
// waist, arms with elbows, legs with knees, a face with a nose and a shaped
// moustache, one light direction from the upper left, and a contact shadow so he
// stands on the ground instead of floating over it.
void drawHeroReal(
  Canvas c, {
  required CharSpec me,
  required Offset at,
  double t = 0,
  double vx = 0,
  double vy = 0,
  bool onGround = true,
  bool facingRight = true,
  double swing = -1,
  double scale = 1,
  int style = 0, // 0 ink cartoon, 1 painted, 2 depth shaded
}) {
  final moving = vx.abs() > 8;
  final spd = (vx.abs() / 320).clamp(0.0, 1.6);
  final phase = t * 9.5 * (moving ? (0.55 + spd) : 0.0);
  final air = !onGround;
  final ink = Paint()..color = const Color(0xFF22190F);
  final robe = Paint()..color = me.robe;
  final robeShade = Paint()..color = _shade(me.robe, 0.16);
  final robeDeep = Paint()..color = _shade(me.robe, 0.30);
  final skin = Paint()..color = me.skin;
  final skinShade = Paint()..color = _shade(me.skin, 0.14);
  final sash = Paint()..color = me.sash;
  final limb = Paint()
    ..color = const Color(0xFF5A422C)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final limbDark = Paint()
    ..color = const Color(0xFF3E2C1C)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final skinLine = Paint()
    ..color = me.skin
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  // the three directions differ in how the shape is lit and outlined, not in
  // what the shape is
  Paint clothOf(Color base) {
    if (style == 1) {
      return Paint()
        ..shader = ui.Gradient.linear(const Offset(-16, -78), const Offset(18, -10), [
          Color.lerp(base, const Color(0xFFFFFFFF), 0.18)!,
          base,
          _shade(base, 0.34),
        ], [
          0.0,
          0.48,
          1.0
        ]);
    }
    if (style == 2) {
      return Paint()
        ..shader = ui.Gradient.linear(const Offset(-18, -84), const Offset(16, -6), [
          Color.lerp(base, const Color(0xFFFFFFFF), 0.36)!,
          base,
          _shade(base, 0.20),
        ], [
          0.0,
          0.40,
          1.0
        ]);
    }
    return Paint()..color = base;
  }

  Paint edgeOf(double w) => Paint()
    ..color = const Color(0xFF241A10)
    ..style = PaintingStyle.stroke
    ..strokeWidth = style == 0 ? w * 1.7 : (style == 1 ? 0.0 : 1.2)
    ..strokeJoin = StrokeJoin.round;

  c.save();
  c.translate(at.dx, at.dy);
  if (scale != 1) c.scale(scale);
  if (!facingRight) c.scale(-1, 1);
  c.rotate(me.stoop);

  // contact shadow, pinned to the ground
  if (onGround) {
    c.drawOval(
        Rect.fromCenter(center: const Offset(0, 1), width: 52, height: 12),
        Paint()..color = const Color(0x33000000));
  }

  final bob = moving ? math.sin(phase * 2) * 1.2 : math.sin(t * 1.6) * 0.8;
  final lift = air ? (vy < 0 ? 6.0 : 2.0) : 0.0;

  // ---- legs: hip, knee, ankle, with the knee folding on the stride
  void leg(bool back) {
    final sw = moving
        ? math.sin(phase + (back ? math.pi : 0)) * 0.75
        : (air ? (back ? -0.35 : 0.25) : 0.0);
    final hip = Offset(back ? -7.5 : 7.5, -42 + bob);
    final knee = Offset(hip.dx + math.sin(sw) * 14, hip.dy + math.cos(sw) * 17);
    final ankle = Offset(knee.dx + math.sin(sw * 0.3) * 3, knee.dy + 18);
    // each leg is its own tapered limb with a thin outline, so the gap between
    // them stays a gap instead of turning into one dark mass
    final legPath = Path()
      ..moveTo(hip.dx - 5.0, hip.dy)
      ..lineTo(hip.dx + 5.0, hip.dy)
      ..quadraticBezierTo(knee.dx + 4.2, knee.dy, ankle.dx + 3.0, ankle.dy)
      ..lineTo(ankle.dx - 3.0, ankle.dy)
      ..quadraticBezierTo(knee.dx - 4.2, knee.dy, hip.dx - 5.0, hip.dy)
      ..close();
    final legCol = back ? const Color(0xFF3E2C1C) : const Color(0xFF6B4E32);
    c.drawPath(legPath, clothOf(legCol));
    c.drawPath(legPath, edgeOf(2.6));
    // the knee, so the bend is legible
    c.drawCircle(Offset(knee.dx, knee.dy), 4.4, clothOf(legCol));
    // foot: sole plus the toes, flat on the ground
    final fy = ankle.dy;
    if (me.feet == 2) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(ankle.dx - 6, fy - 3, 19, 9), const Radius.circular(3)),
          Paint()..color = const Color(0xFF2E2620));
    } else {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(ankle.dx - 6, fy - 2, 17, 7), const Radius.circular(3)),
          Paint()..color = const Color(0xFF9A6B3C));
      if (me.feet == 1) {
        c.drawRect(Rect.fromLTWH(ankle.dx - 5, fy - 1, 15, 2.4),
            Paint()..color = const Color(0xFF6B4526));
      }
    }
  }

  leg(true);

  // ---- galabeya: a cloth with a waist, shoulders and folds
  final hemY = (me.longDress ? -16.0 : -30.0) - lift;
  final swayX = moving ? -5.5 * spd : math.sin(t * 1.6) * 1.2;
  final body = Path()
    ..moveTo(-15, -74 + bob) // left shoulder
    ..lineTo(15, -74 + bob) // right shoulder
    ..quadraticBezierTo(11, -62 + bob, 10, -50 + bob) // waist in
    ..quadraticBezierTo(16, -34, 21 + swayX, hemY)
    ..quadraticBezierTo(0, hemY + 4, -21 + swayX, hemY)
    ..quadraticBezierTo(-16, -34, -10, -50 + bob)
    ..quadraticBezierTo(-11, -62 + bob, -15, -74 + bob)
    ..close();
  c.drawPath(body, Paint()..color = const Color(0xFF2C2016)); // outline
  c.drawPath(body, clothOf(me.robe));
  if (style == 0) {
    c.drawPath(body, edgeOf(4.2)); // a drawn ink line around the cloth
  } else if (style == 1) {
    // painted: no line at all, the form is carried by the shading
  } else {
    c.drawPath(body, edgeOf(1.4));
    // rim light down the lit edge
    c.drawPath(
        Path()
          ..moveTo(-14, -73 + bob)
          ..quadraticBezierTo(-11, -60 + bob, -9.6, -50 + bob)
          ..quadraticBezierTo(-15, -34, -19 + swayX, hemY),
        Paint()
          ..color = const Color(0x66FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round);
  }
  // light from the upper left: the right half of the cloth sits in shade
  c.save();
  c.clipPath(body);
  c.drawRect(const Rect.fromLTWH(0, -90, 40, 90), robeShade);
  c.drawRect(const Rect.fromLTWH(4, -90, 40, 90), robeShade);
  // a fold or two, following the sway
  final fold = Paint()
    ..color = robeDeep.color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2;
  c.drawPath(
      Path()
        ..moveTo(-4, -48 + bob)
        ..quadraticBezierTo(-8 + swayX * 0.4, -34, -10 + swayX, hemY + 2),
      fold);
  c.drawPath(
      Path()
        ..moveTo(5, -46 + bob)
        ..quadraticBezierTo(8 + swayX * 0.4, -32, 11 + swayX, hemY + 3),
      fold);
  c.restore();

  // ---- sash: a wrapped belt, with the knot and a tail
  c.drawPath(
      Path()
        ..moveTo(-11, -49 + bob)
        ..lineTo(11, -49 + bob)
        ..lineTo(12, -42 + bob)
        ..lineTo(-12, -42 + bob)
        ..close(),
      sash);
  c.drawPath(
      Path()
        ..moveTo(-6, -43 + bob)
        ..quadraticBezierTo(-10 + math.sin(t * 4) * 2, -30, -12 + math.sin(t * 4) * 3, -20 - lift),
      Paint()
        ..color = me.sash
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round);

  leg(false);

  // ---- arms: shoulder, elbow, hand, swinging opposite the legs
  void arm(bool back, {bool holdTool = false}) {
    final sw = moving
        ? math.sin(phase + (back ? 0 : math.pi)) * 0.55
        : (air ? (back ? -0.4 : 0.3) : 0.0);
    final sh = Offset(back ? -13.0 : 13.0, -71 + bob);
    final el = Offset(sh.dx + math.sin(sw) * 12, sh.dy + math.cos(sw) * 15);
    final hand = Offset(el.dx + math.sin(sw * 0.6) * 8,
        el.dy + math.cos(sw * 0.6) * 13);
    final sleeveCol = back ? robeDeep.color : me.robe;
    final skinCol = back ? _shade(me.skin, 0.18) : me.skin;
    // the sleeve is a shaped tube from the shoulder to just above the elbow
    final elbowTop = Offset(el.dx + (sh.dx - el.dx) * 0.18, el.dy + (sh.dy - el.dy) * 0.18);
    c.drawPath(
        Path()
          ..moveTo(sh.dx - 5.2, sh.dy - 1)
          ..lineTo(sh.dx + 5.2, sh.dy - 1)
          ..lineTo(elbowTop.dx + 4.4, elbowTop.dy)
          ..lineTo(elbowTop.dx - 4.4, elbowTop.dy)
          ..close(),
        Paint()..color = sleeveCol);
    c.drawPath(
        Path()
          ..moveTo(sh.dx - 5.2, sh.dy - 1)
          ..lineTo(sh.dx + 5.2, sh.dy - 1)
          ..lineTo(elbowTop.dx + 4.4, elbowTop.dy)
          ..lineTo(elbowTop.dx - 4.4, elbowTop.dy)
          ..close(),
        Paint()
          ..color = _shade(sleeveCol, 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
    // bare forearm, then a hand you can see the shape of
    c.drawPath(Path()..moveTo(elbowTop.dx, elbowTop.dy)..lineTo(hand.dx, hand.dy),
        Paint()
          ..color = skinCol
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0
          ..strokeCap = StrokeCap.round);
    c.drawOval(
        Rect.fromCenter(center: hand, width: 7.0, height: 8.0),
        Paint()..color = skinCol);
    if (holdTool) {
      // the hoe sits in this hand
      c.save();
      c.translate(hand.dx, hand.dy);
      final runSwing = moving ? math.sin(phase + math.pi) * 0.55 : 0.0;
      c.rotate(swing > 0
          ? -1.1 + _swingArc(swing) + runSwing * 0.55
          : -0.32 + runSwing);
      c.drawRect(Rect.fromCenter(center: const Offset(0, 20), width: 5, height: 66),
          Paint()..color = const Color(0xFF7A5230));
      c.save();
      c.translate(0, -12);
      c.rotate(-0.7);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(12, 0), width: 26, height: 7),
              const Radius.circular(2)),
          Paint()..color = const Color(0xFF9AA0AC));
      c.restore();
      c.restore();
    }
  }

  arm(true);
  arm(false, holdTool: me.carry == 0);

  // ---- neck and head
  c.drawRect(Rect.fromLTWH(-4.5, -82 + bob, 9, 9), Paint()..color = _shade(me.skin, 0.12));
  final headC = Offset(0, -92 + bob);
  c.drawCircle(headC, 12.6, Paint()..color = const Color(0xFF2C2016));
  c.drawCircle(headC, 11.6, skin);
  c.drawPath(
      Path()
        ..moveTo(-11.2, -94 + bob)
        ..quadraticBezierTo(0, -104 + bob, 11.2, -94 + bob)
        ..quadraticBezierTo(0, -99 + bob, -11.2, -94 + bob)
        ..close(),
      Paint()..color = _shade(me.skin, 0.18)); // brow shadow
  // eyes with pupils
  for (final ex in [-4.4, 4.4]) {
    c.drawOval(Rect.fromCenter(center: Offset(ex, -93 + bob), width: 5.4, height: 6.2),
        Paint()..color = const Color(0xFFFDF6E8));
    c.drawCircle(Offset(ex + 0.9, -93 + bob), 1.9, ink);
  }
  // brows
  for (final ex in [-4.4, 4.4]) {
    c.drawRect(Rect.fromCenter(center: Offset(ex, -97.6 + bob), width: 5.6, height: 1.6),
        Paint()..color = const Color(0xFF3A2A1C));
  }
  // nose
  c.drawPath(
      Path()
        ..moveTo(2.2, -92 + bob)
        ..lineTo(4.6, -87.6 + bob)
        ..lineTo(1.4, -87.4 + bob)
        ..close(),
      Paint()..color = _shade(me.skin, 0.22));
  if (style == 1) {
    // a soft shadow on the shaded side of the face
    c.drawPath(
        Path()
          ..addOval(Rect.fromCenter(center: Offset(4.5, -92 + bob), width: 14, height: 22)),
        Paint()..color = const Color(0x1A000000));
    c.drawCircle(Offset(-3.4, -95.4 + bob), 2.6, Paint()..color = const Color(0x33FFFFFF));
  }
  // moustache with a shape, and the mouth under it
  c.drawPath(
      Path()
        ..moveTo(-6.4, -85 + bob)
        ..quadraticBezierTo(0, -82.4 + bob, 6.4, -85 + bob)
        ..quadraticBezierTo(0, -87.6 + bob, -6.4, -85 + bob)
        ..close(),
      Paint()..color = const Color(0xFF2A1B12));
  c.drawPath(
      Path()
        ..moveTo(-3.2, -81.4 + bob)
        ..quadraticBezierTo(0, -79.6 + bob, 3.2, -81.4 + bob),
      Paint()
        ..color = const Color(0xFF6B3A2A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6);

  if (me.beard == 2) {
    c.drawPath(
        Path()
          ..moveTo(-11, -86 + bob)
          ..quadraticBezierTo(0, -62 + bob, 11, -86 + bob)
          ..quadraticBezierTo(0, -80 + bob, -11, -86 + bob)
          ..close(),
        Paint()..color = me.hair);
  }

  // ---- headwear
  if (me.head == 0) {
    // a wrapped turban: three overlapping bands, wider than the head, with a
    // knot at the side. This is the shape that says Saidi at a glance.
    for (var i = 0; i < 3; i++) {
      final dy = -99.0 - i * 4.6 + bob;
      final wdt = 36.0 - i * 3.4;
      c.drawOval(Rect.fromCenter(center: Offset(0, dy), width: wdt, height: 14),
          Paint()..color = i.isEven ? me.robe : _shade(me.robe, 0.12));
      c.drawOval(Rect.fromCenter(center: Offset(0, dy), width: wdt, height: 14),
          Paint()
            ..color = _shade(me.robe, 0.30)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
    c.drawCircle(Offset(14, -103 + bob), 4.6, Paint()..color = me.sash);
    c.drawCircle(Offset(14, -103 + bob), 4.6,
        Paint()
          ..color = _shade(me.sash, 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
  } else if (me.head == 1) {
    c.drawOval(Rect.fromCenter(center: Offset(0, -103 + bob), width: 34, height: 20),
        Paint()..color = me.robe);
    c.drawOval(Rect.fromCenter(center: Offset(0, -103 + bob), width: 34, height: 20),
        Paint()
          ..color = _shade(me.robe, 0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    c.drawCircle(Offset(12, -108 + bob), 4.6, Paint()..color = me.sash);
  } else if (me.head == 2) {
    c.drawPath(
        Path()
          ..moveTo(-12.4, -94 + bob)
          ..quadraticBezierTo(-16, -110 + bob, 0, -112 + bob)
          ..quadraticBezierTo(16, -110 + bob, 12.4, -94 + bob)
          ..quadraticBezierTo(15, -82 + bob, 9, -78 + bob)
          ..lineTo(-9, -78 + bob)
          ..quadraticBezierTo(-15, -82 + bob, -12.4, -94 + bob)
          ..close(),
        Paint()..color = me.sash);
  } else if (me.head == 3) {
    c.drawCircle(Offset(0, -102 + bob), 12, Paint()..color = me.hair);
    c.drawCircle(Offset(-12, -100 + bob), 5.6, Paint()..color = me.hair);
    c.drawCircle(Offset(12, -100 + bob), 5.6, Paint()..color = me.hair);
    c.drawCircle(Offset(-12, -100 + bob), 2.8, Paint()..color = me.sash);
    c.drawCircle(Offset(12, -100 + bob), 2.8, Paint()..color = me.sash);
  } else if (me.head == 5) {
    c.drawCircle(Offset(0, -100 + bob), 12.2, Paint()..color = me.hair);
    c.drawRect(Rect.fromLTWH(-12, -104 + bob, 24, 6), Paint()..color = me.hair);
  } else if (me.head == 6) {
    c.drawOval(Rect.fromCenter(center: Offset(0, -104 + bob), width: 48, height: 12),
        Paint()..color = const Color(0xFFD9B45E));
    c.drawOval(Rect.fromCenter(center: Offset(0, -110 + bob), width: 24, height: 14),
        Paint()..color = const Color(0xFFC39E48));
  } else {
    c.drawRect(Rect.fromLTWH(-11, -106 + bob, 22, 13),
        Paint()..color = const Color(0xFFA8332B));
    c.drawCircle(Offset(6, -114 + bob), 3.2, Paint()..color = const Color(0xFF2A2018));
  }

  // per direction finishing: the ink version gets a line on the head too, the
  // painted one gets soft shadow and light with no line anywhere
  if (style == 0) {
    c.drawCircle(Offset(0, -92 + bob), 12.0, edgeOf(2.6));
  } else if (style == 1) {
    c.save();
    c.clipPath(body);
    c.drawOval(Rect.fromCenter(center: Offset(12, -42 + bob), width: 42, height: 62),
        Paint()..color = const Color(0x26000000));
    c.drawOval(Rect.fromCenter(center: Offset(-13, -62 + bob), width: 24, height: 30),
        Paint()..color = const Color(0x26FFFFFF));
    c.restore();
    c.drawOval(Rect.fromCenter(center: Offset(0, -83 + bob), width: 17, height: 7),
        Paint()..color = const Color(0x2A000000));
    c.drawOval(Rect.fromCenter(center: Offset(-5, -95 + bob), width: 7, height: 9),
        Paint()..color = const Color(0x1FFFFFFF));
  }

  c.restore();
}

// ------------------------------------------------------- old vs new, one look
class ComparePage extends StatefulWidget {
  const ComparePage({super.key});
  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))
        ..repeat();
  bool _font = true;
  @override
  void initState() {
    super.initState();
    _loadFont();
  }

  Future<void> _loadFont() async {
    if (!GeidiApp.loadFonts) return;
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    await loader.load();
    if (mounted) setState(() => _font = true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF1C2A1A),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              size: Size.infinite,
              painter: _ComparePainter(t: _c.value * 4, font: _font),
            ),
          ),
        ),
      );
}

class _ComparePainter extends CustomPainter {
  _ComparePainter({required this.t, required this.font});
  final double t;
  final bool font;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final sky = Rect.fromLTWH(0, 0, w, h * 0.62);
    canvas.drawRect(
        sky,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3D85EB), Color(0xFFFFF0B8)],
          ).createShader(sky));
    canvas.drawRect(Rect.fromLTWH(0, h * 0.62, w, h * 0.38),
        Paint()..color = fieldPal.soil);
    canvas.drawRect(Rect.fromLTWH(0, h * 0.60, w, 16), Paint()..color = fieldPal.grass);

    void label(String text, Offset at, double size) {
      final tp = TextPainter(
        text: TextSpan(
            text: text,
            style: TextStyle(
                fontFamily: font ? 'Cairo' : null,
                color: Colors.white,
                fontSize: size,
                fontWeight: FontWeight.w800)),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }

    final groundY = h * 0.62;
    // old, left
    drawGeidi(canvas,
        me: cast[0], at: Offset(w * 0.24, groundY + 2), t: t, hoeTilt: -0.3, scale: h / 300);
    label('قبل', Offset(w * 0.24, h * 0.14), 26);
    // new, right
    drawHeroReal(canvas,
        me: cast[0],
        at: Offset(w * 0.72, groundY + 2),
        t: t,
        vx: 40,
        scale: h / 300);
    label('بعد', Offset(w * 0.72, h * 0.14), 26);
    // and the new one at the size he actually sees on a phone
    drawHeroReal(canvas, me: cast[0], at: Offset(w * 0.5, h * 0.93), t: t, vx: 40, scale: 0.72);
    label('في اللعبة', Offset(w * 0.5, h * 0.80), 18);
  }

  @override
  bool shouldRepaint(covariant _ComparePainter old) => old.t != t || old.font != font;
}

// ------------------------------------------------------- three directions
// ?dir=1 ink cartoon, ?dir=2 painted, ?dir=3 depth shaded, ?dir=4 chibi,
// ?dir=5 folk art, ?dir=6 paper cut, ?dir=7 watercolour; ?dir=0 the first
// three on one sheet, ?dir=8 the four new ones
// on one sheet. Each panel shows the character full size, the same at the size
// he appears in the level, and the old drawing at level size for reference.
class DirPage extends StatefulWidget {
  const DirPage({super.key, required this.dir});
  final int dir;
  @override
  State<DirPage> createState() => _DirPageState();
}

class _DirPageState extends State<DirPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))
        ..repeat();
  bool _font = true;
  @override
  void initState() {
    super.initState();
    _loadFont();
  }

  Future<void> _loadFont() async {
    if (!GeidiApp.loadFonts) return;
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    await loader.load();
    if (mounted) setState(() => _font = true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF14200F),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              size: Size.infinite,
              painter: _DirPainter(
                  t: _c.value * 4, dir: widget.dir, font: _font),
            ),
          ),
        ),
      );
}

class _DirPainter extends CustomPainter {
  _DirPainter({required this.t, required this.dir, required this.font});
  final double t;
  final int dir;
  final bool font;

  static const _names = [
    'أ — كرتون مرسوم',
    'ب — مرسوم شبه واقعي',
    'ج — ستايل متدرج',
    'د — شيبّي',
    'هـ — فن شعبي مصري',
    'و — قصاصات ورق',
    'ز — ألوان مائية',
  ];

  void _label(Canvas c, String text, Offset at, double size, {Color col = Colors.white}) {
    final tp = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(
              fontFamily: font ? 'Cairo' : null,
              color: col,
              fontSize: size,
              fontWeight: FontWeight.w800)),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF14200F));

    // dir 0 is the first three on one sheet, dir 8 the four new ones
    final sheet = dir == 0 || dir == 8;
    final rows = dir == 8 ? 4 : (dir == 0 ? 3 : 1);
    for (var r = 0; r < rows; r++) {
      final style = sheet ? (dir == 8 ? 3 + r : r) : dir - 1;
      final top = h * r / rows;
      final rowH = h / rows;
      final groundY = top + rowH * 0.86;

      // the field strip this character stands on, so the level-size test is fair
      final strip = Rect.fromLTWH(0, groundY, w, rowH * 0.14);
      canvas.drawRect(strip, Paint()..color = fieldPal.soil);
      canvas.drawRect(Rect.fromLTWH(0, groundY - 6, w, 10),
          Paint()..color = fieldPal.grass);

      _label(canvas, _names[style], Offset(w * 0.5, top + rowH * 0.10),
          rows > 1 ? (rows == 4 ? 15 : 17) : 24, col: const Color(0xFFFFE7A8));

      // full size
      drawHeroStyle(canvas,
          me: cast[0],
          at: Offset(w * 0.20, groundY),
          t: t,
          vx: 40,
          style: style,
          scale: rowH / 260);
      _label(canvas, 'حجم كبير', Offset(w * 0.20, groundY + rowH * 0.09), 13,
          col: const Color(0xFFB9AE99));

      // at level size
      final levelScale = rowH / 520;
      drawHeroStyle(canvas,
          me: cast[0],
          at: Offset(w * 0.52, groundY),
          t: t,
          vx: 40,
          style: style,
          scale: levelScale);
      _label(canvas, 'حجم اللعبة', Offset(w * 0.52, groundY + rowH * 0.09), 13,
          col: const Color(0xFFB9AE99));

      // the old drawing at the same size
      drawGeidi(canvas,
          me: cast[0], at: Offset(w * 0.80, groundY), t: t, hoeTilt: -0.3, scale: levelScale);
      _label(canvas, 'القديم', Offset(w * 0.80, groundY + rowH * 0.09), 13,
          col: const Color(0xFFB9AE99));
    }
  }

  @override
  bool shouldRepaint(covariant _DirPainter old) =>
      old.t != t || old.dir != dir || old.font != font;
}

// ------------------------------------------------------- directions D..G
// Four more looks, built as different sets of shapes rather than the same
// anatomy relit. D chibi (a third of the height is head), E flat Egyptian folk
// art seen from the side, F stacked paper with a shadow under every layer,
// G watercolour with a wobbling ink line.

void drawHeroStyle(
  Canvas c, {
  required CharSpec me,
  required Offset at,
  double t = 0,
  double vx = 0,
  bool onGround = true,
  bool facingRight = true,
  double swing = -1,
  double scale = 1,
  int style = 0,
  bool emptyHand = false,
  bool climb = false,
}) {
  if (style <= 2) {
    drawHeroReal(c,
        me: me,
        at: at,
        t: t,
        vx: vx,
        onGround: onGround,
        facingRight: facingRight,
        swing: swing,
        scale: scale,
        style: style);
    return;
  }
  final moving = vx.abs() > 8;
  final spd = (vx.abs() / 320).clamp(0.0, 1.6);
  final phase = t * 9.5 * (moving ? (0.55 + spd) : 0.0);
  final bob = moving ? math.sin(phase * 2) * 1.2 : math.sin(t * 1.6) * 0.8;
  c.save();
  c.translate(at.dx, at.dy);
  if (scale != 1) c.scale(scale);
  if (!facingRight) c.scale(-1, 1);
  if (onGround) {
    c.drawOval(Rect.fromCenter(center: const Offset(0, 1), width: 44, height: 11),
        Paint()..color = const Color(0x33000000));
  }
  switch (style) {
    case 3:
      _chibi(c, me, t, moving, phase, bob, swing, onGround,
          emptyHand: emptyHand, climb: climb);
      break;
    case 4:
      _folk(c, me, t, moving, phase, bob);
      break;
    case 5:
      _paper(c, me, t, moving, phase, bob, swing: swing);
      break;
    default:
      _water(c, me, t, moving, phase, bob);
      break;
  }
  c.restore();
}

// ---- D. chibi: head is a third of him, small body, big readable face.
// The body scales per character and the head does not, so a child, a normal
// adult and a heavy old man read apart in the same rig. What a character is
// (headwear, face, prop) lives above the shoulders and in the hands, because
// at level size the body carries almost nothing.
void _chibi(Canvas c, CharSpec me, double t, bool moving, double phase, double bob,
    double swing, bool onGround,
    {bool emptyHand = false, bool climb = false}) {
  final bh = me.hScale; // body height
  final bw = me.wScale; // body width
  final inkCol = const Color(0xFF2A1A10);
  final line = Paint()
    ..color = inkCol
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  final robe = me.robe;
  final robeSh = _shade(robe, 0.13);
  final skin = me.skin;
  final skinSh = _shade(skin, 0.14);
  final sashC = me.sash;
  final cream2 = const Color(0xFFF2E6C8);
  final b = bob;

  // ---- legs: fat stubs, feet flat, sandals
  for (final back in [true, false]) {
    final sw = moving ? math.sin(phase + (back ? math.pi : 0)) * 5.5 * bw : 0.0;
    final hipX = (back ? -9.4 : 9.4) * bw;
    final footX = hipX + sw;
    final hipY = -20 * bh + b;
    final leg = Path()
      ..moveTo(hipX - 6.4 * bw, hipY)
      ..lineTo(hipX + 6.4 * bw, hipY)
      ..quadraticBezierTo(footX + 6.4 * bw, -8 * bh, footX + 5.8 * bw, -2)
      ..lineTo(footX - 5.8 * bw, -2)
      ..quadraticBezierTo(hipX - 6.4 * bw, -8 * bh, hipX - 6.4 * bw, hipY)
      ..close();
    c.drawPath(leg, Paint()..color = back ? skinSh : skin);
    c.drawPath(leg, line);
    final shoe = RRect.fromRectAndRadius(
        Rect.fromLTWH(footX - 6 * bw, -2.6, 12.5 * bw, 5.0), const Radius.circular(2.4));
    c.drawRRect(shoe,
        Paint()..color = me.feet == 0 ? const Color(0xFF9A6B3C) : const Color(0xFF8A5A32));
    c.drawRRect(shoe, line);
    c.drawRect(Rect.fromLTWH(footX - 5.6 * bw, 0.6, 11.2 * bw, 1.8),
        Paint()..color = const Color(0xFF4A2E18));
    c.drawPath(
        Path()
          ..moveTo(footX - 2.6 * bw, -2.4)
          ..lineTo(footX - 0.6 * bw, 2.2),
        Paint()
          ..color = const Color(0xFF3A2412)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
  }

  // ---- the galabeya: short and round, so the head dominates
  // the cloth is not a board: the hem swings with the stride, lifts when he is
  // off the ground, and settles while he stands
  final stride = moving ? math.sin(phase) : math.sin(t * 1.6) * 0.35;
  final hemSway = stride * 6.2 * bw;
  final flare = onGround ? 0.0 : 7.0 + (stride.abs() * 3.0);
  final hem = (me.woman ? -9.0 : -16.0) * bh - flare;
  final shoulderY = -48 * bh + b;
  final shX = (me.woman ? 12.6 : 15.0) * bw;
  final hipX2 = (me.woman ? 16.0 : 18.0) * bw;
  final hemX = (me.woman ? 26.0 : 21.0) * bw;
  final body = Path()
    ..moveTo(-shX, shoulderY)
    ..quadraticBezierTo(-hipX2, -34 * bh, -hemX - hemSway, hem)
    ..quadraticBezierTo(hemSway * 0.6, hem + (me.woman ? 5 : 7) + flare * 0.5,
        hemX - hemSway, hem)
    ..quadraticBezierTo(hipX2, -34 * bh, shX, shoulderY)
    ..quadraticBezierTo(0, shoulderY - 6, -shX, shoulderY)
    ..close();
  c.drawPath(body, Paint()..color = robe);
  c.save();
  c.clipPath(body);
  c.drawRect(Rect.fromLTWH(5 * bw, shoulderY - 8, 40, 60), Paint()..color = robeSh);
  // two folds that travel with the stride
  for (var k = 0; k < 2; k++) {
    final fx = (k == 0 ? -6.0 : 5.0) * bw + hemSway * (k == 0 ? 1.1 : 0.7);
    c.drawPath(
        Path()
          ..moveTo(fx, -46 * bh + b)
          ..quadraticBezierTo(fx + hemSway * 0.5, -30 * bh, fx + hemSway, hem + 2),
        Paint()
          ..color = _shade(robe, 0.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round);
  }
  if (me.outfit == 1) {
    // shirt and trousers: a collar and a placket
    c.drawRect(Rect.fromLTWH(-2, shoulderY + 2, 4, 22), Paint()..color = robeSh);
  }
  c.restore();
  c.drawPath(body, line);

  // ---- sash
  final sash = Path()
    ..moveTo(-13 * bw, -39 * bh + b)
    ..lineTo(13 * bw, -39 * bh + b)
    ..lineTo(14 * bw, -32 * bh + b)
    ..lineTo(-14 * bw, -32 * bh + b)
    ..close();
  c.drawPath(sash, Paint()..color = sashC);
  c.drawPath(sash, line);

  // ---- arms: where the hands are depends on what he is holding
  final armW = 8.0 * bw;
  Offset handAt(bool back) {
    // on the pole both hands are up on it, one above the other: the grip is
    // what tells him he is holding something and not just falling past it
    if (climb) {
      // above the head, not across the face: the hand has to read as a hand
      // on the pole, and the head is drawn over the sleeve
      return Offset((back ? -2.0 : 6.0) * bw, (back ? -90.0 : -96.0) * bh + b);
    }
    final sw = moving ? math.sin(phase + (back ? 0 : math.pi)) * 0.5 : 0.0;
    switch (me.carry) {
      case 2: // water jar, both hands in front
      case 4: // melon, both arms round it
        return Offset((back ? 3.0 : 7.0) * bw, -30 * bh + b);
      case 5: // hands on the hips
        return Offset((back ? -11.0 : 11.0) * bw, -33 * bh + b);
      case 0: // the hoe hand reaches out, clear of the sash
      case 1: // a stick
      case 6: // a cane
        // the prop arm swings with the walk, and the whole hand travels with
        // the swing so the naboot is lifted, not spun on the spot
        final lift = swing > 0 ? _swingHand(swing) : Offset.zero;
        return Offset((back ? -12.5 : 16.5) * bw + lift.dx,
            -31 * bh + b + (moving ? math.sin(phase + math.pi) * 3.0 : 0.0) + lift.dy);
      case 3: // bundle on the head: one hand up steadying it
        return back
            ? Offset(-12.5 * bw, -33 * bh + b)
            : Offset(10.0 * bw, -52 * bh + b);
      default:
        return Offset((back ? -12.5 : 12.5) * bw + math.sin(sw) * 8 * bw,
            -33 * bh + b + math.cos(sw) * 2);
    }
  }

  void drawArm(bool back) {
    final sh = Offset((back ? -12.5 : 12.5) * bw, -45 * bh + b);
    final hand = handAt(back);
    final col = back ? robeSh : robe;
    final skinC = back ? skinSh : skin;
    final sleeve = Path()..moveTo(sh.dx, sh.dy)..lineTo(hand.dx, hand.dy);
    c.drawPath(
        sleeve,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = armW
          ..strokeCap = StrokeCap.round);
    c.drawCircle(hand, 4.3 * bw, Paint()..color = skinC);
    if (!back) c.drawCircle(hand, 4.3 * bw, line);
  }

  drawArm(true);
  drawArm(false);

  // ---- head: fixed size while the body changes
  final hr = 18.6 * (1 + (bw - 1) * 0.12);
  final hc = Offset(0, -70 * bh + b);
  final eyeY = hc.dy + (me.child ? 3.4 : 2.0);
  final eyeW = (me.child ? 10.6 : 9.2) * (1 + (bw - 1) * 0.10);
  final eyeH = me.child ? 12.6 : 11.0;
  final eyeX = 6.6 * (1 + (bw - 1) * 0.16);
  final pupil = me.child ? 3.5 : 3.0;

  if (me.woman) {
    c.drawOval(Rect.fromCenter(center: hc, width: (hr + 1.1) * 2.06, height: (hr + 1.1) * 1.96),
        Paint()..color = inkCol);
    c.drawOval(Rect.fromCenter(center: hc, width: hr * 2.06, height: hr * 1.96),
        Paint()..color = skin);
  } else {
    c.drawCircle(hc, hr + 1.1, Paint()..color = inkCol);
    c.drawCircle(hc, hr, Paint()..color = skin);
  }
  // ears
  for (final s in [-1.0, 1.0]) {
    c.drawCircle(Offset(s * (hr - 1), hc.dy + 2), 3.4, Paint()..color = skinSh);
  }
  // the big readable face
  for (final ex in [-eyeX, eyeX]) {
    c.drawOval(Rect.fromCenter(center: Offset(ex, eyeY), width: eyeW, height: eyeH),
        Paint()..color = const Color(0xFFFDF7EA));
    c.drawOval(Rect.fromCenter(center: Offset(ex, eyeY), width: eyeW, height: eyeH),
        Paint()
          ..color = const Color(0x33231A12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0);
    c.drawCircle(Offset(ex + 1.3, eyeY), pupil, Paint()..color = inkCol);
    c.drawCircle(Offset(ex + 1.3 + pupil * 0.35, eyeY - pupil * 0.45), pupil * 0.34,
        Paint()..color = Colors.white);
    // brow
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset(ex, eyeY - (me.child ? 8.6 : 7.6)),
                width: eyeW * (me.woman ? 0.86 : 0.92),
                height: me.woman ? 1.8 : (me.child ? 2.2 : 2.6)),
            const Radius.circular(1.2)),
        Paint()..color = me.hair);
  }
  if (me.old) {
    // lined brow and a soft lid, the two things that read as age at this size
    for (final ex in [-eyeX, eyeX]) {
      c.drawPath(
          Path()
            ..moveTo(ex - eyeW * 0.5, eyeY - 12.4)
            ..quadraticBezierTo(ex, eyeY - 14.2, ex + eyeW * 0.5, eyeY - 12.4),
          Paint()
            ..color = const Color(0x552A1B12)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4);
      c.drawPath(
          Path()
            ..moveTo(ex - eyeW * 0.5, eyeY - eyeH * 0.42)
            ..quadraticBezierTo(ex, eyeY - eyeH * 0.62, ex + eyeW * 0.5, eyeY - eyeH * 0.42),
          Paint()
            ..color = const Color(0x442A1B12)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3);
    }
  }
  // cheeks
  final cheek = me.child ? 4.6 : 3.4;
  for (final ex in [-(eyeX + 3.6), eyeX + 3.6]) {
    c.drawCircle(Offset(ex, eyeY + 7.0), cheek, Paint()..color = const Color(0x2ED06A4A));
  }
  // nose
  c.drawPath(
      Path()
        ..moveTo(1.0, eyeY + 2.4)
        ..lineTo(3.2, eyeY + 6.6)
        ..lineTo(0.0, eyeY + 7.0)
        ..close(),
      Paint()..color = _shade(skin, 0.24));
  // the beard first, so the moustache and the mouth stay in front of it
  if (me.beard == 2) {
    // a beard that sits on the jaw, so the eyes and nose stay clear
    final beard = Path()
      ..moveTo(-hr + 1.4, eyeY + 10.5)
      ..quadraticBezierTo(0, eyeY + 8.5, hr - 1.4, eyeY + 10.5)
      ..quadraticBezierTo(hr - 1.6, hc.dy + hr + 5.0, 0, hc.dy + hr + 9.5)
      ..quadraticBezierTo(-hr + 1.6, hc.dy + hr + 5.0, -hr + 1.4, eyeY + 10.5)
      ..close();
    c.drawPath(beard, Paint()..color = me.hair);
    c.drawPath(
        beard,
        Paint()
          ..color = _shade(me.hair, 0.32)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6);
    // a couple of strands, so it is hair and not a bib
    for (final dx in [-hr * 0.45, hr * 0.45]) {
      c.drawPath(
          Path()
            ..moveTo(dx, eyeY + 12.0)
            ..quadraticBezierTo(dx * 1.15, hc.dy + hr * 0.75, dx * 0.7, hc.dy + hr + 3.0),
          Paint()
            ..color = _shade(me.hair, 0.22)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2);
    }
  }
  if (me.beard >= 1) {
    c.drawPath(
        Path()
          ..moveTo(-8.4, eyeY + 11.0)
          ..quadraticBezierTo(0, eyeY + 15.2, 8.4, eyeY + 11.0)
          ..quadraticBezierTo(0, eyeY + 7.6, -8.4, eyeY + 11.0)
          ..close(),
        Paint()..color = me.beard == 2 ? _shade(me.hair, 0.26) : me.hair);
  }
  // mouth, only when a beard is not in the way of it
  if (me.beard < 2) {
    c.drawPath(
        Path()
          ..moveTo(-3.4, eyeY + 13.0)
          ..quadraticBezierTo(0, eyeY + 15.2, 3.4, eyeY + 13.0),
        Paint()
          ..color = const Color(0xFF7A3A28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round);
  }

  // ---- headwear: what sits on the head is half of who he is
  void band(double dy, double wd, double ht, Color col) {
    final p = Path()..addOval(Rect.fromCenter(center: Offset(0, hc.dy + dy), width: wd, height: ht));
    c.drawPath(p, Paint()..color = col);
    c.drawPath(p, line);
  }

  switch (me.head) {
    case 1: // turban with the tail hanging down the back
      for (var i = 0; i < 2; i++) {
        band(-15.0 - i * 5.0, 46.0 - i * 6.0, 16, i.isEven ? robe : _shade(robe, 0.10));
      }
      c.drawPath(
          Path()
            ..moveTo(-17, hc.dy - 12)
            ..quadraticBezierTo(-26, hc.dy + 6, -21, hc.dy + 22)
            ..quadraticBezierTo(-18, hc.dy + 6, -13.5, hc.dy - 10)
            ..close(),
          Paint()..color = _shade(robe, 0.10));
      break;
    case 2: // headscarf: the colour of the sash, draped to the shoulders
      final scarf = Path()
        ..moveTo(-hr - 1.5, hc.dy + 9.0)
        ..quadraticBezierTo(-hr - 4.5, hc.dy - hr - 4.0, 0, hc.dy - hr - 6.0)
        ..quadraticBezierTo(hr + 4.5, hc.dy - hr - 4.0, hr + 1.5, hc.dy + 9.0)
        ..quadraticBezierTo(hr * 0.2, hc.dy + 3.0, hr * 0.62, hc.dy - 2.0)
        ..quadraticBezierTo(0, hc.dy - hr + 0.5, -hr * 0.62, hc.dy - 2.0)
        ..quadraticBezierTo(-hr * 0.2, hc.dy + 3.0, -hr - 1.5, hc.dy + 9.0)
        ..close();
      c.drawPath(scarf, Paint()..color = sashC);
      c.drawPath(
          scarf,
          Paint()
            ..color = _shade(sashC, 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..strokeJoin = StrokeJoin.round);
      // the fold where it is tied, and a tail over one shoulder
      c.drawPath(
          Path()
            ..moveTo(-hr * 0.7, hc.dy - hr - 2.0)
            ..quadraticBezierTo(0, hc.dy - hr + 1.5, hr * 0.7, hc.dy - hr - 2.0),
          Paint()
            ..color = _shade(sashC, 0.30)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0);
      c.drawPath(
          Path()
            ..moveTo(-hr - 1.0, hc.dy + 4.0)
            ..quadraticBezierTo(-hr - 6.0, hc.dy + 12.0, -hr - 4.0, hc.dy + 20.0)
            ..quadraticBezierTo(-hr - 1.5, hc.dy + 12.0, -hr * 0.4, hc.dy + 5.0)
            ..close(),
          Paint()..color = _shade(sashC, 0.14));
      break;
    case 3: // bare head with hair
    case 5: // bare head, swept
      final hairP = Path()
        ..moveTo(-hr, hc.dy - 1)
        ..quadraticBezierTo(-hr - 1, hc.dy - hr - 4, 0, hc.dy - hr - 4)
        ..quadraticBezierTo(hr + 1, hc.dy - hr - 4, hr, hc.dy - 1)
        ..quadraticBezierTo(hr * 0.6, hc.dy - 7, 0, hc.dy - 8)
        ..quadraticBezierTo(-hr * 0.6, hc.dy - 7, -hr, hc.dy - 1)
        ..close();
      c.drawPath(hairP, Paint()..color = me.hair);
      if (me.head == 5) {
        c.drawPath(
            Path()
              ..moveTo(-hr * 0.9, hc.dy - 6)
              ..quadraticBezierTo(-2, hc.dy - hr - 6, hr * 0.5, hc.dy - hr + 1)
              ..quadraticBezierTo(0, hc.dy - hr - 1, -hr * 0.9, hc.dy - 6)
              ..close(),
            Paint()..color = me.hair);
      }
      break;
    case 4: // tarboosh with a tassel
      c.drawPath(
          Path()
            ..moveTo(-hr * 0.72, hc.dy - 6)
            ..lineTo(hr * 0.72, hc.dy - 6)
            ..lineTo(hr * 0.62, hc.dy - 20)
            ..lineTo(-hr * 0.62, hc.dy - 20)
            ..close(),
          Paint()..color = const Color(0xFFA8332B));
      c.drawPath(
          Path()
            ..moveTo(-hr * 0.72, hc.dy - 6)
            ..lineTo(hr * 0.72, hc.dy - 6)
            ..lineTo(hr * 0.62, hc.dy - 20)
            ..lineTo(-hr * 0.62, hc.dy - 20)
            ..close(),
          line);
      c.drawCircle(Offset(hr * 0.5, hc.dy - 22), 2.6, Paint()..color = const Color(0xFF2A2018));
      break;
    case 6: // small taqiyah, a dome with a rim
      final cap = Path()
        ..moveTo(-hr * 0.98, hc.dy - 8)
        ..quadraticBezierTo(-hr * 0.92, hc.dy - hr - 5, 0, hc.dy - hr - 5)
        ..quadraticBezierTo(hr * 0.92, hc.dy - hr - 5, hr * 0.98, hc.dy - 8)
        ..quadraticBezierTo(0, hc.dy - 3, -hr * 0.98, hc.dy - 8)
        ..close();
      c.drawPath(cap, Paint()..color = cream2);
      c.drawPath(cap, line);
      c.drawPath(
          Path()
            ..moveTo(-hr * 0.98, hc.dy - 8)
            ..quadraticBezierTo(0, hc.dy - 3, hr * 0.98, hc.dy - 8),
          Paint()
            ..color = _shade(cream2, 0.18)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0);
      break;
    default: // turban, wrapped, knot at the side
      for (var i = 0; i < 2; i++) {
        band(-15.0 - i * 5.0, 46.0 - i * 6.0, 16, i.isEven ? robe : _shade(robe, 0.10));
      }
      for (var i = 0; i < 2; i++) {
        c.drawPath(
            Path()
              ..moveTo(-19.0, hc.dy - 13.0 - i * 5.0)
              ..quadraticBezierTo(0, hc.dy - 7.4 - i * 5.0, 19.0, hc.dy - 13.4 - i * 5.0),
            Paint()
              ..color = _shade(robe, 0.28)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8
              ..strokeCap = StrokeCap.round);
      }
      c.drawCircle(Offset(17, hc.dy - 16), 5.2, Paint()..color = sashC);
      c.drawCircle(Offset(17, hc.dy - 16), 5.2, line);
  }

  // ---- what he carries
  final fh = handAt(false);
  final bhand = handAt(true);
  // every character holds his own weapon, in the same hand, at the same angle:
  // it is what he is seen with in the card, standing, and swinging
  c.save();
  if (!emptyHand) {
    c.translate(fh.dx + 2, fh.dy - 2);
    c.rotate(_propAngle(0.44, moving, phase, t, swing));
    _drawWeapon(c, me.weapon, line);
  }
  c.restore();
  // a bare stick or a hoe in the prop list is the weapon he already holds, so
  // it is not drawn twice; a jar, a melon or a cage still rides along
  // nothing but the weapon in his hand: the jar, the crate, the melon and
  // the cage used to ride along beside it, and two things in two hands read
  // as clutter at phone size. What a character is comes from the weapon and
  // the clothes now.
}

// A held prop never hangs still: it sways with the stride and it arcs when he
// swings it. rest is the angle it hangs at when he is standing.
// The swing, as an angle away from where the arm rests. The old one swept 34
// degrees, which read as a nudge; this one winds up first, then throws the
// naboot through a wide arc and lets it carry past the target. It is the same
// motion for every character that holds something, and it changes nothing about
// what the swing reaches: the hit boxes still key off the timer, not this.

/// One shape per weapon, drawn small: the head is what tells them apart, so it
/// is big and flat rather than detailed.
void drawWeaponForTest(Canvas c, int kind, Paint edge) => _drawWeapon(c, kind, edge);

void _drawWeapon(Canvas c, int kind, Paint edge) {
  final wood = Paint()..color = const Color(0xFF9E6B38);
  final metal = Paint()..color = const Color(0xFFB8BCC7);
  // the grip is the origin, the head is up above it where it can be seen, and
  // the shaft runs down a short way past the hand: at phone size a long shaft
  // reads as a plank across the body, not as a weapon
  void shaft(double w, double top, double bottom) {
    c.drawRect(Rect.fromLTRB(-w - 1, top, w + 1, bottom), edge);
    c.drawRect(Rect.fromLTRB(-w + 1, top + 1, w - 1, bottom - 1), wood);
  }

  switch (kind) {
    case 0: // the hoe: a shaft with a blade across the top
      shaft(2.4, -16, 15);
      c.save();
      c.translate(1, -14);
      c.rotate(-0.62);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(12, 0), width: 26, height: 9),
              const Radius.circular(2)),
          edge);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(12, 0), width: 23, height: 6),
              const Radius.circular(2)),
          metal);
      c.restore();
      break;
    case 1: // the naboot: a straight stick with a knob
      shaft(2.6, -22, 16);
      c.drawCircle(const Offset(0, -20), 7.5, edge);
      c.drawCircle(const Offset(0, -20), 5.5, wood);
      break;
    case 2: // the paddle: a flat rounded blade on a short handle
      shaft(2.2, 2, 15);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(0, -13), width: 23, height: 30),
              const Radius.circular(10)),
          edge);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(0, -13), width: 19, height: 26),
              const Radius.circular(9)),
          wood);
      break;
    case 3: // the mallet: a heavy square head
      shaft(2.6, 4, 15);
      c.drawRect(Rect.fromCenter(center: const Offset(0, -14), width: 30, height: 22), edge);
      c.drawRect(Rect.fromCenter(center: const Offset(0, -14), width: 26, height: 18), wood);
      break;
    case 5: // the cudgel: a knob at each end, shorter and heavier
      shaft(2.8, -18, 16);
      c.drawCircle(const Offset(0, -18), 7.5, edge);
      c.drawCircle(const Offset(0, -18), 5.5, wood);
      c.drawCircle(const Offset(0, 16), 6.5, edge);
      c.drawCircle(const Offset(0, 16), 4.5, wood);
      break;
    case 6: // the club: thick, with two dark bands round the shaft
      shaft(3.2, -20, 18);
      for (final y in [-8.0, 4.0]) {
        c.drawRect(Rect.fromLTRB(-5.2, y, 5.2, y + 4.4), edge);
        c.drawRect(Rect.fromLTRB(-4.0, y + 1, 4.0, y + 3.4),
            Paint()..color = const Color(0xFF6B4526));
      }
      c.drawCircle(const Offset(0, -20), 7.0, edge);
      c.drawCircle(const Offset(0, -20), 5.0, wood);
      break;
    case 7: // the staff with a ball finial and a collar under it
      shaft(2.0, -28, 22);
      c.drawCircle(const Offset(0, -30), 6.5, edge);
      c.drawCircle(const Offset(0, -30), 4.5, wood);
      c.drawRect(Rect.fromLTRB(-4.4, -24, 4.4, -20), edge);
      break;
    case 8: // the forked staff: two prongs at the top
      shaft(2.2, -24, 22);
      for (final d in [-1.0, 1.0]) {
        c.drawPath(
            Path()
              ..moveTo(0, -24)
              ..quadraticBezierTo(d * 5, -32, d * 8, -40),
            Paint()
              ..color = edge.color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 6.4
              ..strokeCap = StrokeCap.round);
        c.drawPath(
            Path()
              ..moveTo(0, -24)
              ..quadraticBezierTo(d * 5, -32, d * 8, -40),
            Paint()
              ..color = wood.color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.6
              ..strokeCap = StrokeCap.round);
      }
      break;
    case 9: // the peel: a wide flat blade with a straight top on a short handle
      shaft(2.2, 2, 16);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(0, -14), width: 30, height: 24),
              const Radius.circular(3)),
          edge);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: const Offset(0, -14), width: 26, height: 20),
              const Radius.circular(2)),
          wood);
      break;
    case 10: // the melon, green with dark stripes
      c.drawCircle(const Offset(0, -12), 13, edge);
      c.drawCircle(const Offset(0, -12), 11, Paint()..color = const Color(0xFF3E7B3A));
      for (final o in [-6.0, 0.0, 6.0]) {
        c.drawPath(
            Path()
              ..moveTo(o - 2.5, -22)
              ..quadraticBezierTo(o * 1.7, -12, o - 2.5, -2),
            Paint()
              ..color = const Color(0xFF2A5F2E)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.6);
      }
      break;
    case 11: // the water pot: a round jar with a neck
      c.drawPath(
          Path()
            ..moveTo(-11, -4)
            ..quadraticBezierTo(-14, -18, 0, -20)
            ..quadraticBezierTo(14, -18, 11, -4)
            ..quadraticBezierTo(0, 4, -11, -4)
            ..close(),
          edge);
      c.drawPath(
          Path()
            ..moveTo(-10, -5)
            ..quadraticBezierTo(-13, -17, 0, -19)
            ..quadraticBezierTo(13, -17, 10, -5)
            ..quadraticBezierTo(0, 2, -10, -5)
            ..close(),
          Paint()..color = const Color(0xFFC97A4A));
      c.drawRect(Rect.fromLTRB(-5, -24, 5, -19), edge);
      break;
    case 12: // the bucket: a pail with a handle
      c.drawPath(
          Path()
            ..moveTo(-10, -18)
            ..lineTo(10, -18)
            ..lineTo(7.5, 2)
            ..lineTo(-7.5, 2)
            ..close(),
          edge);
      c.drawPath(
          Path()
            ..moveTo(-8.4, -16.6)
            ..lineTo(8.4, -16.6)
            ..lineTo(6.3, 0.6)
            ..lineTo(-6.3, 0.6)
            ..close(),
          Paint()..color = const Color(0xFF9AA0AC));
      c.drawPath(
          Path()
            ..moveTo(-10, -18)
            ..quadraticBezierTo(0, -30, 10, -18),
          Paint()
            ..color = edge.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
      break;
    default: // the staff: longer than the stick, with a crook at the top
      shaft(2.2, -30, 20);
      c.drawPath(
          Path()
            ..moveTo(0, -26)
            ..quadraticBezierTo(-14, -34, -12, -46),
          Paint()
            ..color = edge.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..strokeCap = StrokeCap.round);
      c.drawPath(
          Path()
            ..moveTo(0, -26)
            ..quadraticBezierTo(-14, -34, -12, -46),
          Paint()
            ..color = wood.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.5
            ..strokeCap = StrokeCap.round);
      break;
  }
}

/// The weapon as the side-view hero holds it. Five shapes, each with a head
/// that reads at the size he is drawn: a hoe blade, a knobbed stick, a paddle,
/// a mallet and a staff with a crook.
void _weaponInHand(Canvas c, int kind, Offset hand, double swing,
    void Function(Path, Color) layer, Paint line, bool striking) {
  c.save();
  c.translate(hand.dx, hand.dy);
  c.rotate(striking ? -0.9 + _swingArc(swing) : 0.34);
  const wood = Color(0xFF8A5A32);
  const metal = Color(0xFF9AA0AC);
  Path shaft(double w, double top, double bottom) => Path()
    ..moveTo(-w, top)
    ..lineTo(w, top)
    ..lineTo(w * 1.25, bottom)
    ..lineTo(-w * 0.9, bottom)
    ..close();
  switch (kind) {
    case 0: // the hoe
      layer(shaft(2.1, -6, 46), wood);
      layer(
          Path()
            ..moveTo(-2, -10)
            ..lineTo(18, -19)
            ..lineTo(21, -12)
            ..lineTo(-1, -4)
            ..close(),
          metal);
      break;
    case 1: // the naboot: a knobbed stick
      layer(shaft(2.2, -14, 44), wood);
      layer(Path()..addOval(Rect.fromCenter(center: const Offset(0, -18), width: 11, height: 11)), wood);
      break;
    case 2: // the paddle
      layer(shaft(1.9, 4, 42), wood);
      layer(
          Path()
            ..addRRect(RRect.fromRectAndRadius(
                Rect.fromCenter(center: const Offset(0, -10), width: 17, height: 26),
                const Radius.circular(8))),
          wood);
      break;
    case 3: // the mallet
      layer(shaft(2.2, 2, 44), wood);
      layer(
          Path()
            ..addRRect(RRect.fromRectAndRadius(
                Rect.fromCenter(center: const Offset(0, -13), width: 24, height: 17),
                const Radius.circular(3))),
          wood);
      break;
    default: // the staff, longer, with a crook at the top
      layer(shaft(1.8, -30, 52), wood);
      layer(
          Path()
            ..moveTo(0, -30)
            ..quadraticBezierTo(-12, -38, -9, -47)
            ..lineTo(-5, -46)
            ..quadraticBezierTo(-7, -39, 1, -32)
            ..close(),
          wood);
      break;
  }
  c.restore();
}

double _swingArc(double swing) {
  // The swing timer runs 0.34 down to 0; p is 0 at the start and 1 at the end.
  // The naboot is drawn from the hand with the blade at its far end, so the
  // angles are chosen by where the BLADE has to be: at rest it leans back past
  // the shoulder, the lift turns it to straight up over his head, and the
  // strike throws it forward and down. The old arc turned it past vertical and
  // ended with the stick upside down behind him, which is why the lift never
  // read as a lift.
  final p = (1.0 - swing / 0.34).clamp(0.0, 1.0);
  if (p < 0.26) return -0.80 * (p / 0.26); // the lift: blade up over his head
  if (p < 0.46) return -0.80; // held up, one beat long enough to see
  if (p < 0.62) return -0.80 + 3.15 * ((p - 0.46) / 0.16); // the strike
  return 1.95 - 1.30 * ((p - 0.62) / 0.38); // follow through, then settle
}

// The hand is not a hinge: it travels with the swing, up to shoulder height and
// back for the lift, then forward and down for the strike. Without this the
// stick pivots about a hand that never moves and reads as a spinning prop.
Offset _swingHand(double swing) {
  final p = (1.0 - swing / 0.34).clamp(0.0, 1.0);
  if (p < 0.26) {
    final q = p / 0.26;
    return Offset(-5.0 * q, -27.0 * q);
  }
  if (p < 0.46) return const Offset(-5.0, -27.0);
  if (p < 0.62) {
    // the strike carries the hand out in front of him, so the naboot ends the
    // swing clear of his own silhouette instead of across his chest - that
    // separation is what makes the hit read at phone size
    final q = (p - 0.46) / 0.16;
    return Offset(-5.0 + 21.0 * q, -27.0 + 25.0 * q);
  }
  // the follow-through picks up exactly where the strike left the hand, so the
  // arm never jumps back to the body in one frame
  final q = (p - 0.62) / 0.38;
  return Offset(16.0 * (1 - q), -2.0 * (1 - q));
}

double _propAngle(double rest, bool moving, double phase, double t, double swing) {
  final sway = moving ? math.sin(phase) * 0.16 : math.sin(t * 1.6) * 0.05;
  if (swing <= 0) return rest + sway;
  return rest + _swingArc(swing) + sway * 0.4;
}

// ---- E. Egyptian folk art: flat, profile-facing, heavy even line, patterned
// cloth, a limited earth palette, in the spirit of painted walls
void _folk(Canvas c, CharSpec me, double t, bool moving, double phase, double bob) {
  const inkC = Color(0xFF3A2314);
  const cream = Color(0xFFF0E2BE);
  const ochre = Color(0xFFC88A3A);
  const brick = Color(0xFFA63A28);
  const blue = Color(0xFF23507A);
  final skin = Color.lerp(const Color(0xFFCB8B52), me.skin, 0.3)!;
  final skinSh = _shade(skin, 0.12);
  final b = bob * 0.7;
  final line = Paint()
    ..color = inkC
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  // legs: two straight columns, flat feet, far one in shadow
  for (final back in [true, false]) {
    final sw = moving ? math.sin(phase + (back ? math.pi : 0)) * 3.0 : 0.0;
    final x = back ? -7.0 : 6.0;
    final footX = x + sw;
    final leg = Path()
      ..moveTo(x - 5.0, -26)
      ..lineTo(x + 5.0, -26)
      ..lineTo(footX + 5.0, -3)
      ..lineTo(footX - 5.0, -3)
      ..close();
    c.drawPath(leg, Paint()..color = back ? skinSh : skin);
    c.drawPath(leg, line);
    final foot = Path()
      ..moveTo(footX - 5.5, -3)
      ..lineTo(footX + 5.5, -3)
      ..lineTo(footX + 7.0, 0)
      ..lineTo(footX - 7.0, 0)
      ..close();
    c.drawPath(foot, Paint()..color = const Color(0xFF6B4526));
    c.drawPath(foot, line);
  }

  // the galabeya in profile: narrow, flaring to the hem
  final hemY = -24.0;
  final body = Path()
    ..moveTo(-7, -78 + b)
    ..lineTo(7, -78 + b)
    ..quadraticBezierTo(11, -60, 12, -46)
    ..lineTo(19, hemY)
    ..lineTo(-15, hemY)
    ..quadraticBezierTo(-11, -56, -7, -78 + b)
    ..close();
  c.drawPath(body, Paint()..color = cream);
  c.drawPath(body, line);
  // the back of the cloth in flat shade, a folk convention
  c.save();
  c.clipPath(body);
  c.drawRect(const Rect.fromLTWH(-15, -80, 7, 60), Paint()..color = const Color(0x1A3A2314));
  c.restore();

  // hem band with a row of triangles
  final bandTop = hemY - 8;
  c.drawPath(
      Path()
        ..moveTo(-15.4, bandTop)
        ..lineTo(19.4, bandTop)
        ..lineTo(19, hemY)
        ..lineTo(-15, hemY)
        ..close(),
      Paint()..color = ochre);
  for (var i = 0; i < 6; i++) {
    final x = -13.0 + i * 5.6;
    c.drawPath(
        Path()
          ..moveTo(x, bandTop + 1.4)
          ..lineTo(x + 2.6, bandTop + 6.4)
          ..lineTo(x + 5.2, bandTop + 1.4)
          ..close(),
        Paint()..color = i.isEven ? brick : blue);
  }
  c.drawPath(
      Path()
        ..moveTo(-15.4, bandTop)
        ..lineTo(19.4, bandTop),
      line);

  // sash: a red band across the middle with its own pattern
  final sash = Path()
    ..moveTo(-10, -56 + b)
    ..lineTo(11, -54 + b)
    ..lineTo(12, -45 + b)
    ..lineTo(-11, -47 + b)
    ..close();
  c.drawPath(sash, Paint()..color = brick);
  c.drawPath(sash, line);
  for (var i = 0; i < 4; i++) {
    final x = -7.0 + i * 4.6;
    c.drawCircle(Offset(x, -50 + b), 1.5, Paint()..color = cream);
  }

  // one arm, in profile, in front
  final sw = moving ? math.sin(phase) * 0.5 : 0.0;
  final sh = Offset(6.0, -74 + b);
  final hand = Offset(sh.dx + 11 + sw * 6, sh.dy + 20);
  final armLine = Path()
    ..moveTo(sh.dx, sh.dy)
    ..lineTo(hand.dx, hand.dy);
  c.drawPath(
      armLine,
      Paint()
        ..color = inkC
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11.6
        ..strokeCap = StrokeCap.round);
  c.drawPath(
      armLine,
      Paint()
        ..color = cream
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8.2
        ..strokeCap = StrokeCap.round);
  c.drawCircle(hand, 4.4, Paint()..color = skin);
  c.drawCircle(hand, 4.4, line);
  if (me.carry == 0) {
    c.save();
    c.translate(hand.dx, hand.dy);
    c.rotate(-0.3);
    final pole = Path()
      ..moveTo(-2.4, -6)
      ..lineTo(2.4, -6)
      ..lineTo(3.0, 46)
      ..lineTo(-1.8, 46)
      ..close();
    c.drawPath(pole, Paint()..color = const Color(0xFF8A5A32));
    c.drawPath(pole, line);
    c.save();
    c.translate(0, -6);
    c.rotate(-0.62);
    final blade = Path()
      ..moveTo(-3, -4)
      ..lineTo(21, -7)
      ..lineTo(24, 1)
      ..lineTo(-2, 5)
      ..close();
    c.drawPath(blade, Paint()..color = const Color(0xFF8E949F));
    c.drawPath(blade, line);
    c.restore();
    c.restore();
  }

  // head in profile, facing right
  final head = Path()
    ..moveTo(-10.5, -96 + b)
    ..quadraticBezierTo(-13, -110 + b, 0, -110 + b)
    ..quadraticBezierTo(11.5, -110 + b, 12.0, -99 + b)
    ..lineTo(12.4, -95.6 + b)
    ..lineTo(18.6, -93.0 + b)
    ..lineTo(12.2, -90.6 + b)
    ..lineTo(13.0, -88.4 + b)
    ..lineTo(11.4, -84.2 + b)
    ..quadraticBezierTo(4.5, -78.6 + b, -1.5, -80.2 + b)
    ..lineTo(-9.4, -84 + b)
    ..close();
  c.drawPath(head, Paint()..color = skin);
  c.drawPath(head, line);
  // the eye, seen from the side
  c.drawPath(
      Path()
        ..moveTo(2.6, -95.4 + b)
        ..quadraticBezierTo(7.0, -99.2 + b, 11.0, -95.2 + b)
        ..quadraticBezierTo(7.0, -91.8 + b, 2.6, -95.4 + b)
        ..close(),
      Paint()..color = const Color(0xFFFDF7EA));
  c.drawPath(
      Path()
        ..moveTo(2.6, -95.4 + b)
        ..quadraticBezierTo(7.0, -99.2 + b, 11.0, -95.2 + b),
      Paint()
        ..color = inkC
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round);
  c.drawCircle(Offset(7.8, -95.2 + b), 2.6, Paint()..color = inkC);
  // brow, heavy
  c.drawPath(
      Path()
        ..moveTo(3.2, -99.0 + b)
        ..quadraticBezierTo(7.4, -101.0 + b, 11.2, -98.6 + b),
      Paint()
        ..color = inkC
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round);
  // moustache, flat and wide, a folk shape
  c.drawPath(
      Path()
        ..moveTo(13.0, -90.0 + b)
        ..quadraticBezierTo(15.4, -89.8 + b, 15.8, -88.8 + b)
        ..quadraticBezierTo(12.2, -86.4 + b, 5.6, -87.0 + b)
        ..quadraticBezierTo(9.0, -88.0 + b, 13.0, -90.0 + b)
        ..close(),
      Paint()..color = const Color(0xFF2A1B12));
  // beard line along the jaw
  c.drawPath(
      Path()
        ..moveTo(9.6, -84.4 + b)
        ..quadraticBezierTo(4, -79.6 + b, -1.4, -80.6 + b),
      Paint()
        ..color = inkC
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round);

  // turban: flat bands with a patterned edge, and a knot with a tail at the back
  for (var i = 0; i < 2; i++) {
    final dy = -104.4 - i * 4.4 + b;
    final wd = 34.0 - i * 5.0;
    c.drawOval(Rect.fromCenter(center: Offset(-1.0, dy), width: wd, height: 14),
        Paint()..color = i.isEven ? cream : _shade(cream, 0.08));
    c.drawOval(Rect.fromCenter(center: Offset(-1.0, dy), width: wd, height: 14), line);
  }
  // a line of small blue triangles on the turban band
  for (var i = 0; i < 4; i++) {
    final x = -12.0 + i * 6.4;
    c.drawPath(
        Path()
          ..moveTo(x, -100.4 + b)
          ..lineTo(x + 2.0, -97.6 + b)
          ..lineTo(x + 4.0, -100.4 + b)
          ..close(),
        Paint()..color = blue);
  }
  c.drawCircle(Offset(-15.0, -99.0 + b), 4.4, Paint()..color = brick);
  c.drawCircle(Offset(-15.0, -99.0 + b), 4.4, line);
  c.drawPath(
      Path()
        ..moveTo(-16.5, -97.0 + b)
        ..quadraticBezierTo(-19.5, -90.0 + b, -17.0, -84.0 + b),
      Paint()
        ..color = brick
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round);
}

// ---- F. paper cut: a few stacked layers, a soft shadow between each, so the
// figure has real depth without any shading at all
void _paper(Canvas c, CharSpec me, double t, bool moving, double phase, double bob,
    {double swing = -1}) {
  final b = bob * 0.6;
  const cream = Color(0xFFF2E6C8);
  const creamDeep = Color(0xFFDBC9A2);
  const skin = Color(0xFFD89A64);
  const skinDeep = Color(0xFFC4864F);
  const brick = Color(0xFFB4432C);
  final inkC = const Color(0xFF3A2412);

  void layer(Path p, Color col, {double dx = 0, double dy = 0}) {
    final pp = p.shift(Offset(dx, dy));
    c.drawPath(
        pp.shift(const Offset(2.6, 3.4)),
        Paint()
          ..color = const Color(0x4A2A1608)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.8));
    c.drawPath(pp, Paint()..color = col);
  }

  // legs behind the cloth
  for (final back in [true, false]) {
    final sw = moving ? math.sin(phase + (back ? math.pi : 0)) * 4.0 : 0.0;
    final x = (back ? -8.0 : 7.0) + sw;
    final leg = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 4.6, -26, 9.2, 23), const Radius.circular(3)));
    layer(leg, back ? skinDeep : skin);
    final shoe = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 6.4, -4.4, 14.4, 5.4), const Radius.circular(2.6)));
    layer(shoe, const Color(0xFF6B4526));
  }

  // back arm
  final backArm = Path()
    ..moveTo(-15, -74 + b)
    ..lineTo(-9, -73 + b)
    ..lineTo(-14, -50 + b)
    ..lineTo(-20, -51 + b)
    ..close();
  layer(backArm, creamDeep);

  // the galabeya: one clean cut silhouette
  final robe = Path()
    ..moveTo(-17, -78 + b)
    ..lineTo(17, -78 + b)
    ..quadraticBezierTo(13, -58, 12, -44 + b)
    ..quadraticBezierTo(19, -30, 24, -19)
    ..quadraticBezierTo(0, -13, -24, -19)
    ..quadraticBezierTo(-19, -30, -12, -44 + b)
    ..quadraticBezierTo(-13, -58, -17, -78 + b)
    ..close();
  layer(robe, cream);
  // a fold cut out of the same sheet, laid on top
  final fold = Path()
    ..moveTo(2, -70 + b)
    ..quadraticBezierTo(6, -46, 9, -21)
    ..quadraticBezierTo(13, -22, 13.5, -24)
    ..quadraticBezierTo(9, -48, 7, -70 + b)
    ..close();
  layer(fold, creamDeep, dx: 0.6);

  // sash, its own strip of paper
  final sash = Path()
    ..moveTo(-14, -50 + b)
    ..lineTo(13, -49 + b)
    ..lineTo(14, -41 + b)
    ..lineTo(-14, -42 + b)
    ..close();
  layer(sash, brick);

  // front arm with the hoe
  final sh = Offset(13.0, -73 + b);
  final sw = moving ? math.sin(phase) * 0.5 : 0.0;
  final hand = Offset(sh.dx + 7 + sw * 6, sh.dy + 22);
  final sleeve = Path()
    ..moveTo(sh.dx - 5, sh.dy)
    ..lineTo(sh.dx + 5, sh.dy)
    ..lineTo(hand.dx + 4.2, hand.dy - 4)
    ..lineTo(hand.dx - 4.2, hand.dy - 4)
    ..close();
  layer(sleeve, cream);
  layer(Path()..addOval(Rect.fromCenter(center: hand, width: 9, height: 10)), skin);
  // the weapon in his hand: the same one in the shop card, standing still, and
  // in the swing, and it turns with the swing so the hit is visible
  _weaponInHand(c, me.weapon, hand, swing, layer,
      Paint()..color = inkC, swing >= 0);

  // head, then turban, then the face cut into the top layer
  layer(
      Path()
        ..addRRect(RRect.fromRectAndRadius(
            Rect.fromLTWH(-4, -84 + b, 9, 12), const Radius.circular(3))),
      skinDeep);
  final headP = Path()
    ..addRRect(RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(1, -90 + b), width: 22, height: 24),
        const Radius.circular(9)));
  layer(headP, skin);
  final turban1 = Path()
    ..addOval(Rect.fromCenter(center: Offset(1, -99 + b), width: 42, height: 12));
  layer(turban1, cream);
  final turban2 = Path()
    ..addOval(Rect.fromCenter(center: Offset(1, -104 + b), width: 34, height: 12));
  layer(turban2, creamDeep);
  layer(Path()..addOval(Rect.fromCenter(center: Offset(16, -100 + b), width: 9, height: 9)), brick);
  // face: a hole for the eye, a strip for the brow, the moustache as its own cut
  for (final ex in [-4.2, 5.6]) {
    c.drawOval(Rect.fromCenter(center: Offset(ex, -92.4 + b), width: 5.6, height: 6.8),
        Paint()..color = const Color(0xFFFDF7EA));
    c.drawCircle(Offset(ex + 0.8, -92.4 + b), 2.0, Paint()..color = inkC);
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(ex, -96.6 + b), width: 6.4, height: 1.7),
            const Radius.circular(1)),
        Paint()..color = inkC);
  }
  c.drawPath(
      Path()
        ..moveTo(-1.6, -86.6 + b)
        ..quadraticBezierTo(5.4, -83.0 + b, 11.6, -87.2 + b)
        ..quadraticBezierTo(10.0, -85.4 + b, 5.0, -84.2 + b)
        ..quadraticBezierTo(1.4, -85.2 + b, -1.6, -86.6 + b)
        ..close(),
      Paint()..color = const Color(0xFF2A1B12));
}

// ---- G. watercolour and ink: colour that runs past a wobbling hand-drawn line
Path _wobble(Path src, double amp, double seed) {
  final out = Path();
  for (final m in src.computeMetrics()) {
    final len = m.length;
    if (len <= 0) continue;
    final n = math.max(10, (len / 5.0).round());
    for (var i = 0; i <= n; i++) {
      final tan = m.getTangentForOffset(len * i / n);
      if (tan == null) continue;
      final off = math.sin(i * 1.05 + seed) * amp + math.sin(i * 0.47 + seed * 2.3) * amp * 0.5;
      final p = tan.position + Offset(-tan.vector.dy, tan.vector.dx) * off;
      if (i == 0) {
        out.moveTo(p.dx, p.dy);
      } else {
        out.lineTo(p.dx, p.dy);
      }
    }
  }
  return out;
}

final List<Offset> _wgrain = () {
  final r = math.Random(17);
  return List.generate(210, (_) => Offset(r.nextDouble() * 56 - 28, -r.nextDouble() * 118));
}();

void _water(Canvas c, CharSpec me, double t, bool moving, double phase, double bob) {
  final b = bob;
  final inkC = const Color(0xFF46301F);
  final paper = const Color(0xFFF6EEDC);
  final robe = Color.lerp(me.robe, paper, 0.22)!;
  final wash = const Color(0x337E93AE);
  final skin = Color.lerp(me.skin, paper, 0.14)!;
  final sashC = Color.lerp(me.sash, const Color(0xFF8E3A2A), 0.25)!;

  void ink(Path p, {double w = 2.4, double amp = 0.9, double seed = 1}) {
    c.drawPath(
        _wobble(p, amp, seed),
        Paint()
          ..color = inkC.withValues(alpha: 0.78)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round);
  }

  // legs, painted first, the cloth runs over them
  for (final back in [true, false]) {
    final sw = moving ? math.sin(phase + (back ? math.pi : 0)) * 0.7 : 0.0;
    final hip = Offset(back ? -7.5 : 7.5, -42 + b);
    final knee = Offset(hip.dx + math.sin(sw) * 12, hip.dy + math.cos(sw) * 16);
    final ankle = Offset(knee.dx + math.sin(sw * 0.3) * 3, knee.dy + 17);
    final legP = Path()
      ..moveTo(hip.dx - 5, hip.dy)
      ..lineTo(hip.dx + 5, hip.dy)
      ..quadraticBezierTo(knee.dx + 4, knee.dy, ankle.dx + 3, ankle.dy)
      ..lineTo(ankle.dx - 3, ankle.dy)
      ..quadraticBezierTo(knee.dx - 4, knee.dy, hip.dx - 5, hip.dy)
      ..close();
    c.drawPath(legP.shift(const Offset(-0.8, -0.6)), Paint()..color = back ? _shade(skin, 0.2) : skin);
    ink(legP, w: 2.0, seed: back ? 2 : 3);
    final foot = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(ankle.dx - 6, ankle.dy - 2, 18, 7), const Radius.circular(3)));
    c.drawPath(foot.shift(const Offset(0.6, 0.8)), Paint()..color = const Color(0xFF7A4A28));
    ink(foot, w: 2.0, seed: 4);
  }

  // the galabeya: a wet wash, then the line laid over it
  final hemY = (me.longDress ? -16.0 : -30.0) - (moving ? 0 : 0);
  final swayX = moving ? -4.0 : math.sin(t * 1.6) * 1.2;
  final body = Path()
    ..moveTo(-15, -74 + b)
    ..lineTo(15, -74 + b)
    ..quadraticBezierTo(11, -62 + b, 10, -50 + b)
    ..quadraticBezierTo(16, -34, 21 + swayX, hemY)
    ..quadraticBezierTo(0, hemY + 4, -21 + swayX, hemY)
    ..quadraticBezierTo(-16, -34, -10, -50 + b)
    ..quadraticBezierTo(-11, -62 + b, -15, -74 + b)
    ..close();
  // colour running a little past the line
  c.drawPath(body.shift(const Offset(-1.2, -1.0)), Paint()..color = robe);
  c.save();
  c.clipPath(body);
  c.drawRect(Rect.fromLTWH(2, -90, 40, 90), Paint()..color = wash);
  c.drawRect(Rect.fromLTWH(-30, -90, 34, 40), Paint()..color = const Color(0x1AFFF6E0));
  for (final g in _wgrain) {
    c.drawCircle(g + Offset(0, b), 0.75, Paint()..color = const Color(0x0C231A12));
  }
  c.restore();
  ink(body, w: 2.6, seed: 5);
  // one loose wash mark on the cloth
  c.drawPath(
      Path()
        ..moveTo(-6, -52 + b)
        ..quadraticBezierTo(-11, -36, -12 + swayX, hemY + 2),
      Paint()
        ..color = const Color(0x2A6B5A44)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round);

  // sash, wet red
  final sash = Path()
    ..moveTo(-11, -49 + b)
    ..lineTo(11, -49 + b)
    ..lineTo(12, -42 + b)
    ..lineTo(-12, -42 + b)
    ..close();
  c.drawPath(sash.shift(const Offset(0.8, -0.8)), Paint()..color = sashC);
  ink(sash, w: 2.0, seed: 6);

  // arms
  for (final back in [true, false]) {
    final sw = moving ? math.sin(phase + (back ? 0 : math.pi)) * 0.55 : 0.0;
    final sh = Offset(back ? -13.0 : 13.0, -71 + b);
    final el = Offset(sh.dx + math.sin(sw) * 12, sh.dy + math.cos(sw) * 15);
    final hand = Offset(el.dx + math.sin(sw * 0.6) * 8, el.dy + math.cos(sw * 0.6) * 13);
    c.drawPath(
        Path()
          ..moveTo(sh.dx, sh.dy)
          ..lineTo(el.dx, el.dy),
        Paint()
          ..color = back ? _shade(robe, 0.2) : robe
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8.6
          ..strokeCap = StrokeCap.round);
    ink(Path()
      ..moveTo(sh.dx - 4.4, sh.dy - 1)
      ..lineTo(el.dx - 3.6, el.dy)
      ..moveTo(sh.dx + 4.4, sh.dy - 1)
      ..lineTo(el.dx + 3.6, el.dy), w: 1.9, seed: back ? 7 : 8);
    c.drawPath(
        Path()
          ..moveTo(el.dx, el.dy)
          ..lineTo(hand.dx, hand.dy),
        Paint()
          ..color = back ? _shade(skin, 0.18) : skin
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.0
          ..strokeCap = StrokeCap.round);
    c.drawOval(Rect.fromCenter(center: hand, width: 7.6, height: 8.6),
        Paint()..color = back ? _shade(skin, 0.18) : skin);
    ink(Path()..addOval(Rect.fromCenter(center: hand, width: 7.6, height: 8.6)),
        w: 1.8, seed: 9);
    if (!back && me.carry == 0) {
      c.save();
      c.translate(hand.dx, hand.dy);
      c.rotate(-0.32);
      c.drawPath(
          Path()
            ..moveTo(-2.2, 0)
            ..lineTo(2.2, 0)
            ..lineTo(2.4, 62)
            ..lineTo(-1.8, 62)
            ..close(),
          Paint()..color = const Color(0xFF8A5A32));
      ink(Path()
        ..moveTo(-2.2, 0)
        ..lineTo(2.2, 0)
        ..lineTo(2.4, 62)
        ..lineTo(-1.8, 62)
        ..close(), w: 1.8, seed: 10);
      c.save();
      c.translate(0, -10);
      c.rotate(-0.72);
      c.drawPath(
          Path()
            ..moveTo(-2, -2)
            ..lineTo(22, -5)
            ..lineTo(23, 2)
            ..lineTo(-1, 3)
            ..close(),
          Paint()..color = const Color(0xFFA0A6B2));
      ink(Path()
        ..moveTo(-2, -2)
        ..lineTo(22, -5)
        ..lineTo(23, 2)
        ..lineTo(-1, 3)
        ..close(), w: 1.8, seed: 11);
      c.restore();
      c.restore();
    }
  }

  // neck and head
  c.drawRect(Rect.fromLTWH(-4.5, -82 + b, 9, 9), Paint()..color = _shade(skin, 0.12));
  final headC = Offset(0, -92 + b);
  final headP = Path()..addOval(Rect.fromCenter(center: headC, width: 24, height: 26));
  c.drawPath(headP.shift(const Offset(-0.9, -0.7)), Paint()..color = skin);
  c.save();
  c.clipPath(Path()..addOval(Rect.fromCenter(center: headC, width: 24, height: 26)));
  c.drawRect(Rect.fromLTWH(0, -110, 20, 40), Paint()..color = const Color(0x227E93AE));
  for (final g in _wgrain) {
    c.drawCircle(g + Offset(0, b), 0.8, Paint()..color = const Color(0x14231A12));
  }
  c.restore();
  ink(Path()..addOval(Rect.fromCenter(center: headC, width: 24, height: 26)), w: 2.4, seed: 12);
  for (final ex in [-4.6, 4.6]) {
    c.drawOval(Rect.fromCenter(center: Offset(ex, -92.6 + b), width: 6.2, height: 7.2),
        Paint()..color = const Color(0xFFFDF7EA));
    c.drawCircle(Offset(ex + 0.9, -92.6 + b), 2.2, Paint()..color = inkC);
  }
  ink(Path()
    ..moveTo(-7.2, -98.4 + b)
    ..lineTo(-1.8, -98.0 + b)
    ..moveTo(1.8, -98.0 + b)
    ..lineTo(7.2, -98.4 + b), w: 1.6, seed: 13);
  c.drawPath(
      Path()
        ..moveTo(2.2, -92 + b)
        ..lineTo(4.6, -87.6 + b)
        ..lineTo(1.4, -87.4 + b)
        ..close(),
      Paint()..color = _shade(skin, 0.22));
  c.drawPath(
      Path()
        ..moveTo(-7.0, -85.4 + b)
        ..quadraticBezierTo(0, -82.2 + b, 7.0, -85.4 + b)
        ..quadraticBezierTo(0, -88.2 + b, -7.0, -85.4 + b)
        ..close(),
      Paint()..color = const Color(0xFF2A1B12));
  ink(Path()
    ..moveTo(-2.6, -81.8 + b)
    ..quadraticBezierTo(0, -80.2 + b, 2.6, -81.8 + b), w: 1.4, seed: 14);

  // turban
  for (var i = 0; i < 3; i++) {
    final dy = -101.0 - i * 4.0 + b;
    final wdt = 39.0 - i * 4.0;
    final band = Path()..addOval(Rect.fromCenter(center: Offset(0, dy), width: wdt, height: 11.5));
    c.drawPath(band.shift(const Offset(-0.8, -0.6)),
        Paint()..color = i.isEven ? robe : _shade(robe, 0.14));
    ink(band, w: 2.0, seed: 15.0 + i);
  }
  c.drawCircle(Offset(15, -104 + b), 4.4, Paint()..color = sashC);
  ink(Path()..addOval(Rect.fromCenter(center: Offset(15, -104 + b), width: 8.8, height: 8.8)),
      w: 1.8, seed: 19);
}

// --------------------------------------------------------------- the ending
// The end of the story: the sun going down over the last of the desert, جعيدي
// walking off toward it, and what the run added up to. Drawn like the rest of
// the game, so it is sharp at any size and costs nothing to load.
class _EndingScene extends StatefulWidget {
  const _EndingScene(
      {required this.onRestart, required this.onSelect, required this.onHome});
  final VoidCallback onRestart;
  final VoidCallback onSelect;
  final VoidCallback onHome;
  @override
  State<_EndingScene> createState() => _EndingSceneState();
}

class _EndingSceneState extends State<_EndingScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 9))
        ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _stat(String label, String value) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value,
              style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFFFF3D2))),
          Text(label,
              style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: Color(0xCCFFE7A8))),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final lands = [
      Save.doneMask,
      Save.done2Mask,
      Save.done3Mask,
      Save.done4Mask,
      Save.done5Mask
    ].where((m) => m & 7 == 7).length;
    var owned = 0;
    for (var i = 0; i < cast.length; i++) {
      if (Save.ownedMask & (1 << i) != 0) owned++;
    }
    return Positioned.fill(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: AnimatedBuilder(
          animation: _c,
          builder: (ctx, _) => Stack(
            children: [
              Positioned.fill(
                  child: CustomPaint(painter: _EndingPainter(t: _c.value))),
              Positioned.fill(
                child: SafeArea(
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      const Text('خلصت الحكاية',
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 34,
                              height: 1.35,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFFF3D2),
                              shadows: [
                                Shadow(
                                    color: Color(0xAA2A1A0C),
                                    offset: Offset(0, 3),
                                    blurRadius: 10),
                              ])),
                      const Text('جعيدي وصل لآخر الحد',
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFFE7A8),
                              shadows: [
                                Shadow(
                                    color: Color(0xAA2A1A0C),
                                    offset: Offset(0, 2),
                                    blurRadius: 6),
                              ])),
                      const Spacer(),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 24),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xB3120E0A),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0x44FFE7A8)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _stat('قش', '${Save.straw}'),
                            const SizedBox(width: 26),
                            _stat('أراضي', '$lands'),
                            const SizedBox(width: 26),
                            _stat('شخصيات', '$owned'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Row(
                          children: [
                            Expanded(
                              child: geidiButton('العب من الأول',
                                  primary: true, onTap: widget.onRestart),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: geidiButton('المراحل', onTap: widget.onSelect),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                                width: 92,
                                child: geidiButton('الرئيسية',
                                    onTap: widget.onHome)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EndingPainter extends CustomPainter {
  _EndingPainter({required this.t});
  final double t;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    final horizon = h * 0.70;
    // the sun going down: the sky runs from dusk violet to a low amber
    c.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
              Offset(0, 0), Offset(0, horizon), const [
            Color(0xFF2A2238),
            Color(0xFF7E4436),
            Color(0xFFE7A45E),
          ], const [
            0.0,
            0.55,
            1.0,
          ]));
    final sun = Offset(w * 0.74, horizon - h * 0.03);
    c.drawCircle(sun, h * 0.17, Paint()..color = const Color(0x22FFD08A));
    c.drawCircle(sun, h * 0.115, Paint()..color = const Color(0xFFFFD98F));

    // the far dune line, then the near one, then the sand he walks on
    final far = Path()
      ..moveTo(0, horizon)
      ..quadraticBezierTo(w * 0.26, horizon - h * 0.13, w * 0.56, horizon)
      ..quadraticBezierTo(w * 0.82, horizon - h * 0.07, w, horizon - h * 0.02)
      ..lineTo(w, horizon + 4)
      ..lineTo(0, horizon + 4)
      ..close();
    c.drawPath(far, Paint()..color = const Color(0xFF9A5E36));
    final near = Path()
      ..moveTo(0, horizon)
      ..quadraticBezierTo(w * 0.32, horizon - h * 0.05, w * 0.62, horizon)
      ..quadraticBezierTo(w * 0.86, horizon + h * 0.02, w, horizon)
      ..lineTo(w, horizon + 6)
      ..lineTo(0, horizon + 6)
      ..close();
    c.drawPath(near, Paint()..color = const Color(0xFF6E4126));
    c.drawRect(Rect.fromLTWH(0, horizon, w, h - horizon),
        Paint()..color = const Color(0xFF7A4B2A));

    // three palms in silhouette, the way they look against a sunset
    void palm(double x, double height, double sc) {
      final base = Offset(x, horizon + 2);
      final top = Offset(x + 10 * sc, base.dy - height);
      c.drawPath(
          Path()
            ..moveTo(base.dx - 5 * sc, base.dy)
            ..quadraticBezierTo(base.dx + 2 * sc, base.dy - height * 0.55,
                top.dx - 4 * sc, top.dy)
            ..lineTo(top.dx + 4 * sc, top.dy)
            ..quadraticBezierTo(base.dx + 8 * sc, base.dy - height * 0.55,
                base.dx + 5 * sc, base.dy)
            ..close(),
          Paint()..color = const Color(0xFF3A2415));
      for (var i = 0; i < 6; i++) {
        final a = -2.7 + i * 0.55;
        final tip = Offset(top.dx + math.cos(a) * 44 * sc,
            top.dy + math.sin(a) * 20 * sc + 10 * sc);
        c.drawPath(
            Path()
              ..moveTo(top.dx, top.dy)
              ..quadraticBezierTo((top.dx + tip.dx) / 2, tip.dy - 8 * sc,
                  tip.dx, tip.dy)
              ..quadraticBezierTo((top.dx + tip.dx) / 2, tip.dy + 2 * sc,
                  top.dx, top.dy)
              ..close(),
            Paint()..color = const Color(0xFF3A2415));
      }
    }

    palm(w * 0.06, h * 0.24, 0.9);
    palm(w * 0.93, h * 0.28, 1.0);
    palm(w * 0.30, h * 0.17, 0.65);

    // جعيدي, walking off toward the sun
    drawHeroStyle(
      c,
      me: cast[Save.charIndex],
      at: Offset(w * (0.14 + 0.28 * t), horizon + h * 0.03),
      t: t * 9,
      vx: 60,
      onGround: true,
      facingRight: true,
      style: 3,
      scale: (h / 430).clamp(0.75, 2.0),
    );
  }

  @override
  bool shouldRepaint(_EndingPainter old) => old.t != t;
}
