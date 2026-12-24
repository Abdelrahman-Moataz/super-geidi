// A line on disk at every startup milestone, and the previous run's lines read
// back on the next start. A phone that closes on launch leaves no message
// anywhere; this leaves one in the app's own cache directory.
import 'bootlog_stub.dart' if (dart.library.io) 'bootlog_io.dart' as impl;

/// The last lines the previous run wrote, empty on a first run.
List<String> bootPrev = [];

/// True when the previous run never reached its first frame.
bool bootCrashed = false;

void bootInit() {
  try {
    final r = impl.bootInit();
    bootPrev = r.$1;
    bootCrashed = r.$2;
  } catch (_) {}
}

void bootLine(String s) {
  try {
    impl.bootLine(s);
  } catch (_) {}
}
