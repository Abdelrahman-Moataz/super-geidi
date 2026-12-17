# Sound effects: sources and licences

All seven files below come from SpritePilot's free sound-effect library, which states
at the source that every sound is released under CC0 1.0 (public domain dedication):
no attribution required, commercial use allowed.

- Library page: https://spritepilot.com/free-game-assets/sound-effects
  ("150 sounds in 10 groups, WAV, OGG and MP3, CC0." / "Every sound is released under CC0 1.0")
- Terms page: https://spritepilot.com/terms
  ("the sound effects ... are released under CC0 1.0")
- Licence deed: https://creativecommons.org/publicdomain/zero/1.0/

Nothing here needed interpretation: CC0 1.0 is a public-domain dedication, so there is
no attribution duty, no share-alike and no non-commercial clause to honour.

| File in the game | Original | Source URL | Licence | Length |
|---|---|---|---|---|
| cc0-jump.wav | movement/jump.mp3 | https://spritepilot.com/free-assets/sound-effects/movement/jump.mp3 | CC0 1.0 | 0.79 s |
| cc0-straw.wav | pickups/coin-bell.mp3 | https://spritepilot.com/free-assets/sound-effects/pickups/coin-bell.mp3 | CC0 1.0 | 1.00 s |
| cc0-hoe.wav | combat/axe-hit.mp3 | https://spritepilot.com/free-assets/sound-effects/combat/axe-hit.mp3 | CC0 1.0 | 0.30 s |
| cc0-stomp.wav | combat/punch.mp3 | https://spritepilot.com/free-assets/sound-effects/combat/punch.mp3 | CC0 1.0 | 0.23 s |
| cc0-hurt.wav | interface/error.mp3 | https://spritepilot.com/free-assets/sound-effects/interface/error.mp3 | CC0 1.0 | 0.85 s |
| cc0-win.wav | moments/level-complete.mp3 | https://spritepilot.com/free-assets/sound-effects/moments/level-complete.mp3 | CC0 1.0 | 2.19 s |
| cc0-checkpoint.wav | moments/checkpoint.mp3 | https://spritepilot.com/free-assets/sound-effects/moments/checkpoint.mp3 | CC0 1.0 | 2.00 s |

## Processing applied

Each file was downloaded as MP3 from the source URL above, then: silence trimmed from
both ends, capped at 2.2 s, converted to mono 48 kHz PCM WAV, and gain-matched so every
file sits at the same average level (-18 dB mean), with peaks left below -1 dB so nothing
clips. No EQ, no compression, no pitch work: what he hears is the library recording with
its level set to sit with the rest of the set.

cc0-checkpoint.wav is quieter in average level (-29.8 dB) because its opening transient
is loud; it is a spare for the checkpoint cue and is not wired into the game.

## Current state in the build

The game still plays the synthesised set in `assets/sfx/` (jump, hoe, straw, stomp, hurt,
win). These CC0 files are staged here and swap in on his word, keeping the same six
filenames so nothing else in the code changes.
