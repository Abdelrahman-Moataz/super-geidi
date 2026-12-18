import 'dart:js_interop';

@JS('open')
external void _open(String url, String target);

/// Opens the Android download in a new tab. The fixed asset URL is what every
/// build replaces in place, so this link never goes stale.
void openApk() {
  const url = 'https://github.com/Abdelrahman-Moataz/super-geidi/releases/'
      'download/latest-apk/supergeidi.apk';
  try {
    _open(url, '_blank');
  } catch (_) {}
}
