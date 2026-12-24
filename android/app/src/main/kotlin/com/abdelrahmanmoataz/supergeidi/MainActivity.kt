package com.abdelrahmanmoataz.supergeidi

import io.flutter.embedding.android.FlutterActivity

// The class has to live in the package the namespace names: the manifest asks
// for .MainActivity, Android resolves that against com.abdelrahmanmoataz.supergeidi,
// and a file left in com.example.supergeidi_flame made the launcher activity
// missing from the APK, so the process died before Dart ran.
class MainActivity : FlutterActivity()
