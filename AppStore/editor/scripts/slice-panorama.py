#!/usr/bin/env python3
"""Cuts art/panorama.png into the six screen backgrounds in public/pano/.

The panorama is one wide picture (3552 x 1280). It is scaled to the height of a
6.9 inch iPhone screenshot (2868) and cut into six 1320 px wide pieces, so the
picture runs on from one screenshot to the next.

    python3 scripts/slice-panorama.py        (needs Pillow)
"""
from pathlib import Path
from PIL import Image, ImageFilter

SCREENS, W, H = 6, 1320, 2868
root = Path(__file__).resolve().parent.parent
source = Image.open(root / "art" / "panorama.png").convert("RGB")

width = round(source.width * H / source.height)
if width < SCREENS * W:
    raise SystemExit(f"The panorama is too narrow for {SCREENS} screens: {width} < {SCREENS * W}")
wide = source.resize((width, H), Image.LANCZOS).filter(
    ImageFilter.UnsharpMask(radius=2.2, percent=55, threshold=2)
)
left = (width - SCREENS * W) // 2
out = root / "public" / "pano"
out.mkdir(parents=True, exist_ok=True)
for i in range(SCREENS):
    piece = wide.crop((left + i * W, 0, left + (i + 1) * W, H))
    piece.save(out / f"bg-{i + 1}.jpg", quality=93, subsampling=0)
print(f"{SCREENS} backgrounds in {out}")
