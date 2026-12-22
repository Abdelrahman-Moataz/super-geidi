# Where سوبر جعيدي stands

_Written 2026-12-22. If you are picking this up cold, read this first, then `README.md`._

## The two addresses
- Game (web): https://abdelrahman-moataz.github.io/super-geidi/
- Android APK: https://github.com/Abdelrahman-Moataz/super-geidi/releases/download/latest-apk/supergeidi.apk

Both are fixed links that always serve the newest build. Never post a different link.

## Branches
- `flame` — the game (Flutter + Flame). All game work goes here.
- `gh-pages` — the built web bundle.
- `main` — the old Godot tree, plus `.github/workflows/apk-release.yml`, which builds the APK from `flame`.

## What is built
Five lands, twenty levels each, a hundred in all (`landNames` has five, `fieldLevelCount` is 20). The first three levels of a land are hand-built (`buildLevel`, one layout function per land); levels 4 to 20 come from `_generatedLayout`, a seeded generator, so level 12 is the same level every time, on the phone and on the web.

1. الحقل — canals to jump, crates, ground bugs. Open from the start. Ends with a horned beetle.
2. الترعة — five canals, platforms over water. Opens when الحقل's twenty are done. Ends with النداهة.
3. الجرن — yard layouts; straw fires that smoke before they burn. Opens when الترعة is done. Its own insects and its own boss are still to come.
4. النخل — date clusters drop from the palms. Opens when الجرن is done. Its own insects and boss are still to come.
5. الحد الصحراوي — soft sand that sinks him while he stands still, a pit, its own palette. Opens when النخل is done. Its own insects and boss are still to come.

Insects are drawn per land. الحقل has a scarab, a grasshopper and a bee; الترعة has a water spider, a frog and a dragonfly. The other three lands still draw the shared set until their art is chosen.

Progress: one SharedPreferences key per land (`sg.done` … `sg.done5`), twenty bits each; `canalOpen` / `granOpen` / `nakhlOpen` / `sahraOpen` chain them. Finishing a level carries on to the next level of the land, and finishing a land's twentieth level opens the first level of the next land. Characters: ten, bought with straw in الدكان, stored as a bitmask in `sg.owned`. Six spoken lines (free-tier TTS, credited in `CREDITS.md`), CC0 sound effects, one music track. Pause panel, level select (two rows of ten per land), rotate screen, and a web front door with one Android download button. A save code can be copied and restored (`?restore=`).

The ending: finishing level 100 shows «خلصت الحكاية» with the run's totals and a way back to المراحل.

Tests: 44 files, 109 passing (`flutter test`). `flutter analyze`: 0 errors, 12 warnings, 94 infos (23 of the 106 issues are outside `test/`; most of the rest are `avoid_print` in tests).

## What is not built
- Three of the five bosses. الجرن، النخل and الصحراوي still end on an ordinary level with a flag. The art for each is being chosen with him, one boss at a time.
- The last three lands' own insects: they still draw the shared set.
- One music track (`desert_mystic.ogg`) for all five lands.
- Progress does not survive a reinstall on its own: it lives in SharedPreferences. The save code is the way across.
- No sixth land.
- 12 analyzer warnings left.

## Next, in order
1. The three remaining enemy sets (الجرن، النخل، الصحراوي), to be sent together once he has picked for الحقل and الترعة.
2. The three remaining bosses, الجرن first: two or three forms, his pick, then the fight.
3. Bump to 1.0.41, build web and APK, update the fixed link.
4. A music track per land.
5. Clear the analyzer warnings.

## Building
- Web: `flutter build web --release`, then rewrite `<base href="/">` to `/super-geidi/`, hash-rename the entry to `main-<sha1:8>.dart.js`, sed it into `flutter_bootstrap.js` / `flutter.js` / `flutter_service_worker.js`, set `flutter_bootstrap.js?v=<sha>`, copy into the `gh-pages` clone, and delete the stale `main-*.dart.js`.
- APK: Actions → "APK for the fixed download link" → Run workflow. It checks out `flame`, signs with the repo secrets, prints the signing certificate in the log, and replaces the asset on `latest-apk`.
- The release keystore is NOT in this repo. The real one has SHA-256 `bb41c7f3caa06396f67ef27b7b93993b945cdd468946a47d2c23fa2fd9537f13`. If a build's log shows any other fingerprint, do not put it on the link.
