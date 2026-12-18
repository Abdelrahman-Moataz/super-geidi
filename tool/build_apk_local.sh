#!/usr/bin/env bash
# The repo's android/gradle.properties sets a 4 GB heap for the CI runner. This
# box has 2 GB, and Gradle dies with "daemon disappeared" at 4 GB, so a local
# build borrows the file for the duration of the build and gives it back.
set -euo pipefail
cd "$(dirname "$0")/.."
cp android/gradle.properties /tmp/gradle.properties.keep
trap 'cp /tmp/gradle.properties.keep android/gradle.properties' EXIT
sed -i 's|^org.gradle.jvmargs=.*|org.gradle.jvmargs=-Xmx384m -XX:MaxMetaspaceSize=384m|' android/gradle.properties
flutter build apk --release "$@"
