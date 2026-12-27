#!/usr/bin/env python3
"""Draws the emblem, the one-ink mark and the land of the games added since 1.3, with the
same pieces as the app's icon (AppStore/editor/art/lino.py), and puts them into the asset
catalog.

    python3 Design/draw_games.py okey cascadia     (macOS; needs Pillow, numpy and playwright's headless shell)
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


# ---------------------------------------------------------------- Cascadia

BROWN = ('#8a5229', '#c07a3c', '#4d2914')
RUST = ('#c8642c', '#ef9a55', '#7e3413')
WATER = ('#24557c', '#8fc0dc', '#143a5a')
STONE = ('#7a7f86', '#b5bac0', '#454a52')


def eye(x, y, r=11): return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{K}"/><circle cx="{x+r*.3:.0f}" cy="{y-r*.35:.0f}" r="{r*.32:.0f}" fill="#fff6e8"/>'


def bear(s=16):
    o = C(-88, -92, 42, BROWN[0], s) + C(88, -92, 42, BROWN[0], s) + C(-88, -90, 18, BROWN[2], 0) + C(88, -90, 18, BROWN[2], 0)
    d = 'M0 -128Q112 -128 124 -10Q132 112 0 124Q-132 112 -124 -10Q-112 -128 0 -128Z'
    o += shape(d, BROWN[0], cuts(-120, -120, -40, 110, 18, BROWN[1], 80, 50, 6, 2) + cuts(40, -110, 120, 110, 18, BROWN[2], 100, 50, 7, 3), s)
    o += C(0, 52, 58, '#e3b27a', s * .8, 46) + C(0, 30, 24, K, 0, 17)
    return o + f'<path d="M0 44V66M-24 76Q0 92 24 76" fill="none" stroke="{K}" stroke-width="9" stroke-linecap="round"/>' + eye(-46, -22, 12) + eye(46, -22, 12)


def elk(s=16):
    o = ''
    for q in (-1, 1):
        horn = f'M{q*28} -78Q{q*60} -120 {q*104} -118M{q*58} -104Q{q*62} -140 {q*52} -172M{q*92} -118Q{q*128} -132 {q*138} -172M{q*76} -114Q{q*92} -146 {q*92} -180'
        o += f'<path d="{horn}" fill="none" stroke="{K}" stroke-width="34" stroke-linecap="round"/><path d="{horn}" fill="none" stroke="#e3b27a" stroke-width="13" stroke-linecap="round"/>'
        o += shape(f'M{q*44} -52Q{q*98} -78 {q*122} -46Q{q*96} -14 {q*50} -18Z', BROWN[1], '', s * .85)
    d = 'M0 -92Q66 -88 62 -24Q58 40 40 92Q24 128 0 128Q-24 128 -40 92Q-58 40 -62 -24Q-66 -88 0 -92Z'
    o += shape(d, '#a8632c', cuts(-60, -80, -14, 90, 14, '#d9924e', 88, 50, 6, 4) + cuts(16, -80, 60, 100, 14, BROWN[2], 92, 50, 7, 5), s)
    return o + C(0, 104, 27, K, 0, 17) + eye(-34, -20) + eye(34, -20)


def salmon(s=16):
    d = 'M-150 6Q-96 -72 10 -62Q72 -54 104 -8L152 -58Q146 0 156 56L104 18Q64 66 0 68Q-98 72 -150 6Z'
    o = shape('M-30 -62Q0 -108 52 -92L44 -52Z', '#a63b2a', '', s * .85) + shape('M-20 62Q4 104 46 98L34 58Z', '#a63b2a', '', s * .85)
    o += shape(d, '#d2603a', cuts(-60, -60, 100, 0, 18, '#f0a07c', 4, 44, 7, 6) + cuts(-70, 10, 110, 60, 20, '#8f2f1c', -4, 44, 7, 7) + '<path d="M-160 -80H-84Q-64 0 -88 90H-160Z" fill="#6f8a4a"/>', s)
    return o + f'<path d="M-84 -46Q-62 6 -88 54M-148 12Q-126 16 -112 26" fill="none" stroke="{K}" stroke-width="10" stroke-linecap="round"/>' + eye(-112, -12, 11)


def hawk(s=16):
    o = ''
    for q in (-1, 1):
        wing = f'M{q*20} -40Q{q*78} -112 {q*168} -98Q{q*156} -66 {q*134} -52L{q*146} -30Q{q*120} -14 {q*102} -14L{q*106} 8Q{q*70} 30 {q*24} 40Z'
        o += shape(wing, BROWN[0], ''.join(g(q * (60 + i * 18), -30 - i * 7, 74, 8, q * 24, BROWN[1] if i % 2 else BROWN[2]) for i in range(6)), s)
    o += shape('M-22 60L-44 142Q0 160 44 142L22 60Z', '#a8632c', cuts(-40, 70, 40, 150, 9, BROWN[2], 90, 50, 7, 3), s)
    o += shape('M0 -84Q44 -66 40 10Q36 74 0 92Q-36 74 -40 10Q-44 -66 0 -84Z', '#efcf8c', ''.join(g((i - 1) * 24 + (j % 2) * 10, -4 + j * 22, 20, 7, 90, '#a8632c') for j in range(4) for i in range(3)), s)
    o += C(0, -72, 36, BROWN[0], s * .9)
    return o + shape('M-12 -70H12L0 -40Z', '#eab243', '', s * .5) + eye(-17, -80, 8) + eye(17, -80, 8)


def fox(s=16):
    o = ''
    for q in (-1, 1): o += shape(f'M{q*36} -62L{q*104} -146L{q*122} -26Z', RUST[0], '', s) + P(f'M{q*66} -70L{q*96} -110L{q*102} -50Z', K, 0)
    d = 'M0 -84Q70 -90 118 -34Q126 20 68 66Q36 92 0 126Q-36 92 -68 66Q-126 20 -118 -34Q-70 -90 0 -84Z'
    o += shape(d, RUST[0], cuts(-70, -84, 70, -20, 16, RUST[1], 88, 44, 7, 2) + ''.join(P(f'M{q*132} -14Q{q*60} -4 {q*22} 60L0 134L{q*80} 90Z', '#f8ebca', 0) for q in (-1, 1)), s)
    return o + C(0, 108, 19, K, 0, 15) + eye(-46, -10, 12) + eye(46, -10, 12)


ANIMALS = {'Bear': bear, 'Elk': elk, 'Salmon': salmon, 'Hawk': hawk, 'Fox': fox}


def token(animal, s=16):
    """A round wooden token with an animal on it."""
    rim = C(0, 22, 218, OAK[2], s)
    top = 'M-218 0A218 218 0 1 1 218 0A218 218 0 1 1 -218 0Z'
    rings = ''.join(f'<ellipse cx="0" cy="0" rx="{r}" ry="{r}" fill="none" stroke="#cf9850" stroke-width="5" stroke-dasharray="{r*1.7:.0f} {r*.22:.0f}"/>' for r in (202, 184))
    return rim + shape(top, '#efcf8c', rings + cuts(-200, -200, 200, 200, 26, '#d9ab5c', 0, 80, 5, 9), s) + T(0, 6, 0, f'<g transform="scale(.98)">{ANIMALS[animal](s)}</g>')


def ridge(x, y, w, h, s=14, seed=1):
    """A mountain with snow on it."""
    d = f'M{x-w/2:.0f} {y}L{x-w*.16:.0f} {y-h*.7:.0f}L{x} {y-h}L{x+w*.2:.0f} {y-h*.62:.0f}L{x+w/2:.0f} {y}Z'
    snow = f'M{x-w*.2:.0f} {y-h*.62:.0f}L{x} {y-h*1.05:.0f}L{x+w*.24:.0f} {y-h*.56:.0f}L{x+w*.12:.0f} {y-h*.66:.0f}L{x+w*.05:.0f} {y-h*.48:.0f}L{x-w*.04:.0f} {y-h*.66:.0f}L{x-w*.1:.0f} {y-h*.5:.0f}Z'
    return shape(d, STONE[0], cuts(x-w/2, y-h*.8, x-w*.02, y, 14, STONE[1], -58, h*.24, h*.025, seed) + cuts(x+w*.02, y-h*.8, x+w/2, y, 20, STONE[2], 58, h*.28, h*.03, seed+1) + P(snow, '#fff6e8', s*.6), s)


def reeds(x, y, s, w=8):
    o = ''
    for dx, h, a in ((-34, 120, -5), (0, 160, 2), (32, 132, 7)):
        o += T(x+dx*s, y, a, P(f'M0 0V{-h*s:.0f}', 'none', w) + shape(f'M{-9*s:.0f} {-h*s:.0f}V{-(h+44)*s:.0f}Q0 {-(h+58)*s:.0f} {9*s:.0f} {-(h+44)*s:.0f}V{-h*s:.0f}Q0 {-(h-10)*s:.0f} {-9*s:.0f} {-h*s:.0f}Z', BROWN[0], '', w))
    return o


def land_tile(kind, s=14, side=True):
    """A flat hexagon of one habitat."""
    r = 220
    h = hexp(0, 0, r, .92, False)
    o = ''
    if side: o += shape(hexp(0, 26, r, .92, False), '#c98743', cuts(-r, 60, r, 240, 16, '#8a5229', 90, 40, 6, 3), s)
    fill, cut = {'Mountains': ('#a9b18a', STONE[2]), 'Forests': ('#69772b', '#333f15'), 'Prairies': ('#e4bd68', '#b17f28'), 'Wetlands': ('#9aa84a', '#5a6a24'), 'Rivers': (GRASS[0], GRASS[2])}[kind]
    o += shape(h, fill, cuts(-r, -r, r, r, 40, cut, -6, 60, 6, 5, 14, .7), s)
    if kind == 'Mountains': body = ridge(-70, 110, 230, 230, s*.8, 3) + ridge(64, 128, 260, 290, s*.8, 6)
    elif kind == 'Forests': body = pine(-84, 60, 1.05, s*.75) + pine(86, 50, 1.0, s*.75) + pine(2, 142, 1.35, s*.75)
    elif kind == 'Prairies':
        body = ''.join(T(x, y, 0, ''.join(g(math.sin(math.radians(a))*46, -math.cos(math.radians(a))*46, 104, 13, a-90, c) for a, c in ((-34, '#8a5229'), (-17, '#f6dc94'), (0, '#8a5229'), (17, '#f6dc94'), (34, '#8a5229')))) for x, y in ((-96, 20), (92, 6), (-4, -46), (-54, 134), (72, 126)))
    elif kind == 'Wetlands': body = C(0, 46, 146, WATER[0], s*.8, 74) + cuts(-110, 0, 110, 90, 9, WATER[1], 0, 70, 7, 4) + reeds(-84, 34, 1.0, s*.6) + reeds(86, 20, .9, s*.6)
    else: body = shape('M-60 -230Q90 -120 -10 -30Q-110 60 60 240H-110Q-250 60 -120 -50Q-40 -120 -170 -230Z', WATER[0], cuts(-200, -200, 80, 220, 18, WATER[1], 62, 80, 8, 3), s*.8) + rock(104, 60, .9, 4) + pine(112, -30, .8, s*.7)
    return o + inside(h, body) + P(h, 'none', s)


def cascadia_emblem():
    o = T(330, 330, 0, f'<g transform="scale(1.12)">{land_tile("Mountains", 20)}</g>') + T(748, 400, 0, f'<g transform="scale(.98)">{land_tile("Forests", 21)}</g>')
    o += T(520, 700, 0, f'<g transform="scale(1.12)">{token("Bear", 20)}</g>')
    return 1080, 1010, o


def cascadia_land():
    o = ridge(330, 780, 900, 560, 13, 3) + ridge(2060, 760, 980, 610, 13, 9) + ridge(1180, 800, 1120, 700, 14, 5) + ridge(740, 830, 700, 380, 13, 7) + ridge(1660, 830, 700, 400, 13, 8)
    # Hawks over the peaks.
    o += T(560, 170, -8, f'<g transform="scale(.62)">{hawk(20)}</g>') + T(1790, 120, 6, f'<g transform="scale(.44)">{hawk(24)}</g>')
    o += hill([(-60, 760), (500, 700), (1180, 800), (1850, 700), (2440, 770)], ('#47662a', '#8aa347', '#26390f'), 5, 12, 100)
    r = random.Random(3)
    for y, k, s in ((800, 26, .95), (880, 22, 1.2), (980, 16, 1.5)):
        for i in range(k):
            x = (i + r.uniform(.1, .9)) * 2368 / k
            # The river comes down through the gap.
            if abs(x - 1230) > 110 + (y - 800) * .5: o += pine(x, y + r.uniform(-16, 16), s * r.uniform(.85, 1.15), 11, r.choice(('#47662a', '#3a5a34', '#56702c')))
    o += hill([(-60, 1010), (560, 960), (1230, 1060), (1850, 960), (2440, 1030)], GRASS, 21, 13, 150)
    river = 'M1190 800Q1270 900 1180 1000Q1080 1100 1300 1200Q1560 1330 1480 1720H760Q800 1420 960 1300Q1060 1210 1010 1120Q960 1010 1100 930Q1160 880 1150 800Z'
    o += shape(river, WATER[0], cuts(780, 820, 1540, 1700, 90, WATER[1], 74, 90, 8, 4, 22) + cuts(780, 820, 1540, 1700, 50, WATER[2], 74, 90, 9, 6, 22), 13)
    # A salmon leaps up the river.
    o += T(1150, 1330, 34, f'<g transform="scale(.98)">{salmon(15)}</g>')
    o += f'<path d="M990 1450Q1060 1408 1130 1446M1170 1462Q1240 1424 1300 1466" fill="none" stroke="#fff6e8" stroke-width="12" stroke-linecap="round"/>'
    # The land is laid out of tiles: a few still show their edge.
    for x, y, kind, q in ((330, 1290, 'Prairies', .82), (690, 1200, 'Wetlands', .74), (1880, 1240, 'Prairies', .8), (2210, 1330, 'Forests', .78)): o += T(x, y, 0, f'<g transform="scale({q} {q*.62:.2f})">{land_tile(kind, 17)}</g>')
    o += tufts(16, 60, 1400, 700, 1640, 3) + tufts(16, 1560, 1380, 2320, 1640, 4)
    o += T(1740, 1430, 0, f'<g transform="scale(.86 .78)">{token("Bear", 15)}</g>') + T(420, 1440, 0, f'<g transform="scale(.8 .72)">{token("Fox", 16)}</g>') + T(2130, 1470, 0, f'<g transform="scale(.7 .63)">{token("Elk", 18)}</g>')
    o += rock(760, 1500, 1.2, 2) + rock(1540, 1300, .9, 5) + rock(150, 1560, 1.1, 8)
    return 2368, 1660, o


def cascadia_pieces():
    """What the score sheet shows: the five animals and the five habitats."""
    for name in ANIMALS: piece('Cascadia', name, T(250, 240, 0, token(name, 20)))
    for name in ('Mountains', 'Forests', 'Prairies', 'Wetlands', 'Rivers'): piece('Cascadia', name, T(250, 236, 0, land_tile(name, 18)))


def piece(game, name, body, side=520, height=52):
    big = render(side, side, body, 960); big = big.crop(big.getbbox())
    (ROOT / f"Design/{game}").mkdir(exist_ok=True)
    big.save(ROOT / f"Design/{game}/{name}.png", optimize=True)
    folder = ASSETS / game; folder.mkdir(exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
    catalog(folder / f"{game}{name}.imageset", f"{game}{name}", {s: big.resize((round(height * s * big.width / big.height), height * s), Image.LANCZOS) for s in (1, 2, 3)})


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


GAMES = {"okey": lambda: put("okey", "Okey", okey_emblem, okey_land),
         "cascadia": lambda: (put("cascadia", "Cascadia", cascadia_emblem, cascadia_land), cascadia_pieces())}

if __name__ == "__main__":
    for game in sys.argv[1:] or GAMES: GAMES[game]()
