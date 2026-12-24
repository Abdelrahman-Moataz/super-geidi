import 'dart:io';

File? _f;

/// Reads the previous run's log, notes whether it died, and starts a fresh one.
(List<String>, bool) bootInit() {
  var prev = <String>[];
  var crashed = false;
  try {
    _f = File('${Directory.systemTemp.path}/geidi-boot.txt');
    if (_f!.existsSync()) {
      final all = _f!.readAsStringSync().trim();
      final lines = all.isEmpty ? <String>[] : all.split('\n');
      prev = lines.length > 12 ? lines.sublist(lines.length - 12) : lines;
      // "first frame" is the last line a healthy run writes, so its absence
      // means the run before this one never got that far
      crashed = prev.isNotEmpty && !prev.any((l) => l.contains('first frame'));
      _f!.writeAsStringSync('', flush: true);
    }
  } catch (_) {}
  return (prev, crashed);
}

void bootLine(String s) {
  try {
    final t = DateTime.now().toIso8601String();
    _f?.writeAsStringSync('${t.substring(11, 19)} $s\n',
        mode: FileMode.append, flush: true);
  } catch (_) {}
}
