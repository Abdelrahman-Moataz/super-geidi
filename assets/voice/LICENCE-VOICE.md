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
