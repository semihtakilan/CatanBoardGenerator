#!/usr/bin/env python3
"""Paints the classic look's tiles (CatanBoardGenerator/Pieces/classic_tile_<terrain>.png)
and its sea (classic_sea.jpg).

Original pictures, made from nothing but random numbers and the shapes described below;
no photograph or scan goes into them.

    python3 Tools/classic_tiles.py mountains OUTPUT.png [--seed N] [--size 600]
    python3 Tools/classic_tiles.py pasture OUTPUT.png [--seed N] [--size 600]

Terrains: mountains, pasture, desert, hills, fields, forest.

    python3 Tools/classic_tiles.py sea CatanBoardGenerator/Pieces/classic_sea.jpg

The sea is a square that repeats without a seam; the app lays it over the sea frame.

Needs numpy and Pillow.
"""
import argparse
import numpy as np
from PIL import Image


def rgb(r, g, b):
    return np.array([r, g, b]) / 255


# The card's rim: the same on every classic tile, so the board reads as one set.
RIM = rgb(232, 213, 160)
RIM_DARK = rgb(207, 187, 135)       # the cut edge of the card


# --- Tools shared by every tile -------------------------------------------------------

def blur(field, sigma):
    """Gaussian blur of a 2-D field, edges mirrored."""
    if sigma <= 0:
        return field
    pad = int(np.ceil(sigma * 3)) + 1
    padded = np.pad(field, pad, mode="reflect")
    fy = np.fft.fftfreq(padded.shape[0])[:, None]
    fx = np.fft.rfftfreq(padded.shape[1])[None, :]
    transfer = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    out = np.fft.irfft2(np.fft.rfft2(padded) * transfer, s=padded.shape)
    return out[pad:-pad, pad:-pad]


def sample(field, y, x):
    """The field's value at fractional positions, clamped at the edges."""
    h, w = field.shape
    x = np.clip(x, 0, w - 1.001)
    y = np.clip(y, 0, h - 1.001)
    x0, y0 = x.astype(np.intp), y.astype(np.intp)
    tx, ty = x - x0, y - y0
    a, b = field[y0, x0], field[y0, x0 + 1]
    c, d = field[y0 + 1, x0], field[y0 + 1, x0 + 1]
    return (a + (b - a) * tx) * (1 - ty) + (c + (d - c) * tx) * ty


def perlin(x, y, rng):
    """Gradient noise, roughly -1…1."""
    perm = rng.permutation(256)
    perm = np.concatenate([perm, perm])
    angles = rng.uniform(0, 2 * np.pi, 256)
    gx, gy = np.cos(angles), np.sin(angles)
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    xf, yf = x - xi, y - yi
    xi &= 255
    yi &= 255

    def corner(ix, iy, dx, dy):
        g = perm[perm[ix] + iy]
        return gx[g] * dx + gy[g] * dy

    u = xf * xf * xf * (xf * (xf * 6 - 15) + 10)
    v = yf * yf * yf * (yf * (yf * 6 - 15) + 10)
    a = corner(xi, yi, xf, yf)
    b = corner(xi + 1, yi, xf - 1, yf)
    c = corner(xi, yi + 1, xf, yf - 1)
    d = corner(xi + 1, yi + 1, xf - 1, yf - 1)
    return (a + u * (b - a) + v * (c + u * (d - c) - (a + u * (b - a)))) * 1.5


def fbm(x, y, rng, octaves=5, gain=0.5):
    total, amp, norm = 0.0, 1.0, 0.0
    for _ in range(octaves):
        total = total + amp * perlin(x, y, rng)
        norm += amp
        amp *= gain
        x, y = x * 2.03 + 11.7, y * 2.03 - 5.3
    return total / norm


def ridged(x, y, rng, octaves=7, gain=2.0, offset=1.0, h=0.95):
    """Musgrave's ridged multifractal: sharp crests with spurs branching off them."""
    total, weight, freq = 0.0, 1.0, 1.0
    norm = 0.0
    for _ in range(octaves):
        signal = offset - np.abs(perlin(x * freq, y * freq, rng))
        signal = signal * signal * weight
        weight = np.clip(signal * gain, 0, 1)
        amp = freq ** -h
        total = total + signal * amp
        norm += amp
        freq *= 2.07
    return total / norm


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t[..., None]


def flat(colour, like):
    return np.broadcast_to(colour, like.shape)


def hex_distance(w, h):
    """How far inside the pointy-top hexagon each pixel is, in pixels (negative outside)."""
    y, x = np.mgrid[0:h, 0:w]
    px = np.abs(x + 0.5 - w / 2)
    py = np.abs(y + 0.5 - h / 2)
    side = w / 2 - px                                         # the two upright edges
    slant = (h / 2 - py - px * (h / 4) / (w / 2)) * np.cos(np.pi / 6)
    return np.minimum(side, slant)


def strokes(rng, fx, fy, grain, length, step, s):
    """Brush strokes: random specks smeared along the direction field (fx, fy)."""
    h, w = fx.shape
    specks = blur(rng.standard_normal((h, w)), grain * s)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    total = specks.copy()
    for sign in (1, -1):
        px, py = xx.copy(), yy.copy()
        for _ in range(length):
            sx, sy = sample(fx, py, px), sample(fy, py, px)
            px += sign * sx * step * s
            py += sign * sy * step * s
            total += sample(specks, py, px)
    total -= total.mean()
    return total / (total.std() + 1e-6)


def canvas(size, quality):
    """Work at a multiple of the final size. `s` scales lengths tuned for 1200 px."""
    w = size * quality
    h = int(round(size * 2 / np.sqrt(3))) * quality
    return w, h, w / 1200


def card(colour, halo, broad, rng, s, size, quality):
    """Fades the painting out raggedly into the card's rim and cuts the hexagon."""
    h, w = colour.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    inside = hex_distance(w, h)
    wobble = fbm(xx / w * 5.0 + 2.0, yy / w * 5.0 + 6.0, rng, 4) * 30 * s + broad * 5 * s
    colour = mix(colour, halo, smoothstep(150 * s, 62 * s, inside + wobble) * 0.85)
    fade = smoothstep(34 * s, 104 * s, inside + wobble)
    rim = flat(RIM, colour) * (1 + 0.018 * fbm(xx / w * 9, yy / w * 9, rng, 3)[..., None])
    colour = mix(rim, colour, fade)
    # A touch of paper tooth, the cut edge, then down to the final size.
    colour = colour * (1 + 0.020 * blur(rng.standard_normal((h, w)), 0.8 * s)[..., None])
    colour = mix(colour, flat(RIM_DARK, colour), smoothstep(2.2 * s, 0.0, inside) * 0.9)
    alpha = np.clip(inside / quality + 0.5, 0, 1)
    rgba = np.dstack([np.clip(colour, 0, 1), alpha])
    image = Image.fromarray((rgba * 255 + 0.5).astype(np.uint8), "RGBA")
    return image.resize((size, h // quality), Image.LANCZOS)


def blob(shape, cx, cy, rx, ry, angle, rng, wobble=0.12, edge=1.2):
    """A soft, slightly irregular oval. Returns where it lies, how much it covers each
    pixel there, and each pixel's place across it (-1…1 both ways, unturned)."""
    h, w = shape
    pad = max(rx, ry) * (1 + 2 * wobble) + 2 * edge + 2
    x0, x1 = int(max(0, cx - pad)), int(min(w, cx + pad + 1))
    y0, y1 = int(max(0, cy - pad)), int(min(h, cy + pad + 1))
    yy, xx = np.mgrid[y0:y1, x0:x1] + 0.5
    dx, dy = xx - cx, yy - cy
    ca, sa = np.cos(angle), np.sin(angle)
    u = (dx * ca + dy * sa) / rx
    v = (-dx * sa + dy * ca) / ry
    th = np.arctan2(v, u)
    p = rng.uniform(0, 2 * np.pi, 3)
    k = 1 + wobble * (0.6 * np.sin(2 * th + p[0]) + 0.5 * np.sin(3 * th + p[1]) + 0.3 * np.sin(5 * th + p[2]))
    cover = np.clip((k - np.hypot(u, v)) * min(rx, ry) / edge + 0.5, 0, 1)
    return (slice(y0, y1), slice(x0, x1)), cover, dx / max(rx, ry), dy / max(rx, ry)


def dab(colour, where, cover, paint, strength=1.0):
    colour[where] = mix(colour[where], np.broadcast_to(paint, colour[where].shape), cover * strength)


def line(shape, x0, y0, x1, y1, width, edge=1.0):
    """A straight stroke of the given width. Returns where it lies and its cover there."""
    h, w = shape
    pad = width + 2 * edge + 2
    xa, xb = int(max(0, min(x0, x1) - pad)), int(min(w, max(x0, x1) + pad + 1))
    ya, yb = int(max(0, min(y0, y1) - pad)), int(min(h, max(y0, y1) + pad + 1))
    yy, xx = np.mgrid[ya:yb, xa:xb] + 0.5
    dx, dy = x1 - x0, y1 - y0
    t = np.clip(((xx - x0) * dx + (yy - y0) * dy) / (dx * dx + dy * dy + 1e-9), 0, 1)
    d = np.hypot(xx - (x0 + t * dx), yy - (y0 + t * dy))
    return (slice(ya, yb), slice(xa, xb)), np.clip((width / 2 - d) / edge + 0.5, 0, 1)


def ramp(tone, *stops):
    """Colours blended along a tone: ramp(t, (0.2, dark), (0.5, mid), (0.8, light))."""
    out = np.broadcast_to(stops[0][1], tone.shape + (3,)).copy()
    for (t0, _), (t1, c1) in zip(stops, stops[1:]):
        out = mix(out, np.broadcast_to(c1, out.shape), smoothstep(t0, t1, tone))
    return out


def direction(fx, fy, sigma, towards=(1.0, 0.0), floor=0.0):
    """A smooth field of unit directions from (fx, fy). Where that is weaker than
    `floor` the strokes lean `towards` instead."""
    length = np.sqrt(fx * fx + fy * fy) + 1e-9
    keep = smoothstep(floor * 0.3, floor + 1e-6, length) if floor > 0 else 1.0
    fx = blur(fx / length * keep + towards[0] * (1 - keep) + towards[0] * 0.05, sigma)
    fy = blur(fy / length * keep + towards[1] * (1 - keep) + towards[1] * 0.05, sigma)
    length = np.sqrt(fx * fx + fy * fy) + 1e-9
    return fx / length, fy / length


def inside_card(x, y):
    """How far inside the hexagon a point (in final pixels, 600 wide) lies."""
    px, py = abs(x - 300), abs(y - 346.5)
    return min(300 - px, (346.5 - py - px * 0.5775) * 0.866)


# --- Mountains: a snowy range in indigo shadow ----------------------------------------

def paint_mountains(seed=7, size=600, quality=2):
    """A mountain range grown as a height map, seen from the south at an angle, lit low
    from the left, painted with strokes that run down its slopes."""
    haze_c = rgb(188, 180, 118)       # valley haze
    olive = rgb(150, 156, 92)         # the green of the low ground on the left
    mist = rgb(226, 218, 190)         # pale mist far away
    shadow_deep = rgb(38, 35, 66)     # indigo, faces turned from the light
    shadow_c = rgb(68, 63, 104)
    rock_mid = rgb(124, 118, 156)     # lavender rock
    rock_light = rgb(190, 185, 210)
    snow_c = rgb(248, 246, 239)
    far = rgb(196, 192, 204)          # lavender-grey air between the peaks

    rng = np.random.default_rng(seed)
    W, H, s = canvas(size, quality)

    # The land: a height map, one cell per work pixel across.
    ky, kh = 0.62, 0.78                     # how depth and height show on the picture
    rows = int(H / ky * 1.55)
    v, u = np.mgrid[0:rows, 0:W].astype(float)
    un, vn = u / W, v / W                   # in tile widths

    # Bend the ground a little so the crests do not follow the noise's grid.
    wx = un + 0.09 * fbm(un * 2.0 + 3.1, vn * 2.0 + 9.2, rng, 3)
    wy = vn + 0.09 * fbm(un * 2.0 - 7.7, vn * 2.0 + 1.4, rng, 3)

    # Where the range stands: a few big summits on one crest, running from the far
    # middle towards the near right; the left is lower, with haze in its valleys.
    v0 = rows / W * 0.50                    # depth of the tile's middle
    summits = [  # across, depth (relative to the middle), reach, height
        (0.48, -0.44, 0.190, 0.90),
        (0.74, -0.28, 0.180, 0.88),
        (0.33, -0.22, 0.160, 0.74),
        (0.60, -0.02, 0.210, 0.96),
        (0.82, 0.22, 0.170, 0.78),
        (0.44, 0.32, 0.180, 0.80),
        (0.68, 0.58, 0.170, 0.68),
        (0.22, 0.20, 0.130, 0.52),
        (0.36, 0.70, 0.130, 0.48),
        (0.14, -0.30, 0.110, 0.40),
    ]
    massif = np.zeros_like(un)
    for cx, cv, reach, tall in summits:
        d2 = ((wx - cx) ** 2 + ((wy - v0 - cv) * 0.80) ** 2) / reach ** 2
        massif = np.maximum(massif, tall * np.exp(-d2 * 0.9))
    foothills = np.exp(-(((wx - 0.5) / 0.56) ** 2 + ((wy - v0 - 0.08) / 0.85) ** 2) ** 1.6)

    crests = ridged(wx * 2.5 + 0.3, wy * 2.5 + 4.1, rng)
    height = (massif ** 1.25 * (0.34 + 1.06 * crests) + 0.12 * foothills * crests) * 400 * s
    height = blur(height, 1.2 * s)

    # Light: low from the left, so most faces fall into shadow.
    du = np.gradient(height, axis=1)
    dv = np.gradient(height, axis=0)
    light = np.array([-0.86, 0.12, 0.49])               # towards the light: (east, south, up)
    light = light / np.linalg.norm(light)
    nlen = np.sqrt(du * du + dv * dv + 1)
    lambert = (-du * light[0] - dv * light[1] + light[2]) / nlen

    # Shadows the peaks throw to the right.
    drop = light[2] / np.hypot(light[0], light[1])
    reach = np.copy(height)
    for x in range(1, W):
        reach[:, x] = np.maximum(reach[:, x], reach[:, x - 1] - drop)
    shadowed = smoothstep(3 * s, 48 * s, reach - height)
    tall = height / (height.max() + 1e-6)

    # Which cell shows at each pixel: the nearest one whose top reaches that high.
    lift = (H - (rows * ky)) / 2 + 128 * s
    top = v * ky - height * kh + lift
    nearest = np.minimum.accumulate(top[::-1], axis=0)[::-1]
    ys = np.arange(H) + 0.5
    rowmap = np.empty((H, W), dtype=np.int32)
    for x in range(W):
        rowmap[:, x] = np.searchsorted(nearest[:, x], ys, side="right") - 1
    sky = rowmap < 0
    rowmap = np.clip(rowmap, 0, rows - 1)
    cols = np.broadcast_to(np.arange(W), (H, W))

    def seen(field):
        return field[rowmap, cols]

    p_lambert, p_shadow, p_tall = seen(lambert), seen(shadowed), seen(tall)
    p_du, p_dv, p_height = seen(du), seen(dv), seen(height)

    # Strokes run the way water would run down the slope; sideways on flat ground.
    glen = np.sqrt(p_du ** 2 + p_dv ** 2) + 1e-6
    fx = -p_du / glen
    fy = (-p_dv / glen) * ky + glen * kh
    flen = np.sqrt(fx * fx + fy * fy) + 1e-6
    fx, fy = fx / flen, fy / flen
    steep = smoothstep(0.05, 0.30, glen)
    fx = fx * steep + (1 - steep)
    fy = fy * steep
    flen = np.sqrt(fx * fx + fy * fy) + 1e-6
    fx, fy = blur(fx / flen, 3 * s), blur(fy / flen, 3 * s)
    broad = strokes(rng, fx, fy, 3.0, 20, 2.6, s)
    fine = strokes(rng, fx, fy, 1.5, 16, 2.0, s)

    # How lit a face is, pushed towards a few clear tones the way a painter blocks them in.
    lit = smoothstep(0.20, 0.92, p_lambert + 0.09 * broad) * (1 - 0.86 * p_shadow)
    rock = mix(shadow_deep, shadow_c, smoothstep(0.02, 0.30, lit + 0.10 * broad))
    rock = mix(rock, rock_mid, smoothstep(0.24, 0.52, lit + 0.05 * fine))
    rock = mix(rock, rock_light, smoothstep(0.50, 0.80, lit))

    # Snow only where the light falls full, thicker higher up; rock shows through in streaks.
    snow = smoothstep(0.78, 1.06, lit + 0.46 * (p_tall - 0.50) + 0.16 * broad + 0.06 * fine)
    colour = mix(rock, snow_c, snow * 0.94)
    # In the shade, a little cold light picks out the ribs.
    ribs = smoothstep(0.7, 2.0, fine + 0.5 * broad) * (1 - smoothstep(0.15, 0.45, lit))
    colour = mix(colour, rock_mid, ribs * 0.50)
    # And dark streaks of rock run down through the snow.
    cracks = smoothstep(1.0, 2.2, -fine + 0.4 * broad) * smoothstep(0.45, 0.85, lit)
    colour = mix(colour, rock_mid, cracks * 0.50)
    # Air: the feet of the peaks pale towards the valley.
    colour = mix(colour, flat(far, colour), smoothstep(0.45, 0.05, p_tall) * 0.22)

    # Valleys sink into haze, greener and deeper on the left; far ground and sky are mist.
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    left = smoothstep(0.50, 0.10, xx / W + 0.06 * fbm(xx / W * 4, yy / W * 4, rng, 3))
    haze = mix(flat(haze_c, colour), flat(olive, colour), left * 0.75)
    haze = mix(haze, flat(mist, colour), smoothstep(0.50, 0.16, yy / H + 0.10 * fbm(xx / W * 3, yy / W * 3, rng, 3)))
    haze = haze * (1 + 0.06 * broad[..., None])
    ground = smoothstep((70 + 70 * left) * s, 16 * s, p_height + 12 * s * broad)
    colour = mix(colour, haze, ground * 0.96)
    colour[sky] = haze[sky]

    return card(colour, haze, broad, rng, s, size, quality)


# --- Pasture: a bright meadow with sheep ----------------------------------------------

def paint_pasture(seed=7, size=600, quality=2):
    """A rolling meadow seen from above: broad strokes of lime green, darker where the
    land folds away from the light, flocks of sheep, a few boulders and a small pond."""
    grass_light = rgb(180, 208, 88)
    grass = rgb(150, 190, 68)
    grass_deep = rgb(116, 162, 58)
    grass_shade = rgb(80, 126, 50)
    halo_c = rgb(204, 208, 104)       # the yellow-green the meadow pales to at its edge
    wool = rgb(240, 236, 214)
    wool_shade = rgb(176, 178, 150)
    face = rgb(58, 52, 46)
    stone_light = rgb(176, 176, 182)
    stone = rgb(112, 114, 128)
    stone_dark = rgb(58, 62, 78)
    water = rgb(138, 200, 232)
    water_light = rgb(214, 238, 246)
    water_deep = rgb(84, 156, 204)

    rng = np.random.default_rng(seed)
    W, H, s = canvas(size, quality)
    q = W / 600                                 # shapes below are placed in final pixels
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    un, vn = xx / W, yy / W

    # The lie of the land: soft swells, and one long fold running down from the top.
    land = 0.9 * fbm(un * 1.5 + 4.2, vn * 1.5 + 1.7, rng, 4)
    fold_line = un - (0.62 - 0.30 * (vn - 0.2)) + 0.05 * fbm(un * 3 + 8, vn * 3 + 2, rng, 3)
    land = land + 0.30 * np.exp(-(fold_line / 0.12) ** 2) * smoothstep(0.95, 0.25, vn)
    land = blur(land, 16 * s)
    gx = np.gradient(land, axis=1) * W
    gy = np.gradient(land, axis=0) * W
    shade = -(gx * -0.78 + gy * -0.62) * 0.085          # light from the upper left

    # Strokes follow the swells: along the slope's contour, leaning with a common hand.
    cx, cy = -gy, gx
    clen = np.sqrt(cx * cx + cy * cy) + 1e-6
    hand = (0.86, 0.50)
    pull = smoothstep(0.2, 1.6, clen)
    cx = cx / clen * np.sign(cx * hand[0] + cy * hand[1] + 1e-9)
    cy = cy / clen * np.sign(cx * hand[0] + cy * hand[1] + 1e-9)
    fx = blur(cx * pull * 0.35 + hand[0], 14 * s)
    fy = blur(cy * pull * 0.35 + hand[1], 14 * s)
    flen = np.sqrt(fx * fx + fy * fy) + 1e-6
    fx, fy = fx / flen, fy / flen
    broad = strokes(rng, fx, fy, 5.0, 30, 3.2, s)
    fine = strokes(rng, fx, fy, 2.0, 22, 2.4, s)

    # Grass: lime in the light, deeper green in the folds and towards the upper right.
    corner = smoothstep(0.15, 0.95, un - vn * 0.75 + 0.42) * 0.22
    tone = 0.56 + shade - corner + 0.10 * fbm(un * 2.4 + 9, vn * 2.4 + 3, rng, 3) + 0.040 * broad + 0.012 * fine
    colour = mix(flat(grass_shade, np.zeros((H, W, 3))), flat(grass_deep, np.zeros((H, W, 3))), smoothstep(0.02, 0.26, tone))
    colour = mix(colour, flat(grass, colour), smoothstep(0.22, 0.52, tone))
    colour = mix(colour, flat(grass_light, colour), smoothstep(0.50, 0.86, tone))

    def free(x, y, margin=84, token=142):
        """Clear of the card's rim and of the number token in the middle."""
        return inside_card(x, y) > margin and np.hypot(x - 300, y - 346.5) > token

    def scatter(count, cx, cy, spread_x, spread_y, gap, token=142):
        spots = []
        tries = 0
        while len(spots) < count and tries < 4000:
            tries += 1
            x, y = cx + rng.normal(0, spread_x), cy + rng.normal(0, spread_y)
            if free(x, y, token=token) and all(np.hypot(x - a, y - b) > gap for a, b in spots):
                spots.append((x, y))
        return spots

    # Darker tufts and hollows, dabbed here and there.
    for _ in range(46):
        x, y = rng.uniform(60, 540), rng.uniform(80, 610)
        if inside_card(x, y) < 70:
            continue
        r = rng.uniform(5, 13)
        where, cover, _, _ = blob((H, W), x * q, y * q, r * 1.6 * q, r * 0.7 * q, rng.uniform(0.2, 0.9), rng, 0.3, 5 * q)
        dab(colour, where, cover, grass_deep, rng.uniform(0.16, 0.34))

    # Boulders on the left, with the shadows they throw to the lower right.
    boulders = [(148, 296, 18, 13), (180, 240, 13, 10), (122, 358, 15, 11), (196, 330, 8, 6), (454, 448, 11, 8)]
    for x, y, rx, ry in boulders:
        turn = rng.uniform(-0.5, 0.5)
        where, cover, _, _ = blob((H, W), (x + rx * 0.45) * q, (y + ry * 0.55) * q, rx * 1.15 * q, ry * 1.0 * q, turn, rng, 0.18, 4 * q)
        dab(colour, where, cover, grass_shade * 0.66, 0.80)
    for x, y, rx, ry in boulders:
        turn = rng.uniform(-0.5, 0.5)
        where, cover, dx, dy = blob((H, W), x * q, y * q, rx * q, ry * q, turn, rng, 0.20, 1.4 * q)
        side = np.clip((dx * 0.75 + dy * 0.66) * 0.9 + 0.45, 0, 1)        # 0 lit … 1 dark
        paint = mix(mix(flat(stone_light, colour[where]), flat(stone, colour[where]), smoothstep(0.15, 0.55, side)),
                    flat(stone_dark, colour[where]), smoothstep(0.55, 0.95, side))
        colour[where] = mix(colour[where], paint, cover)

    # A small pond near the bottom: a dark bank, pale water, a lighter gleam.
    px, py = 356, 548
    where, cover, _, _ = blob((H, W), (px - 1.5) * q, (py - 2) * q, 16 * q, 31 * q, 0.16, rng, 0.14, 3 * q)
    dab(colour, where, cover, grass_shade, 0.80)
    where, cover, dx, dy = blob((H, W), px * q, py * q, 13 * q, 28 * q, 0.16, rng, 0.14, 1.6 * q)
    depth = np.clip(0.5 + dy * 0.55 + dx * 0.3, 0, 1)
    paint = mix(flat(water_light, colour[where]), flat(water, colour[where]), smoothstep(0.05, 0.50, depth))
    paint = mix(paint, flat(water_deep, colour[where]), smoothstep(0.62, 1.0, depth))
    colour[where] = mix(colour[where], paint, cover)

    # Sheep: a large flock on the upper right, a small one lower left, a few strays.
    flocks = [
        (13, 424, 182, 44, 40, 21, rng.uniform(-0.5, 0.2)),
        (6, 214, 512, 34, 26, 22, rng.uniform(-0.3, 0.6)),
        (2, 458, 500, 16, 12, 22, rng.uniform(-0.6, 0.6)),
        (1, 292, 152, 6, 6, 22, rng.uniform(-0.6, 0.6)),
    ]
    sheep = []
    for count, cx_, cy_, sx_, sy_, gap, heading in flocks:
        for x, y in scatter(count, cx_, cy_, sx_, sy_, gap):
            sheep.append((x, y, heading + rng.normal(0, 0.45), rng.uniform(0.9, 1.12)))
    sheep.sort(key=lambda item: item[1])
    for x, y, turn, big in sheep:                       # shadows first, under every body
        where, cover, _, _ = blob((H, W), (x + 3.4) * q, (y + 4.2) * q, 8.6 * big * q, 5.6 * big * q, turn, rng, 0.10, 3.2 * q)
        dab(colour, where, cover, grass_shade * 0.62, 0.78)
    for x, y, turn, big in sheep:
        flip = rng.choice([-1, 1])
        hx, hy = x + flip * np.cos(turn) * 7.6 * big, y + flip * np.sin(turn) * 7.6 * big
        where, cover, dx, dy = blob((H, W), x * q, y * q, 7.8 * big * q, 5.4 * big * q, turn, rng, 0.14, 1.3 * q)
        side = smoothstep(0.05, 0.95, (dx * 0.6 + dy * 0.8) * 0.8 + 0.42)
        paint = mix(flat(wool, colour[where]), flat(wool_shade, colour[where]), side)
        colour[where] = mix(colour[where], paint, cover)
        where, cover, _, _ = blob((H, W), hx * q, hy * q, 3.0 * big * q, 2.5 * big * q, turn, rng, 0.08, 1.1 * q)
        dab(colour, where, cover, face, 0.95)

    # The brush shows over everything a little.
    colour = colour * (1 + 0.018 * broad[..., None] + 0.010 * fine[..., None])

    halo = flat(halo_c, colour) * (1 + 0.05 * broad[..., None])
    return card(colour, halo, broad, rng, s, size, quality)


# --- Desert: pale dunes and a few dead shrubs -----------------------------------------

def paint_desert(seed=7, size=600, quality=2):
    """Sand seen from above: long soft dunes whose lee sides fall into a grey-olive
    shadow, strokes running along their crests, and a few dry shrubs."""
    sand_light = rgb(246, 232, 170)
    sand = rgb(232, 212, 144)
    sand_shade = rgb(206, 186, 124)
    dusk = rgb(162, 154, 116)
    twig = rgb(72, 56, 52)
    halo_c = rgb(238, 224, 156)

    rng = np.random.default_rng(seed)
    W, H, s = canvas(size, quality)
    q = W / 600
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    un, vn = xx / W, yy / W

    # Dunes: a long rise towards the right, then a short drop; they swell and die away.
    bend = fbm(un * 1.2 + 5.0, vn * 1.2 + 2.0, rng, 3)
    phase = (un * 0.95 + vn * 0.30) * 2.5 + 0.80 * bend + 0.35
    f = phase - np.floor(phase)
    crest = np.where(f < 0.72, f / 0.72, (1 - f) / 0.28)
    swell = smoothstep(-0.45, 0.35, fbm(un * 1.6 + 8.0, vn * 1.6 + 4.0, rng, 3))
    land = blur(crest * (0.30 + 0.70 * swell), 10 * s) + 0.22 * fbm(un * 2.4 + 1.0, vn * 2.4 + 7.0, rng, 4)
    gx = np.gradient(land, axis=1) * W
    gy = np.gradient(land, axis=0) * W
    shade = (0.80 * gx + 0.45 * gy) * 0.040             # light from the upper left

    # Strokes run along the crests.
    px_ = np.gradient(blur(phase, 12 * s), axis=1)
    py_ = np.gradient(blur(phase, 12 * s), axis=0)
    fx, fy = direction(-py_, px_, 10 * s, towards=(-0.35, 0.94))
    broad = strokes(rng, fx, fy, 5.0, 30, 3.2, s)
    fine = strokes(rng, fx, fy, 2.0, 22, 2.4, s)

    tone = 0.63 + shade * 1.15 + 0.06 * fbm(un * 2.0 + 3.0, vn * 2.0 + 9.0, rng, 3) + 0.030 * broad + 0.010 * fine
    colour = ramp(tone, (0.0, dusk), (0.34, sand_shade), (0.58, sand), (0.90, sand_light))

    # Dry shrubs: a fan of thin branches from one root, and the smudge of its shadow.
    def shrub(x, y, tall, lean):
        where, cover, _, _ = blob((H, W), (x + tall * 0.25) * q, (y + tall * 0.10) * q, tall * 0.62 * q, tall * 0.20 * q, 0.1, rng, 0.2, 4 * q)
        dab(colour, where, cover, dusk * 0.92, 0.55)
        count = int(rng.integers(5, 8))
        for i in range(count):
            a1 = -np.pi / 2 + lean + (i / (count - 1) - 0.5) * 2.5 + rng.normal(0, 0.12)
            reach = tall * rng.uniform(0.60, 1.0)
            mx, my = x + np.cos(a1) * reach * 0.55, y + np.sin(a1) * reach * 0.55
            a2 = a1 + rng.normal(0, 0.45)
            ex, ey = mx + np.cos(a2) * reach * 0.45, my + np.sin(a2) * reach * 0.45
            a3 = a1 + rng.choice([-1, 1]) * rng.uniform(0.5, 0.9)
            tx, ty = mx + np.cos(a3) * reach * 0.32, my + np.sin(a3) * reach * 0.32
            for x0, y0, x1, y1, wide in ((x, y, mx, my, 1.7), (mx, my, ex, ey, 1.2), (mx, my, tx, ty, 1.0)):
                where, cover = line((H, W), x0 * q, y0 * q, x1 * q, y1 * q, wide * q, 0.9 * q)
                dab(colour, where, cover, twig, 0.88)

    for x, y, tall in ((246, 140, 27), (392, 212, 15), (424, 272, 16), (470, 326, 27), (192, 352, 15), (250, 428, 30), (366, 506, 19), (142, 262, 13)):
        shrub(x + rng.normal(0, 4), y + rng.normal(0, 4), tall, rng.normal(0, 0.25))

    colour = colour * (1 + 0.012 * broad[..., None])
    halo = flat(halo_c, colour) * (1 + 0.03 * broad[..., None])
    return card(colour, halo, broad, rng, s, size, quality)


# --- Hills: clay country with brickworks ----------------------------------------------

def paint_hills(seed=7, size=600, quality=2):
    """Ochre and orange clay hills in rough, furry strokes, a dark dug-out hollow winding
    through them, and three small brickworks: drying racks of pale timber, stacked bricks."""
    ochre_light = rgb(234, 198, 130)
    ochre = rgb(212, 152, 80)
    clay = rgb(180, 108, 56)
    umber = rgb(126, 82, 54)
    dark = rgb(84, 56, 44)
    timber = rgb(236, 220, 178)
    timber_shade = rgb(156, 126, 90)
    brick = rgb(176, 82, 48)
    brick_light = rgb(220, 134, 82)
    halo_c = rgb(236, 206, 128)

    rng = np.random.default_rng(seed)
    W, H, s = canvas(size, quality)
    q = W / 600
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    un, vn = xx / W, yy / W

    wu = un + 0.05 * fbm(un * 2.5 + 1.0, vn * 2.5 + 6.0, rng, 3)
    wv = vn + 0.05 * fbm(un * 2.5 + 7.0, vn * 2.5 + 2.0, rng, 3)
    swells = fbm(un * 1.9 + 3.3, vn * 1.9 + 8.1, rng, 4)
    # The hollow: a band across the middle that turns down into a pit near the bottom.
    band = np.exp(-((wv - 0.60 - 0.16 * (wu - 0.40)) / 0.105) ** 2) * smoothstep(0.06, 0.30, wu) * smoothstep(0.90, 0.56, wu)
    pit = np.exp(-(((wu - 0.53) / 0.17) ** 2 + ((wv - 0.86) / 0.15) ** 2))
    notch = 0.6 * np.exp(-(((wu - 0.72) / 0.10) ** 2 + ((wv - 0.36) / 0.09) ** 2))
    hollow = np.maximum(np.maximum(band, pit), notch)
    land = blur(0.55 * swells - 0.95 * hollow, 8 * s)
    gx = np.gradient(land, axis=1) * W
    gy = np.gradient(land, axis=0) * W
    shade = (0.78 * gx + 0.62 * gy) * 0.050

    # Short strokes in a wandering direction give the earth its rough fur.
    sweep = 1.05 + 1.15 * fbm(un * 1.3 + 6.0, vn * 1.3 + 2.5, rng, 2)      # the brush wanders
    fx, fy = np.cos(sweep), np.sin(sweep)
    broad = strokes(rng, fx, fy, 3.6, 12, 2.6, s)
    fine = strokes(rng, fx, fy, 1.6, 9, 2.0, s)

    tone = 0.64 + 0.26 * swells - 0.40 * hollow + shade * 0.8 + 0.060 * broad + 0.028 * fine
    colour = ramp(tone, (0.00, dark), (0.22, umber), (0.44, clay), (0.64, ochre), (0.94, ochre_light))

    def rack(x, y, turn, big):
        """A drying rack: pale poles leaning in a row over dark ground, bricks beside it."""
        ax, ay = np.cos(turn), np.sin(turn)                 # along the row
        bx, by = -ay, ax                                    # across it
        where, cover, _, _ = blob((H, W), (x + 7 * big) * q, (y + 9 * big) * q, 34 * big * q, 17 * big * q, turn, rng, 0.2, 6 * q)
        dab(colour, where, cover, dark, 0.72)
        where, cover, _, _ = blob((H, W), x * q, y * q, 31 * big * q, 15 * big * q, turn, rng, 0.22, 7 * q)
        dab(colour, where, cover, dark * 0.9, 0.74)
        for off in (-7.5, 6.5):                             # the rails the poles rest on
            x0, y0 = x - ax * 27 * big + bx * off * big, y - ay * 27 * big + by * off * big
            x1, y1 = x + ax * 27 * big + bx * off * big, y + ay * 27 * big + by * off * big
            where, cover = line((H, W), x0 * q, y0 * q, x1 * q, y1 * q, 1.8 * q, 0.9 * q)
            dab(colour, where, cover, timber_shade, 0.9)
        poles = 8
        for i in range(poles):
            along = (i / (poles - 1) - 0.5) * 50 * big + rng.normal(0, 1.0)
            lean = rng.normal(3.5, 1.2) * big
            x0, y0 = x + ax * along - bx * 13 * big, y + ay * along - by * 13 * big
            x1, y1 = x + ax * (along + lean) + bx * 12 * big, y + ay * (along + lean) + by * 12 * big
            where, cover = line((H, W), x0 * q, y0 * q, x1 * q, y1 * q, 2.1 * q, 0.9 * q)
            dab(colour, where, cover, timber if i % 3 else timber_shade, 0.95)
        # Bricks stacked at one end.
        sx, sy = x + ax * 40 * big + bx * 4 * big, y + ay * 40 * big + by * 4 * big
        for row in range(2):
            for col in range(3):
                cx_, cy_ = sx + ax * col * 7.2 * big + bx * row * 6.2 * big, sy + ay * col * 7.2 * big + by * row * 6.2 * big
                where, cover, _, _ = blob((H, W), (cx_ + 1.6) * q, (cy_ + 2.0) * q, 3.8 * big * q, 2.9 * big * q, turn, rng, 0.03, 1.4 * q)
                dab(colour, where, cover, dark, 0.75)
                where, cover, dx, dy = blob((H, W), cx_ * q, cy_ * q, 3.5 * big * q, 2.6 * big * q, turn, rng, 0.03, 0.9 * q)
                paint = mix(flat(brick_light, colour[where]), flat(brick, colour[where]), smoothstep(-0.3, 0.5, dx * 0.6 + dy * 0.8))
                colour[where] = mix(colour[where], paint, cover)

    rack(262, 150, 0.42, 1.30)
    rack(452, 322, 0.12, 1.05)
    rack(290, 546, -0.10, 1.20)

    colour = colour * (1 + 0.020 * broad[..., None])
    halo = flat(halo_c, colour) * (1 + 0.05 * broad[..., None])
    return card(colour, halo, broad, rng, s, size, quality)


# --- Fields: standing wheat and stubble with sheaves ----------------------------------

def paint_fields(seed=7, size=600, quality=2):
    """Farmland on a slant: two blocks of standing wheat, bright and tall enough to show
    their sides, and brown stubble between them where the sheaves stand in rows."""
    wheat_light = rgb(250, 226, 100)
    wheat = rgb(238, 198, 62)
    wheat_deep = rgb(208, 160, 44)
    wall = rgb(160, 116, 44)
    wall_dark = rgb(100, 72, 38)
    soil_light = rgb(184, 142, 88)
    soil = rgb(146, 104, 64)
    soil_dark = rgb(96, 66, 46)
    meadow = rgb(178, 190, 86)
    meadow_deep = rgb(140, 162, 70)
    sheaf_c = rgb(246, 212, 96)
    sheaf_shade = rgb(188, 140, 50)
    halo_c = rgb(222, 214, 118)

    rng = np.random.default_rng(seed)
    W, H, s = canvas(size, quality)
    q = W / 600
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    un, vn = xx / W, yy / W

    # The farm's own directions: `a` along the furrows (down to the right), `b` across.
    ca, sa = np.cos(np.radians(55)), np.sin(np.radians(55))
    X, Y = xx / q - 300, yy / q - 346.5
    a = X * ca + Y * sa + 5 * fbm(un * 3 + 2.0, vn * 3 + 5.0, rng, 3)
    b = X * sa - Y * ca + 5 * fbm(un * 3 + 9.0, vn * 3 + 1.0, rng, 3)

    def box(a_, b_, a0, a1, b0, b1, e=1.5):
        return (smoothstep(a0 - e, a0 + e, a_) * smoothstep(a1 + e, a1 - e, a_)
                * smoothstep(b0 - e, b0 + e, b_) * smoothstep(b1 + e, b1 - e, b_))

    fx, fy = np.full((H, W), ca), np.full((H, W), sa)
    broad = strokes(rng, fx, fy, 3.2, 26, 3.0, s)
    fine = strokes(rng, fx, fy, 1.3, 20, 2.2, s)
    speck = blur(rng.standard_normal((H, W)), 1.4 * s)
    speck = speck / speck.std()

    # Meadow all round, soil where the farm is.
    tone = 0.55 + 0.22 * fbm(un * 2.2 + 4.0, vn * 2.2 + 8.0, rng, 3) + 0.03 * broad
    colour = ramp(tone, (0.2, meadow_deep), (0.7, meadow))
    furrow = np.sin(b * 2 * np.pi / 10.5 + 0.8 * fbm(un * 5, vn * 5, rng, 2))
    tone = 0.50 + 0.26 * furrow + 0.10 * broad + 0.05 * fine + 0.12 * fbm(un * 2.6 + 6.0, vn * 2.6 + 3.0, rng, 3)
    earth = ramp(tone, (0.10, soil_dark), (0.48, soil), (0.90, soil_light))
    farm = box(a, b, -236, 236, -226, 226, 16)
    colour = mix(colour, earth, farm)

    blocks = [(-72, 206, -214, -62), (-206, 72, 30, 214)]
    tall = 15.0                                         # how far the wheat stands up, in pixels

    def footprint(lift):
        """The blocks' outline, as seen `lift` pixels above the ground."""
        a_, b_ = a + lift * sa, b - lift * ca
        return np.clip(sum(box(a_, b_, *blk) for blk in blocks), 0, 1)

    # Their shadow on the ground, down to the left.
    a_, b_ = a + 2 * sa + 9 * ca, b - 2 * ca + 9 * sa
    shadow = blur(np.clip(sum(box(a_, b_, *blk) for blk in blocks), 0, 1), 5 * s)
    colour = mix(colour, colour * 0.52, shadow * 0.85)

    base, middle, top = footprint(0), footprint(tall / 2), footprint(tall)
    sides = np.clip(np.maximum(np.maximum(base, middle), top), 0, 1)
    streak = strokes(rng, np.zeros((H, W)), np.ones((H, W)), 1.0, 10, 1.6, s)
    side_colour = ramp(0.5 + 0.30 * streak, (0.1, wall_dark), (0.9, wall))
    colour = mix(colour, side_colour, sides)

    rows = np.sin((b - tall * ca) * 2 * np.pi / 6.5)
    tone = (0.56 + 0.15 * rows + 0.10 * speck + 0.08 * broad + 0.05 * fine
            + 0.14 * fbm(un * 2.4 + 2.0, vn * 2.4 + 6.0, rng, 3))
    grain = ramp(tone, (0.12, wheat_deep), (0.50, wheat), (0.88, wheat_light))
    colour = mix(colour, grain, top)

    # Sheaves in rows on the stubble: two fans of straw tied in the middle.
    spots = []
    for b_row, a_from, a_to in ((-38, -210, 215), (4, -215, 210), (-112, -205, -92), (-164, -190, -92),
                                (78, 96, 206), (128, 96, 200), (178, 96, 180)):
        at = a_from + rng.uniform(0, 14)
        while at < a_to:
            a_s, b_s = at + rng.normal(0, 2.5), b_row + rng.normal(0, 2.5)
            x, y = 300 + a_s * ca + b_s * sa, 346.5 + a_s * sa - b_s * ca
            if inside_card(x, y) > 74:
                spots.append((x, y))
            at += rng.uniform(30, 40)
    spots.sort(key=lambda item: item[1])
    for x, y in spots:
        where, cover, _, _ = blob((H, W), (x - 3.5) * q, (y + 4.5) * q, 10 * q, 5 * q, 0.2, rng, 0.15, 3 * q)
        dab(colour, where, cover, soil_dark * 0.8, 0.70)
    for x, y in spots:
        turn = np.radians(55) + np.pi / 2 + rng.normal(0, 0.35)
        for side in (-1, 1):
            cx_, cy_ = x + side * np.cos(turn) * 5.2, y + side * np.sin(turn) * 5.2
            where, cover, dx, dy = blob((H, W), cx_ * q, cy_ * q, 6.4 * q, 4.4 * q, turn, rng, 0.18, 1.2 * q)
            paint = mix(flat(sheaf_c, colour[where]), flat(sheaf_shade, colour[where]), smoothstep(-0.2, 0.7, dy * 0.9 - dx * 0.3))
            colour[where] = mix(colour[where], paint, cover)
        where, cover, _, _ = blob((H, W), x * q, y * q, 1.7 * q, 3.4 * q, turn, rng, 0.05, 0.9 * q)
        dab(colour, where, cover, soil_dark, 0.9)

    colour = colour * (1 + 0.012 * broad[..., None])
    halo = flat(halo_c, colour) * (1 + 0.04 * broad[..., None])
    return card(colour, halo, broad, rng, s, size, quality)


# --- Forest: a canopy of crowns round a glade -----------------------------------------

def paint_forest(seed=7, size=600, quality=2):
    """Woodland seen from above and a little from the south: leafy crowns dabbed in from
    dark to sunlit, a stand of firs, a tree or two already turning, and a bright glade."""
    floor = rgb(36, 70, 40)
    glade_c = rgb(160, 186, 86)
    glade_shade = rgb(108, 152, 62)
    leaf_dark = rgb(20, 48, 34)
    leaf_deep = rgb(32, 72, 40)
    leaf = rgb(54, 104, 46)
    leaf_light = rgb(96, 146, 56)
    leaf_sun = rgb(156, 190, 88)
    fir_dark = rgb(14, 42, 44)
    fir = rgb(28, 74, 66)
    fir_light = rgb(78, 132, 108)
    rust_dark = rgb(112, 66, 36)
    rust = rgb(172, 118, 58)
    rust_light = rgb(228, 172, 92)
    bark = rgb(190, 174, 134)
    halo_c = rgb(208, 210, 118)

    rng = np.random.default_rng(seed)
    W, H, s = canvas(size, quality)
    q = W / 600
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    un, vn = xx / W, yy / W

    def glade_at(x, y):
        """1 in the glade (and the path leading out of it), 0 under the trees."""
        dx, dy = x - 268, y - 372
        u = (dx * 0.88 - dy * 0.47) / 80
        v = (dx * 0.47 + dy * 0.88) / 44
        ring = np.exp(-(u * u + v * v) ** 1.5)
        dx, dy = x - 176, y - 478
        return np.maximum(ring, 0.9 * np.exp(-((dx * 0.7 + dy * 0.7) / 26) ** 2 - ((dx * 0.7 - dy * 0.7) / 70) ** 2))

    grain = fbm(un * 6 + 1.0, vn * 6 + 4.0, rng, 4)
    broad = blur(rng.standard_normal((H, W)), 5 * s)
    broad = broad / broad.std()
    depth = hex_distance(W, H) / q                          # pixels inside the card, final size
    open_ground = np.maximum(glade_at(xx / q, yy / q), smoothstep(120, 70, depth + 14 * grain))
    grass = ramp(0.5 + 0.5 * grain + 0.08 * broad, (0.2, glade_shade), (0.8, glade_c))
    colour = mix(flat(floor, grass) * (1 + 0.10 * grain[..., None]), grass, np.clip(open_ground, 0, 1))

    # Where the trees stand: close together, none in the glade.
    trees = []
    tries = 0
    while tries < 9000:
        tries += 1
        x, y = rng.uniform(40, 560), rng.uniform(50, 645)
        if inside_card(x, y) < 66 or glade_at(x, y) > 0.50:
            continue
        r = rng.uniform(21, 32) + 10 * rng.random() ** 3
        if all(np.hypot(x - tx, y - ty) > (r + tr) * 0.64 for tx, ty, tr, _ in trees):
            near_firs = np.hypot(x - 432, y - 172) < 86
            kind = "fir" if rng.random() < (0.70 if near_firs else 0.05) else "leaf"
            trees.append((x, y, r, kind))
    # A couple already turning, as in any wood.
    turning = sorted(range(len(trees)), key=lambda i: min(np.hypot(trees[i][0] - 222, trees[i][1] - 168),
                                                         np.hypot(trees[i][0] - 384, trees[i][1] - 196),
                                                         np.hypot(trees[i][0] - 150, trees[i][1] - 420)))[:3]
    trees = [(x, y, r, "rust" if i in turning and kind == "leaf" else kind) for i, (x, y, r, kind) in enumerate(trees)]
    trees.sort(key=lambda item: item[1])

    for x, y, r, kind in trees:                             # shadows on the ground first
        where, cover, _, _ = blob((H, W), (x + r * 0.35) * q, (y + r * 0.62) * q, r * 1.0 * q, r * 0.72 * q, 0.3, rng, 0.2, 6 * q)
        dab(colour, where, cover, leaf_dark * 0.7, 0.74)

    def crown(x, y, r, darkest, deep, mid, light, sun):
        where, cover = line((H, W), x * q, (y + r * 0.5) * q, (x + rng.normal(0, 2)) * q, (y + r * 1.25) * q, 2.4 * q, 1.0 * q)
        dab(colour, where, cover, bark, 0.85)
        where, cover, _, _ = blob((H, W), x * q, y * q, r * q, r * 0.92 * q, rng.uniform(0, 3), rng, 0.22, 2.4 * q)
        dab(colour, where, cover, deep, 1.0)
        for _ in range(5):                                  # depth, low and to the right
            ox, oy = rng.normal(0.30, 0.28) * r, rng.normal(0.38, 0.26) * r
            where, cover, _, _ = blob((H, W), (x + ox) * q, (y + oy) * q, r * 0.36 * q, r * 0.30 * q, rng.uniform(0, 3), rng, 0.3, 3 * q)
            dab(colour, where, cover, darkest, 0.70)
        for _ in range(8):                                  # the body of the foliage
            ox, oy = rng.normal(-0.14, 0.34) * r, rng.normal(-0.16, 0.32) * r
            where, cover, _, _ = blob((H, W), (x + ox) * q, (y + oy) * q, r * 0.34 * q, r * 0.27 * q, rng.uniform(0, 3), rng, 0.3, 2.4 * q)
            dab(colour, where, cover, mid, 0.78)
        for _ in range(6):                                  # clumps catching the light
            ox, oy = rng.normal(-0.26, 0.30) * r, rng.normal(-0.30, 0.28) * r
            where, cover, _, _ = blob((H, W), (x + ox) * q, (y + oy) * q, r * 0.24 * q, r * 0.19 * q, rng.uniform(0, 3), rng, 0.3, 2.0 * q)
            dab(colour, where, cover, light, 0.72)
        for _ in range(4):                                  # and the brightest leaves on top
            ox, oy = rng.normal(-0.34, 0.26) * r, rng.normal(-0.40, 0.24) * r
            where, cover, _, _ = blob((H, W), (x + ox) * q, (y + oy) * q, r * 0.13 * q, r * 0.10 * q, rng.uniform(0, 3), rng, 0.3, 1.4 * q)
            dab(colour, where, cover, sun, 0.66)

    def fir_tree(x, y, r):
        """A fir leaning away from the viewer: tiers narrowing to a point above its foot."""
        height, tiers = r * 2.7, 6
        for i in range(tiers):
            t = i / (tiers - 1)
            cy_ = y + r * 0.5 - t * height
            half = r * 0.86 * (1 - 0.86 * t)
            where, cover, _, _ = blob((H, W), x * q, cy_ * q, half * q, max(half * 0.62, r * 0.20) * q, 0, rng, 0.22, 1.8 * q)
            dab(colour, where, cover, fir_dark if i % 2 == 0 else fir, 0.96)
            where, cover, _, _ = blob((H, W), (x - half * 0.36) * q, (cy_ - half * 0.14) * q, half * 0.46 * q, max(half * 0.30, r * 0.10) * q, -0.3, rng, 0.25, 1.8 * q)
            dab(colour, where, cover, fir_light, 0.62)

    for x, y, r, kind in trees:
        warm = rng.uniform(-1, 1)                           # each tree its own green
        tint = np.array([22, 8, -12]) / 255 * warm
        glow = rng.uniform(0.72, 1.14)
        if kind == "fir":
            fir_tree(x, y, r * 1.05)
        elif kind == "rust":
            crown(x, y, r * 0.9, rust_dark * 0.8, rust_dark, rust, rust_light, rust_light * 1.06)
        else:
            crown(x, y, r, leaf_dark + tint * 0.3, (leaf_deep + tint * 0.5) * glow, (leaf + tint) * glow, (leaf_light + tint) * glow, (leaf_sun + tint) * glow)

    colour = np.dstack([blur(colour[..., c], 0.7 * s) for c in range(3)])
    halo = flat(halo_c, colour) * (1 + 0.03 * broad[..., None])
    return card(colour, halo, broad, rng, s, size, quality)


# --- Sea: painted water that repeats without a seam -----------------------------------

def blur_wrap(field, sigma):
    """Gaussian blur that wraps round the edges, so the result still repeats."""
    h, w = field.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.rfftfreq(w)[None, :]
    transfer = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.fft.irfft2(np.fft.rfft2(field) * transfer, s=field.shape)


def sample_wrap(field, y, x):
    """The field's value at fractional positions, wrapping round the edges."""
    h, w = field.shape
    x0, y0 = np.floor(x).astype(np.intp), np.floor(y).astype(np.intp)
    tx, ty = x - x0, y - y0
    x0, y0 = x0 % w, y0 % h
    x1, y1 = (x0 + 1) % w, (y0 + 1) % h
    a, b = field[y0, x0], field[y0, x1]
    c, d = field[y1, x0], field[y1, x1]
    return (a + (b - a) * tx) * (1 - ty) + (c + (d - c) * tx) * ty


def perlin_wrap(x, y, rng, period):
    """Gradient noise that repeats every `period` lattice cells both ways."""
    perm = rng.permutation(256)
    perm = np.concatenate([perm, perm])
    angles = rng.uniform(0, 2 * np.pi, 256)
    gx, gy = np.cos(angles), np.sin(angles)
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    xf, yf = x - xi, y - yi

    def corner(ix, iy, dx, dy):
        g = perm[perm[ix % period] + iy % period]
        return gx[g] * dx + gy[g] * dy

    u = xf * xf * xf * (xf * (xf * 6 - 15) + 10)
    v = yf * yf * yf * (yf * (yf * 6 - 15) + 10)
    a = corner(xi, yi, xf, yf)
    b = corner(xi + 1, yi, xf - 1, yf)
    c = corner(xi, yi + 1, xf, yf - 1)
    d = corner(xi + 1, yi + 1, xf - 1, yf - 1)
    return (a + u * (b - a) + v * (c + u * (d - c) - (a + u * (b - a)))) * 1.5


def fbm_wrap(u, v, rng, base, octaves=4, gain=0.5, stretch=1):
    """Fractal noise over the unit square (u, v in 0…1) that repeats at its edges.
    `stretch` packs more cells across than down, for long horizontal swells."""
    total, amp, norm = 0.0, 1.0, 0.0
    across, down = base * stretch, base
    for _ in range(octaves):
        total = total + amp * perlin_wrap(u * across, v * down, rng, max(across, down))
        norm += amp
        amp *= gain
        across, down = across * 2, down * 2
    return total / norm


def strokes_wrap(rng, fx, fy, grain, length, step, s):
    """Brush strokes like `strokes`, on a surface that repeats."""
    h, w = fx.shape
    specks = blur_wrap(rng.standard_normal((h, w)), grain * s)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    total = specks.copy()
    for sign in (1, -1):
        px, py = xx.copy(), yy.copy()
        for _ in range(length):
            sx, sy = sample_wrap(fx, py, px), sample_wrap(fy, py, px)
            px += sign * sx * step * s
            py += sign * sy * step * s
            total += sample_wrap(specks, py, px)
    total -= total.mean()
    return total / (total.std() + 1e-6)


def paint_sea(seed=7, size=1024, quality=1):
    """Open water in long, nearly level strokes of blue, darker and lighter swells
    drifting through it and the odd fleck of white where a wave catches the light.
    The app shows one square about two tiles wide and repeats it."""
    deep = rgb(36, 104, 180)
    blue = rgb(50, 130, 204)
    light = rgb(80, 158, 222)
    glint = rgb(140, 194, 238)

    rng = np.random.default_rng(seed)
    n = size * quality
    s = n / 1024
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    u, v = xx / n, yy / n

    # The brush runs nearly level, rocking gently with the swell.
    angle = 0.30 * fbm_wrap(u, v, rng, 3, 3)
    fx, fy = np.cos(angle), np.sin(angle)
    broad = strokes_wrap(rng, fx, fy, 4.5, 20, 3.2, s)
    fine = strokes_wrap(rng, fx, fy, 1.7, 14, 2.4, s)

    # Gentle swells only: strong patches would show the square repeating.
    swell = fbm_wrap(u, v, rng, 3, 4, stretch=2)
    tone = 0.50 + 0.15 * swell + 0.085 * broad + 0.035 * fine
    colour = ramp(tone, (0.10, deep), (0.42, blue), (0.70, light), (1.00, glint))
    flecks = smoothstep(2.6, 3.6, fine + 0.5 * broad)
    colour = mix(colour, flat(rgb(236, 246, 252), colour), flecks * 0.35)

    image = Image.fromarray((np.clip(colour, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    return image.resize((size, size), Image.LANCZOS) if quality > 1 else image


PAINTERS = {"mountains": paint_mountains, "pasture": paint_pasture, "desert": paint_desert,
            "hills": paint_hills, "fields": paint_fields, "forest": paint_forest,
            "sea": paint_sea}

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("terrain", choices=sorted(PAINTERS))
    parser.add_argument("output")
    parser.add_argument("--seed", type=int, default=7)
    parser.add_argument("--size", type=int, default=600, help="width in pixels (height follows)")
    args = parser.parse_args()
    if args.terrain == "sea":
        paint_sea(args.seed, 1024 if args.size == 600 else args.size).save(args.output, quality=90)
    else:
        PAINTERS[args.terrain](args.seed, args.size).save(args.output)
    print("wrote", args.output)
