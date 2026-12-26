#!/usr/bin/env python3
"""Cuts the edges of Inknut Antiqua ExtraBold unevenly, as in the Tablefolk wordmark.

    python3 art/carve_font.py InknutAntiqua-ExtraBold.ttf public/fonts/imported/tablefolkcarved.woff2

Needs fonttools and brotli. The font is under the SIL Open Font License, and so is the
result, under a name of its own (public/fonts/InknutAntiqua-OFL.txt).
"""
import math, random, sys
from fontTools import subset
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

font = TTFont(sys.argv[1])
options = subset.Options(layout_features=["kern", "mark"], notdef_outline=True, hinting=False)
cutter = subset.Subsetter(options)
cutter.populate(unicodes=[*range(0x20, 0x180), 0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2026, 0xB7])
cutter.subset(font)
em = font["head"].unitsPerEm
WAVE, DEPTH, STEP = em * .085, em * .026, em * .03


def noise(x, y, seed):
    def at(i, j):
        return random.Random(i * 7919 + j * 104729 + seed).uniform(-1, 1)
    x, y = x / WAVE, y / WAVE
    i, j = math.floor(x), math.floor(y)
    u, v = x - i, y - j
    return (at(i, j) * (1 - u) + at(i + 1, j) * u) * (1 - v) + (at(i, j + 1) * (1 - u) + at(i + 1, j + 1) * u) * v


def flatten(pen):
    contours, here = [], None
    for op, pts in pen.value:
        if op == "moveTo":
            here = pts[0]; contours.append([here])
        elif op == "lineTo":
            contours[-1].append(pts[0]); here = pts[0]
        elif op == "qCurveTo":
            ctrl = list(pts)
            if ctrl[-1] is None:  # a contour without a point on the curve
                ctrl.pop(); here = tuple((a + b) / 2 for a, b in zip(ctrl[-1], ctrl[0])); contours.append([here]); ctrl.append(here)
            for k in range(len(ctrl) - 1):
                c = ctrl[k]; e = ctrl[k + 1] if k == len(ctrl) - 2 else tuple((a + b) / 2 for a, b in zip(c, ctrl[k + 1]))
                for t in (.25, .5, .75, 1):
                    contours[-1].append(tuple((1 - t) ** 2 * a + 2 * t * (1 - t) * b + t * t * d for a, b, d in zip(here, c, e)))
                here = e
    return contours


glyphs, carved = font.getGlyphSet(), {}
for number, name in enumerate(font.getGlyphOrder()):
    pen = DecomposingRecordingPen(glyphs); glyphs[name].draw(pen)
    out = TTGlyphPen(None)
    for contour in flatten(pen):
        points = []
        for a, b in zip(contour, contour[1:] + contour[:1]):
            n = max(1, round(math.dist(a, b) / STEP))
            points += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)] if a != b else []
        moved = [(round(x + noise(x, y, number) * DEPTH), round(y + noise(x, y, number + 5000) * DEPTH)) for x, y in points]
        if len(moved) < 3: continue
        out.moveTo(moved[0])
        for p in moved[1:]: out.lineTo(p)
        out.closePath()
    carved[name] = out.glyph()
for name, glyph in carved.items(): font["glyf"][name] = glyph
for record in font["name"].names:
    if record.nameID in (1, 3, 4, 6, 16): record.string = "TablefolkCarved"
font.flavor = "woff2"
font.save(sys.argv[2])
