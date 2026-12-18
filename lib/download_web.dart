import 'dart:js_interop';

@JS('open')
external void _open(String url, String target);

/// Opens the Android download in a new tab. The fixed asset URL is what every
/// build replaces in place, so this link never goes stale.
void openApk() {
  const url = 'https://github.com/Abdelrahman-Moataz/super-geidi/releases/'
      'download/latest-apk/supergeidi.apk';
  try {
    // same tab: the browser starts the download and keeps the game on screen,
    // where a new tab would open blank and sit there
    _open(url, '_self');
  } catch (_) {}
}
