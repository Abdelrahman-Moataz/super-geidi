# Super Geidi - working state

## Decision log
- 14:06 user asked for سوبر جعيدي (Mario-like, Saidi farmer, farm insects, levels, shop). Flutter+Flame was assumed, then 3D (Godot), then 14:20 he reversed to 2D ("خليه 2D حاسه كده حلو بس مش زى الى ف دماغى").
- Engine: Godot 4.8 (2D). Reasons: toolchain already proven here, 2D feature set (tilemaps, animation, physics), one project exports APK + web.
- Art brief from him: bright colours, hero small on screen, visibly Saidi.
- 3D prototype kept at ~/projects/supergeidi (fallback, do not delete).

## Environment (installed in this workspace box, not in the image)
- Godot 4.8: ~/sdk/godot/Godot_v4.8-stable_linux.x86_64
- Export templates: ~/.local/share/godot/export_templates/4.8.stable/
- JDK 17: ~/sdk/jdk   Android SDK: ~/sdk/android-sdk (build-tools 36.1.0, platforms 35+36, platform-tools)
- Debug keystore: ~/sdk/debug.keystore (androiddebugkey / android)
- Editor settings: ~/.config/godot/editor_settings-4.8.tres (android sdk path, keystore, java path)

Rebuild from scratch if the box is reset:
  curl -sSLo ~/dl/flutter.tar.xz https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.3-stable.tar.xz  (not needed for Godot)
  Godot:   https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
  Templates: https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz  -> unzip, move templates/ to ~/.local/share/godot/export_templates/4.8.stable/
  JDK17:   https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse
  cmdline-tools: https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
  sdkmanager --sdk_root=$ANDROID_HOME "platform-tools" "build-tools;36.1.0" "platforms;android-36"

## Build commands
  export ANDROID_HOME=~/sdk/android-sdk JAVA_HOME=~/sdk/jdk
  ~/sdk/godot/Godot_v4.8-stable_linux.x86_64 --headless --path . --import
  ~/sdk/godot/Godot_v4.8-stable_linux.x86_64 --headless --path . --export-release "Android" build/supergeidi2d.apk
  ~/sdk/godot/Godot_v4.8-stable_linux.x86_64 --headless --path . --export-release "Web" build/web/index.html
  APK ~26.2 MB arm64 only, com.lookershub.supergeidi, minSdk 24, targetSdk 36. Web 32 MB (engine wasm dominates).

## Captures (headless-friendly)
  Xvfb :99 -screen 0 1280x720x24 &
  DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 SG_AUTOPLAY=1 SG_CAPTURE=1 ~/sdk/godot/Godot_v4.8-stable_linux.x86_64 --path . --windowed --fixed-fps 30
  frames land in /tmp/frames/fNNNN.png; assemble with /opt/instinct/media/bin/ffmpeg -framerate 30 -i f%04d.png -pix_fmt yuv420p out.mp4
  Web check: python3 -m http.server in build/web + ~/pw/shot.js (puppeteer-core driving /usr/bin/google-chrome with --enable-unsafe-swiftshader).

## Code map (2D project)
  scripts/main2d.gd  level build, camera, combat resolution, coins, checkpoint, win card, capture/autoplay hooks
  scripts/hero2d.gd  CharacterBody2D, movement, jump buffer/coyote, hoe swing, hurt/invuln, vector-art body
  scripts/insect2d.gd ant / hopper / bee / beetle behaviours, hp, death squash
  scripts/hud.gd     hearts, قش counter, shop button, touch buttons, win/lose card (Arabic, Cairo font)
  scripts/shop.gd    6 characters, buy/equip with قش, no real money
  scripts/data.gd    character stats; scripts/save.gd user://save.cfg; scripts/shapes.gd outlined vector primitives
  assets/fonts/Cairo.ttf (OFL, Google Fonts)

## Open
- Delivery route blocked: APK 26 MB vs 20 MB chat cap, no GitHub/Vercel credentials in this environment.
- Waiting on his verdict on framing/palette (frame sent 14:23).
- Next art pass: real animation (walk/jump/swing, insect idle/death), textured tiles instead of flat bands, sky band too tall, shadows under characters.


## Pass 4 (14:36-14:52): home screen, voice slots, 100 levels, land palettes, canal fix
- Home screen (scripts/home.gd): title, straw pill (right-anchored), العب, الشخصيات والمحل, equipped line, current level line.
- Voice hook: scripts/main2d.gd `voice` dict + VOICE_GAIN + VOICE_COOLDOWN, slots voice_jump/attack/straw/stomp/win/hurt/milestone, layered over the synth sfx, falls back to synth alone when a slot file is missing. User's own recordings were deleted on his request; Egyptian TTS clips (ar-EG-ShakirNeural) were generated for preview but are NOT in the project because the Edge TTS route is not licensed for shipping.
- Levels are data now: scripts/lands.gd (5 lands x 20 levels, palette + props + hills_style) and scripts/levels.gd (seeded layout per level, reward formula). 100 levels total, no hand-authored scenes.
- Land identity: each land has its own sky/hill/soil/grass/water colours AND its own horizon shape (round hills / reed banks / mounds / tree line / dunes).
- Canal: gap cut with banks, water to just below the surface, reeds. Verified with SG_PROBE=1 that the hero cannot stand on water (falls through, loses a heart, respawns at checkpoint).
- Debug env vars: SG_LEVEL=<index> force level, SG_AUTOPLAY=1 auto-run, SG_CAPTURE=1 save frames to /tmp/frames, SG_PROBE=1 log position over water.
- Tool scripts: tool/print_levels.gd (level stats + reward bands), tool/chk.gd (water ranges, checkpoint, segments).
- Reward formula: 40+10*land base + straw collected + 10*stars. Bands per land 59-100, 70-106, 83-124, 94-136, 108-162. Prices 250/500/750/1000/1300 reachable at levels 4/8/11/15/19.

## Build snapshot (17 Dec, 14:54)
- APK: build/supergeidi2d.apk, 26,437,936 bytes (26.4 MB), 12 voice entries in assets/voice/.
- Web: build/web/, 32 MB, index.html + index.pck.
- Lands: 5 x 20 levels. حقل / ترعة / جرن / نخل / حد صحراوي.
  Palm land sky was lightened from dark green to teal this pass (read as a filter before).
- Voice: six ar-EG-ShakirNeural clips wired to VOICE_FILES in scripts/main2d.gd.
  Licence position in assets/voice/LICENCE-VOICE.md. Not shippable as-is; replace before any store release.
- Delivery: APK exceeds the 20 MB chat attachment cap; host/token still needed.
