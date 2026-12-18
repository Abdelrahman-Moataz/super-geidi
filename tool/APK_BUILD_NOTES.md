# Building the release APK on a small box

The box that builds this has 2 GB of RAM and a hard cap of about two minutes per
shell call. A killed call takes the whole build with it, so the only thing that
matters is whether the Dart release compile is already cached.

## The command

    source ~/env.sh          # JAVA_HOME=~/sdk/jdk, ANDROID_HOME=~/sdk/android-sdk
    bash tool/build_apk_local.sh

The script swaps in a 384 MB Gradle heap (4 GB dies here with "daemon
disappeared"), turns R8 off for the local build only, and puts the file back.
Output lands at `build/app/outputs/flutter-apk/app-release.apk`.

## What actually worked

A build whose version and Dart sources are unchanged from the last successful
compile: three or four consecutive calls of about 105 s each finish it, because
the AOT snapshots under `build/app/intermediates/flutter/release/*/app.so` are
reused and only packaging is left.

## What does not work

A cold compile. Bumping `version:` in `pubspec.yaml` invalidates the AOT
snapshots, and one uninterrupted six to eight minute window is needed to make
new ones. Five attempts of about 110 s each, including two with
`--target-platform android-arm64`, were all cut off inside
`Running Gradle task 'assembleRelease'` with the old 00:01 `app.so` files still
on disk - there was no partial progress to resume from.

If a cold build is needed, it has to happen somewhere with a longer call window
(CI, or any machine that will let one command run to completion). On this box,
build the version that is already warm first, and bump the version afterwards
only when a full window is available.
