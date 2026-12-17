# Voice clips: licence position (read before any public release)

These six files are Microsoft's Egyptian Arabic neural voice (ar-EG-ShakirNeural),
obtained through the consumer Edge read-aloud endpoint. They are NOT licensed for
redistribution inside a published game. They are used here at the owner's explicit
instruction, for a private build he plays himself.

Before any store release, App Store / Play Store upload, itch.io page, or public web
link, replace every file below with a licensed or recorded set:

  voice_jump.wav       نبوت           (jump)
  voice_straw.wav      يلا            (straw pickup)
  voice_stomp.wav      هوب            (stomp)
  voice_attack.wav     يلا نضرب       (hoe swing)
  voice_win.wav        عدينا          (level clear)
  voice_milestone.wav  جمعنا قش كتير  (straw milestone)

How to replace them: drop new files with the same six names into this folder.
The game picks up whatever exists at these paths; a missing file falls back to the
synthesised sound alone. Slot mapping, per-slot gain and per-slot cooldown are the
three dictionaries at the top of scripts/main2d.gd (VOICE_FILES, VOICE_GAIN,
VOICE_COOLDOWN).

Clean routes for a shippable set, in order of cost:
  1. Azure Speech, own account, same ar-EG-ShakirNeural voice: commercial use
     covered by Microsoft's product terms, ~$16 per million characters (six lines
     are a few dozen characters, inside the free monthly allowance).
  2. A recording by an Upper Egyptian voice actor: the only route to a Saidi accent,
     roughly $15-$40 for a small set on the freelance market, and it is his outright.

The synthesised instrument sounds in assets/sfx/ are original works made here for
this project and carry no third-party rights.

## Voice character (his pick, 17 Dec)

All six clips ship in the "deeper and slower" take he chose: pitch down 2 semitones by
resampling with the duration restored (so the formants move with the voice instead of
smearing), then 7% slower, then loudness-matched so every line sits at the same average
level (-16 dB mean, peaks under -1.5 dB). The same chain was applied to all six so the
character does not change between lines. No compression or distortion was added.

The untouched renders of the same six lines are kept in `source/` for reference; the
files the game loads are the processed ones with the original names.

## Publishing decision (17 Dec 2026)

He was told, in these terms, that these six clips are not licensed for redistribution
inside a published game and that a public repository with a public release asset
publishes them. He answered "ارفع بيه" (publish it with them) and chose to ship the
build with the Egyptian voice clips included. The decision is his, taken with the
position above in front of him, and it is recorded here so the record is honest.

If the build is ever taken to a store, or published more widely than this repository,
replace the six files with a licensed or recorded set first (see the two routes above).
