Voice line slots for Super Geidi. Drop one file per slot with these exact names
(Godot imports .wav only; anything else gets converted to 44.1 kHz mono WAV first):

  voice_jump.wav    a short shout on jumping        e.g. "هوب!" / "نبوت!"
  voice_attack.wav  a shout on the hoe swing        e.g. "خد!" / "هاتها!"
  voice_straw.wav   on picking up straw             e.g. "قش!" / "يا سلام"
  voice_win.wav     on clearing the level           e.g. "تمام يا معلم!"
  voice_hurt.wav    on taking a hit (optional)      e.g. "آه!"

Per-slot gain lives in VOICE_GAIN in scripts/main2d.gd.
If a slot has no file, the synthesised sound plays alone.
