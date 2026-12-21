# Where سوبر جعيدي stands

_Written 2026-12-21. If you are picking this up cold, read this first, then `README.md`._

## The two addresses
- Game (web): https://abdelrahman-moataz.github.io/super-geidi/
- Android APK: https://github.com/Abdelrahman-Moataz/super-geidi/releases/download/latest-apk/supergeidi.apk

Both are fixed links that always serve the newest build. Never post a different link.

## Branches
- `flame` — the game (Flutter + Flame). All game work goes here.
- `gh-pages` — the built web bundle.
- `main` — the old Godot tree, plus `.github/workflows/apk-release.yml`, which builds the APK from `flame`.

## What is built
Five lands, three hand-built levels each (`buildLevel`, one layout function per land):

1. الحقل — canals to jump, crates, ground bugs. Open from the start.
2. الترعة — five canals, hoppers, platforms over water. Opens when الحقل's three are done.
3. الجرن — yard layouts; straw fires that smoke before they burn. Opens when الترعة is done.
4. النخل — date clusters drop from the palms. Opens when الجرن is done.
5. الحد الصحراوي — soft sand that sinks him while he stands still, a pit, its own palette. Opens when النخل is done.

Progress: one SharedPreferences key per land (`sg.done` … `sg.done5`), one bit per finished level; `canalOpen` / `granOpen` / `nakhlOpen` / `sahraOpen` chain them. Characters: ten, bought with straw in الدكان, stored as a bitmask in `sg.owned`. Six spoken lines (free-tier TTS, credited in `CREDITS.md`). Pause panel, level select, rotate screen, and a web front door with one Android download button.

Tests: 28 files, 59 passing (`flutter test`). `flutter analyze`: 0 errors, 16 warnings (dead code and unused locals/elements), 80 infos (mostly `avoid_print` in tests).

## What is not built
- No ending. Finishing level 3 of a land loops back to level 1 of the same land (`nextLevel` uses `(i+1) % 3`); finishing الصحراوي marks it done and nothing else happens. There is no "you finished the game" screen.
- No sixth land.
- Progress does not survive a reinstall: it lives only in SharedPreferences. A new signing key, or clearing app data, costs him everything.
- One music track (`desert_mystic.ogg`) for all five lands.
- No way to review owned characters except scrolling the shop list.
- 16 analyzer warnings left in.

## Next, in order
1. An ending: a real "خلصت الأراضي" screen after the last level of الصحراوي, with the run's totals and a way back to المراحل. Today the game just loops.
2. Progress that survives a reinstall (export/import code, or a backup). This is the one that would cost him real play time.
3. A sixth land, if he wants the game to grow.
4. A music track per land.
5. Clear the analyzer warnings.

## Building
- Web: `flutter build web --release`, then rewrite `<base href="/">` to `/super-geidi/`, hash-rename the entry to `main-<sha1:8>.dart.js`, sed it into `flutter_bootstrap.js` / `flutter.js` / `flutter_service_worker.js`, set `flutter_bootstrap.js?v=<sha>`, copy into the `gh-pages` clone, and delete the stale `main-*.dart.js`.
- APK: Actions → "APK for the fixed download link" → Run workflow. It checks out `flame`, signs with the repo secrets, prints the signing certificate in the log, and replaces the asset on `latest-apk`.
- The release keystore is NOT in this repo. The real one has SHA-256 `bb41c7f3caa06396f67ef27b7b93993b945cdd468946a47d2c23fa2fd9537f13`. If a build's log shows any other fingerprint, do not put it on the link.
