#!/usr/bin/env python3
"""The game's icon: the same figure and the same field, drawn bolder.

One master at 1024, then every size the web and Android ask for. Run from the
repo root:  python3 tool/make_icon.py

Android needs three things and this writes all of them:
  - the legacy square and round icons for every density
  - an adaptive icon: a background layer and a foreground layer, where the
    figure sits inside the central 72dp of the 108dp canvas so no launcher
    shape can clip it
The web needs the maskable pair, which keeps the same 66% safe zone.
"""

import os
from PIL import Image, ImageDraw

S = 1024  # master size

SKY_TOP = (58, 138, 214)
SKY_BOT = (140, 196, 246)
SUN = (255, 233, 168)
SUN_GLOW = (255, 246, 210)
HILL = (109, 190, 90)
HILL_DARK = (78, 143, 60)
GROUND = (150, 106, 58)
GROUND_DARK = (110, 76, 40)
ROBE = (252, 248, 238)
ROBE_SHADE = (226, 216, 198)
SKIN = (181, 113, 63)
SKIN_DARK = (140, 84, 44)
INK = (42, 26, 16)
RED = (200, 48, 48)
HOE = (138, 95, 57)
BLADE = (201, 206, 214)
BLADE_EDGE = (120, 126, 136)

INK_W = 26  # the outline every shape wears, so it survives 96 px


def rounded_bg(d):
    """sky, sun and the hill: the field, with no figure on it"""
    d.rectangle([0, 0, S, S], fill=SKY_TOP)
    for i in range(0, S, 4):
        k = i / S
        col = tuple(int(SKY_TOP[c] + (SKY_BOT[c] - SKY_TOP[c]) * k) for c in range(3))
        d.rectangle([0, i, S, i + 4], fill=col)
    # sun, high on the right, with one soft ring
    d.ellipse([690, 90, 950, 350], fill=SUN_GLOW)
    d.ellipse([724, 124, 916, 316], fill=SUN)
    # hill: one big flat dome across the lower half
    d.ellipse([-260, 560, 1284, 1420], fill=HILL)
    d.rectangle([0, 940, S, S], fill=GROUND)
    d.rectangle([0, 940, S, 986], fill=GROUND_DARK)
    # two tufts of grass, so the hill is not an empty curve
    for x in (150, 830):
        for dx in (-34, 0, 34):
            d.line([x + dx, 952, x + dx * 1.5, 880], fill=HILL_DARK, width=16)


def figure(d, scale=1.0, dx=0, dy=0):
    """the player, bold: robe, taqiyah, and the hoe held up as the mark"""
    def p(x, y):
        return (dx + x * scale, dy + y * scale)

    w = max(1, int(INK_W * scale))

    # legs with feet, so he stands on the hill rather than floating
    for x0, x1 in ((452, 430), (560, 584)):
        d.line([p(x0, 690), p(x1, 800)], fill=INK, width=w + 16)
        d.line([p(x0, 690), p(x1, 800)], fill=SKIN_DARK, width=w + 2)
        d.ellipse([p(x1 - 40, 780), p(x1 + 40, 830)], fill=INK)
        d.ellipse([p(x1 - 28, 788), p(x1 + 28, 822)], fill=SKIN_DARK)

    # robe: one trapezoid, wide at the hem
    body = [p(398, 356), p(614, 356), p(662, 700), p(350, 700)]
    d.polygon(body, fill=INK)
    inner = [p(418, 378), p(594, 378), p(638, 680), p(374, 680)]
    d.polygon(inner, fill=ROBE)
    # the red belt
    d.polygon([p(408, 508), p(604, 508), p(610, 566), p(402, 566)], fill=RED)
    d.polygon([p(408, 508), p(604, 508), p(606, 524), p(406, 524)], fill=ROBE_SHADE)

    # head and the taqiyah
    d.ellipse([p(410, 196), p(602, 388)], fill=INK)
    d.ellipse([p(428, 214), p(584, 370)], fill=SKIN)
    d.ellipse([p(392, 150), p(620, 300)], fill=INK)
    d.ellipse([p(410, 168), p(602, 282)], fill=ROBE)
    d.ellipse([p(592, 176), p(642, 226)], fill=RED)  # the tassel, clear of the hoe
    d.ellipse([p(462, 286), p(492, 320)], fill=INK)
    d.ellipse([p(530, 286), p(560, 320)], fill=INK)
    d.rounded_rectangle([p(452, 340), p(566, 372)], radius=14 * scale, fill=INK)

    # the hoe, drawn over the robe so the shaft is never hidden
    a = p(470, 806)
    b = p(714, 286)
    d.line([a, b], fill=INK, width=w + 14)
    d.line([a, b], fill=HOE, width=w)

    # the head of the hoe: a blade across the shaft, the way a hoe really sits
    import math as _m
    vx, vy = b[0] - a[0], b[1] - a[1]
    ln = _m.hypot(vx, vy) or 1.0
    ux, uy = vx / ln, vy / ln
    px_, py_ = -uy, ux
    half = 118 * scale
    thick = 40 * scale
    corners = [
        (b[0] + px_ * half - ux * thick, b[1] + py_ * half - uy * thick),
        (b[0] - px_ * half - ux * thick, b[1] - py_ * half - uy * thick),
        (b[0] - px_ * half + ux * thick, b[1] - py_ * half + uy * thick),
        (b[0] + px_ * half + ux * thick, b[1] + py_ * half + uy * thick),
    ]
    d.polygon(corners, fill=INK)
    inset = 0.80
    inner_c = [(b[0] + (c[0] - b[0]) * inset, b[1] + (c[1] - b[1]) * inset) for c in corners]
    d.polygon(inner_c, fill=BLADE)

    # the hand on the shaft, over everything
    hx, hy = p(560, 520)
    d.ellipse([hx - 42, hy - 42, hx + 42, hy + 42], fill=INK)
    d.ellipse([hx - 30, hy - 30, hx + 30, hy + 30], fill=SKIN)


def master(with_figure=True, safe=False):
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rounded_bg(d)
    if with_figure:
        # the adaptive and maskable safe zone: the figure inside the middle 66%
        # the figure is drawn bigger than the frame and centred, so at 96 px on
        # a home screen he still reads as a figure with a hoe and not as a speck
        k = 0.80 if safe else 1.14
        fig_w = 1024 * k
        figure(d, scale=fig_w / 1024, dx=(S - fig_w) / 2, dy=(S - fig_w) / 2 + 96 * k)
    return img


def save(img, path, size):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)
    print('wrote', path, size)


def main():
    full = master()
    safe = master(safe=True)
    fg_only = master(with_figure=True, safe=True)

    # previews for review
    save(full, 'tool/preview/icon_512.png', 512)
    save(full, 'tool/preview/icon_96.png', 96)
    save(full, 'tool/preview/icon_48.png', 48)
    save(safe, 'tool/preview/icon_maskable_512.png', 512)

    # web
    save(full, 'web/icons/Icon-512.png', 512)
    save(full, 'web/icons/Icon-192.png', 192)
    save(safe, 'web/icons/Icon-maskable-512.png', 512)
    save(safe, 'web/icons/Icon-maskable-192.png', 192)
    save(safe, 'web/icons/apple-touch-icon-180.png', 180)
    save(full, 'web/favicon.png', 64)

    # android: legacy square + round, every density
    dens = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
    for name, px in dens.items():
        base = f'android/app/src/main/res/mipmap-{name}'
        save(full, f'{base}/ic_launcher.png', px)
        # a round icon is the same art on a circle
        round_img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
        mask = Image.new('L', (S, S), 0)
        ImageDraw.Draw(mask).ellipse([0, 0, S, S], fill=255)
        round_img.paste(full, (0, 0), mask)
        save(round_img, f'{base}/ic_launcher_round.png', px)
        # adaptive foreground: the figure on its own, in the 66% safe zone
        save(fg_only, f'{base}/ic_launcher_foreground.png', int(px * 108 / 48))
        save(Image.new('RGBA', (S, S), SKY_TOP + (255,)),
             f'{base}/ic_launcher_background.png', int(px * 108 / 48))

    # android: the adaptive descriptors
    anydpi = 'android/app/src/main/res/mipmap-anydpi-v26'
    os.makedirs(anydpi, exist_ok=True)
    # both descriptors point at the one set of layers: a round launcher mask
    # crops the same foreground and background, so it does not need its own
    # copies, and naming ones that were never written broke the resource linker
    for fname, name in (('ic_launcher.xml', 'ic_launcher'),
                        ('ic_launcher_round.xml', 'ic_launcher')):
        with open(os.path.join(anydpi, fname), 'w') as f:
            f.write(f'''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/{name}_background" />
    <foreground android:drawable="@mipmap/{name}_foreground" />
    <monochrome android:drawable="@mipmap/{name}_foreground" />
</adaptive-icon>
''')
        print('wrote', os.path.join(anydpi, fname))


if __name__ == '__main__':
    main()
