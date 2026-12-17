
## Pass 3 (14:28-14:33): realistic farm + audio
- Environment: gradient sky (40 interpolated bands), date palms, sugar-cane patches, reed fence (حشيش), mudbrick house with pigeon tower, haystacks, wheat/corn rows, textured soil (furrows, clods, stones), grass edge with blades, parallax foreground grass band (CanvasLayer offset = -cam.x * 0.14).
- Camera bug found and fixed: Camera2D limit_top/limit_bottom were tighter than the view height, so the camera was clamped to y=280 and the farm sat in a thin band. Limits now -900..1400.
- Audio: six sounds synthesised from scratch in numpy (assets/sfx/*.wav): jump (mizmar-like reed sweep), hoe (wood thwack + dirt), straw (two plucks), stomp, hurt, win (hijaz phrase D-F#-A). No samples, no third-party library -> no licence, no attribution, no watermark.
- Audio wired: hero.jumped -> jump, hero.attacked -> hoe, coin -> straw, stomp -> stomp, hurt -> hurt, win -> win.
- Captures have no audio (dummy audio driver in this box); /downloads/sfx-demo.wav is a montage of the six files for listening.
