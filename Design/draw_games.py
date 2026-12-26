#!/usr/bin/env python3
"""Draws the emblem, the one-ink mark and the land of the games added since 1.3, with the
same pieces as the app's icon (AppStore/editor/art/lino.py), and puts them into the asset
catalog.

    python3 Design/draw_games.py okey     (macOS; needs Pillow, numpy and playwright's headless shell)
"""
import glob, json, os, random, subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "AppStore/editor/art"))
from lino import *  # noqa: E402

SHELL = sorted(glob.glob(os.path.expanduser("~/Library/Caches/ms-playwright/chromium_headless_shell-*/*/chrome-headless-shell")))[-1]
ASSETS = ROOT / "CatanBoardGenerator/Assets.xcassets"
RED, BLUE, BLACK, GOLD = '#b8452c', '#24557c', '#2b1d14', '#d39a2c'
IVORY = ('#f8ebca', '#fffaf0', '#cfb27c')
OAK = ('#a8632c', '#d08c48', '#6d3d1b')
GRASS = ('#69772b', '#a3ad49', '#333f15')


def T(x, y, rot, body): return f'<g transform="translate({x:.1f} {y:.1f}) rotate({rot})">{body}</g>'


def tile(x, y, w, sign, c, rot=0, s=14, seed=1, back=False):
    """A playing tile standing up: its foot is at x, y. The sign is a number, or "*" for the okey."""
    h, d = w * 1.42, w * .13
    q = w * .1
    def box(x0, y0, x1, y1): return f'M{x0+q:.0f} {y0:.0f}H{x1-q:.0f}Q{x1:.0f} {y0:.0f} {x1:.0f} {y0+q:.0f}V{y1-q:.0f}Q{x1:.0f} {y1:.0f} {x1-q:.0f} {y1:.0f}H{x0+q:.0f}Q{x0:.0f} {y1:.0f} {x0:.0f} {y1-q:.0f}V{y0+q:.0f}Q{x0:.0f} {y0:.0f} {x0+q:.0f} {y0:.0f}Z'
    face = '#24557c' if back else IVORY[0]
    o = shape(box(-w/2+d, -h-d, w/2+d, -d), '#143a5a' if back else IVORY[2], '', s)
    o += shape(box(-w/2, -h, w/2, 0), face, cuts(-w/2, -h, w/2, 0, 12, '#4f82a8' if back else IVORY[2], 80, w*.3, w*.02, seed, 12, .7), s)
    if back: pass
    elif sign == '*':
        o += star(0, -h*.6, w*.32, c) + f'<circle cx="0" cy="{-h*.2:.0f}" r="{w*.075:.0f}" fill="{c}"/>'
    else:
        o += f'<text x="0" y="{-h*.40:.0f}" text-anchor="middle" font-family="Georgia" font-weight="bold" font-size="{w*.74:.0f}" fill="{c}" stroke="{c}" stroke-width="{w*.025:.0f}">{sign}</text>'
        o += f'<circle cx="0" cy="{-h*.17:.0f}" r="{w*.075:.0f}" fill="{c}"/>'
    return T(x, y, rot, o)


def rack(x, y, w, h, s=14, seed=4):
    """The wooden rack the tiles stand on."""
    d = f'M{x-w/2:.0f} {y}H{x+w/2:.0f}L{x+w/2+h*.35:.0f} {y+h}H{x-w/2-h*.35:.0f}Z'
    return shape(d, OAK[0], cuts(x-w/2, y, x+w/2, y+h, int(w/26), OAK[1], 0, h*.9, h*.05, seed, 4) + cuts(x-w/2, y+h*.5, x+w/2, y+h, int(w/30), OAK[2], 0, h, h*.06, seed+1, 4), s)


def hill(points, colours, seed, s=12, k=150, l=60, a=-8):
    """Ground from a line of points down to the foot of the picture."""
    d = f'M-60 {points[0][1]}'
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        m = (x0 + x1) / 2
        d += f'C{m} {y0} {m} {y1} {x1} {y1}'
    d += 'V1800H-60Z'
    top = min(p[1] for p in points)
    return shape(d, colours[0], cuts(0, top, 2368, 1700, 2 * k, colours[1], a, l, 5, seed, 16, .75) + cuts(0, top, 2368, 1700, 3 * k, colours[2], a, l * 1.2, 7, seed + 1, 18, .85), s)


def tufts(k, x0, y0, x1, y1, seed, s=1.0):
    r = random.Random(seed); o = ''
    for _ in range(k):
        x, y = r.uniform(x0, x1), r.uniform(y0, y1)
        for j in range(5): o += g(x + (j - 2) * 11 * s, y - abs(j - 2) * -5 * s, 62 * s, 6 * s, -90 + (j - 2) * 16, K if j % 2 else '#8a9a3c')
    return o


def rock(x, y, s, seed=1):
    d = f'M{x-60*s} {y}Q{x-64*s} {y-38*s} {x-22*s} {y-50*s}Q{x+24*s} {y-62*s} {x+52*s} {y-26*s}Q{x+72*s} {y} {x+40*s} {y+8*s}Q{x} {y+16*s} {x-60*s} {y}Z'
    return shape(d, '#7a7f86', cuts(x-60*s, y-55*s, x+10*s, y-20*s, 6, '#b5bac0', -20, 36*s, 5*s, seed) + cuts(x-20*s, y-20*s, x+60*s, y+8*s, 8, '#454a52', -10, 40*s, 6*s, seed+1), 11)


# ---------------------------------------------------------------- Okey

def okey_emblem():
    o = tile(258, 690, 270, '7', BLUE, -9, 24, 2) + tile(742, 690, 270, '7', BLACK, 9, 24, 5)
    o += tile(500, 655, 300, '*', RED, 0, 26, 4)
    o += rack(500, 655, 700, 170, 28)
    return 1000, 880, o


def tea(x, y, s):
    """A glass of tea on its saucer: no game of Okey is without one."""
    q = lambda a, b: f'{x+a*s:.0f} {y+b*s:.0f}'
    o = C(x, y, 92*s, '#f3e0b4', 11, 24*s) + C(x, y-6*s, 50*s, '#d9c08c', 7, 12*s)
    d = f'M{q(-46,-170)}Q{q(-54,-110)} {q(-30,-84)}Q{q(-54,-44)} {q(-34,-8)}Q{q(0,4)} {q(34,-8)}Q{q(54,-44)} {q(30,-84)}Q{q(54,-110)} {q(46,-170)}Z'
    o += shape(d, '#b4481c', cuts(x-44*s, y-160*s, x-14*s, y-10*s, 7, '#ec8b3e', 90, 60*s, 6*s, 3) + cuts(x+10*s, y-150*s, x+44*s, y-10*s, 7, '#6d2410', 90, 50*s, 6*s, 4), 11)
    o += C(x, y-170*s, 46*s, '#e2763a', 10, 12*s)
    for i, dx in enumerate((-16, 14)):
        o += f'<path d="M{q(dx,-200)}q{-22*s:.0f} {-34*s:.0f} 0 {-62*s:.0f}t0 {-60*s:.0f}" fill="none" stroke="#a89786" stroke-width="{9*s:.0f}" stroke-linecap="round"/>'
    return o


def okey_land():
    r = random.Random(11)
    o = hill([(-60, 520), (420, 400), (980, 530), (1500, 420), (2000, 500), (2440, 380)], ('#3c5f7a', '#6d93ab', '#23415a'), 5, 12, 90, 80, -4)
    for x, y, s in ((120, 540, 1.3), (250, 520, 1.0), (1180, 560, 1.1), (1290, 540, 1.4), (2240, 470, 1.3), (2120, 500, 1.0)): o += pine(x, y, s, 11)
    o += hill([(-60, 720), (520, 560), (1200, 690), (1800, 560), (2440, 660)], GRASS, 9, 12, 130)
    # The upper town: racks as terraces, tiles as houses side by side.
    def street(x, y, w, n, seed, tw, skip=()):
        r = random.Random(seed); p = ''
        step = w / n
        for i in range(n):
            if i in skip: continue
            p += tile(x - w/2 + step*(i+.5), y + 6, tw, str(r.randint(1, 13)), r.choice((RED, BLUE, BLACK, GOLD)), r.uniform(-3, 3), 10, seed+i, back=r.random() < .2)
        return p + rack(x, y, w + 40, tw*.52, 11, seed)
    o += street(560, 690, 760, 7, 3, 92, (3,))
    o += street(1790, 670, 820, 8, 8, 88, (2, 6))
    # The tower in the middle: the okey on a stack of tiles lying flat.
    x = 1180
    o += tile(x, 560, 230, '*', RED, 0, 14, 21)
    for i in range(9):
        w = 270 + (i % 3) * 14; y = 560 + i * 40
        q = r.uniform(-14, 14)
        o += shape(f'M{x-w/2+q:.0f} {y}H{x+w/2+q:.0f}V{y+40}H{x-w/2+q:.0f}Z', IVORY[0], cuts(x-w/2, y+22, x+w/2, y+40, 9, IVORY[2], 0, 70, 6, i), 11)
    o += rack(x, 920, 420, 66, 12, 12)
    o += hill([(-60, 960), (500, 900), (1150, 1010), (1750, 900), (2440, 980)], GRASS, 21, 13, 170)
    for x, y, s in ((70, 1010, 1.7), (1480, 1010, 1.5), (2290, 1000, 1.8), (1000, 1020, 1.2)): o += pine(x, y, s, 12)
    o += street(560, 1090, 900, 7, 31, 118, (5,))
    o += street(1910, 1100, 760, 6, 44, 116, (1,))
    o += tea(1330, 1230, 1.35)
    o += hill([(-60, 1290), (600, 1330), (1250, 1260), (1800, 1360), (2440, 1270)], GRASS, 41, 14, 170, 70)
    road = 'M1080 1720Q1120 1540 1330 1470Q1560 1400 1500 1312L1580 1318Q1690 1430 1520 1530Q1370 1610 1420 1720Z'
    o += shape(road, '#cf9850', cuts(1050, 1310, 1700, 1720, 50, '#8a5229', -30, 60, 6, 6) + cuts(1050, 1310, 1700, 1720, 40, '#efc987', -30, 60, 5, 7), 11)
    o += tufts(16, 60, 1420, 1000, 1650, 3) + tufts(14, 1650, 1420, 2320, 1650, 4)
    # Tiles lying in the grass, as after a good hand.
    for x, y, sign, c, a in ((330, 1560, '7', BLUE, -14), (520, 1590, '7', RED, 9), (1960, 1580, '12', BLACK, -8), (2150, 1610, '13', BLACK, 12)): o += tile(x, y, 128, sign, c, a, 12, x)
    o += rock(860, 1540, 1.2, 2) + rock(1790, 1500, .9, 5) + rock(110, 1480, 1.1, 8)
    return 2368, 1660, o


# ----------------------------------------------------------------

def render(w, h, body, width):
    """The drawing with its uneven edges and the grain of the paper, on nothing."""
    with tempfile.TemporaryDirectory() as tmp:
        page = (f'<style>body{{margin:0}}svg{{display:block}}</style><svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
                f'{FILTERS}<g filter="url(#r)"><path d="M0 0H{w}V{h}H0Z" fill="none"/>{body}</g></svg>')
        Path(tmp, 'p.html').write_text(page)
        subprocess.run([SHELL, '--disable-gpu', '--hide-scrollbars', '--default-background-color=00000000', f'--window-size={w},{h}',
                        f'--user-data-dir={tmp}/u', f'--screenshot={tmp}/p.png', f'file://{tmp}/p.html'], stderr=subprocess.DEVNULL, timeout=120, check=True)
        im = Image.open(f'{tmp}/p.png').convert('RGBA')
    a = np.asarray(im).astype(np.float32)
    n = np.random.default_rng(5).normal(0, 1, a.shape[:2])
    n = np.asarray(Image.fromarray(n.astype(np.float32)).resize((im.width // 2, im.height // 2), Image.BILINEAR).resize(im.size, Image.BILINEAR))
    a[..., :3] = np.clip(a[..., :3] * (1 + n[..., None] * .10) + 0, 0, 255)
    im = Image.fromarray(a.astype(np.uint8))
    return im.resize((width, round(width * h / w)), Image.LANCZOS)


def catalog(folder, name, pictures, template=False):
    folder.mkdir(parents=True, exist_ok=True)
    images = []
    for scale in (1, 2, 3):
        entry = {"idiom": "universal", "scale": f"{scale}x"}
        if scale in pictures:
            entry["filename"] = f"{name}@{scale}x.png"
            pictures[scale].save(folder / entry["filename"], optimize=True)
        images.append(entry)
    contents = {"images": images, "info": {"author": "xcode", "version": 1}}
    if template: contents["properties"] = {"template-rendering-intent": "template"}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def one_ink(im):
    """The emblem cut for one ink: what is dark is ink, what is pale is paper."""
    a = np.asarray(im).astype(np.float32)
    lum = (a[..., 0] * .3 + a[..., 1] * .59 + a[..., 2] * .11) / 255
    ink = np.clip((.74 - lum) / .30, 0, 1) * a[..., 3]
    out = np.zeros_like(a); out[..., 3] = ink
    return Image.fromarray(out.astype(np.uint8))


def put(slug, title, emblem, land):
    w, h, body = emblem()
    big = render(w, h, body, 2048)
    big = big.crop(big.getbbox())
    big.save(ROOT / f"Design/Emblems/{slug}.png", optimize=True)
    small = {s: big.resize((round(144 * s * big.width / big.height), 144 * s), Image.LANCZOS) for s in (1, 2, 3)}
    catalog(ASSETS / f"{title}Emblem.imageset", f"{slug}-emblem", small)
    side = max(big.size); square = Image.new("RGBA", (side, side)); square.paste(big, ((side - big.width) // 2, (side - big.height) // 2))
    mark = one_ink(square); mark.save(ROOT / f"Design/Emblems/{slug}-mark.png", optimize=True)
    catalog(ASSETS / f"{title}Mark.imageset", f"{slug}-mark", {s: mark.resize((96 * s, 96 * s), Image.LANCZOS) for s in (1, 2, 3)}, template=True)
    w, h, body = land()
    scene = render(w, h, body, 1184)
    scene.save(ROOT / f"Design/World/World{title}.png", optimize=True)
    big = render(w, h, body, 1179)
    catalog(ASSETS / f"World/World{title}.imageset", f"World{title}", {2: big.resize((786, round(786 * h / w)), Image.LANCZOS), 3: big})


GAMES = {"okey": lambda: put("okey", "Okey", okey_emblem, okey_land)}

if __name__ == "__main__":
    for game in sys.argv[1:] or GAMES: GAMES[game]()
