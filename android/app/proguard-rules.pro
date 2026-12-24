# R8 cannot see the calls that arrive from Kotlin and from native code, so it
# renames classes that are only reached that way and the release build dies at
# startup while debug works. The plugin that does this to us is
# shared_preferences_android, whose storage goes through DataStore and protobuf
# over JNI, so everything on that path is kept by name. These rules stay even
# after the plugin ships its own: one plugin's packaging is not a promise.

-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class androidx.datastore.** { *; }
-keep class androidx.datastore.preferences.** { *; }
-keep class androidx.datastore.core.** { *; }
-keep class com.google.protobuf.** { *; }
-keepclassmembers class * extends androidx.datastore.core.Serializer { *; }

# the plugins the game itself uses, kept for the same reason
-keep class io.flutter.plugins.audioplayers.** { *; }
-keep class xyz.luan.audioplayers.** { *; }
-keep class io.flutter.plugins.urllauncher.** { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-keep class io.flutter.plugin.** { *; }

# WorkManager and Room, if anything ever pulls them in: the same stripping
# family of crashes on newer Android
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
