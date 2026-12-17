import 'dart:js_interop';

@JS('navigator.vibrate')
external JSBoolean? _vibrate(JSNumber ms);

/// Short phone vibration. Silently does nothing where the browser has no
/// Vibration API (iOS Safari) or the call is refused.
void buzz(int ms) {
  try {
    _vibrate(ms.toJS);
  } catch (_) {}
}
