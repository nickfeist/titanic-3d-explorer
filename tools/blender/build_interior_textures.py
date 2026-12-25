"""Generate the woven, tiled and mineral finishes of the Milestone 2C rooms.

  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_interior_textures.py [-- name ...]

Every map tiles, and is square in metres unless noted. SIZES gives the width of
one repeat. The kit lays U along the grain at 2.3 m and V across it at 1.16 m,
so MaterialEnhancer sets repeat = (2.3 / size, 1.16 / size).

To keep repeats from showing across a wide room, a pattern may only have
regular figures and fine noise. It must not have one-off marks, stains or
large light and dark areas, because the eye finds those first.

No colour here is documented. They are estimates.
"""
import math
import os
import sys

import bpy
import numpy as np

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures"))
SIZES = {"tapestry": 1.2, "silk": .36, "cabin_carpet": 1.8, "floral": .9,
         "pattern_tile": 3.6, "salmon_lino": 2.4, "boiler_plate": 2.4, "chequer_plate": .48, "coal": .9,
         "pool_tile": .608, "bath_floor": (1.8, 1.0392)}


def rgb(code):
    return np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def save(name, data, linear=False):
    h, w = data.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.colorspace_settings.name = "Non-Color" if linear else "sRGB"
    px = np.ones((h, w, 4), np.float32)
    px[..., :3] = np.clip(data, 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    print(f"[build_interior_textures] {name} {w}x{h} mean {np.mean(data, (0, 1)).round(3)}")


def noise(shape, cells, seed):
    """Tiling value noise, about -1 to 1. cells is (across, down) or one number."""
    h, w = shape
    cx, cy = cells if isinstance(cells, tuple) else (cells, cells)
    grid = np.random.default_rng(seed).uniform(-1, 1, (cy, cx))
    x, y = np.arange(w) * cx / w, np.arange(h) * cy / h
    i, j = x.astype(int), y.astype(int)
    s, t = x - i, (y - j)[:, None]
    s, t = s * s * (3 - 2 * s), t * t * (3 - 2 * t)
    row = lambda k: grid[k % cy][:, i] * (1 - s) + grid[k % cy][:, (i + 1) % cx] * s
    return row(j) * (1 - t) + row(j + 1) * t


def relief(height, strength):
    """OpenGL-style normal map from a tiling height field."""
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    return n / np.linalg.norm(n, axis=2, keepdims=True) * .5 + .5


def soft(edge, width):
    """1 where edge is positive, with an antialiased border."""
    return np.clip(edge / width + .5, 0, 1)


class Cloth:
    """A tiling canvas in unit coordinates, painted with small motifs."""

    def __init__(self, n, ground):
        self.n = n
        self.px = np.ones((n, n, 3)) * ground

    def motif(self, cx, cy, size, angle, draw):
        """draw(x, y) sees coordinates where the motif is about one unit in radius."""
        n, half = self.n, int(size * self.n * 1.5) + 2
        ix, iy = int(cx * n), int(cy * n)
        gx, gy = np.meshgrid(np.arange(-half, half + 1), np.arange(-half, half + 1))
        x, y = (gx + ix - cx * n) / (size * n), (gy + iy - cy * n) / (size * n)
        c, s = math.cos(angle), math.sin(angle)
        rows, cols = (gy + iy) % n, (gx + ix) % n
        view = self.px[rows, cols]
        for mask, colour in draw(x * c + y * s, y * c - x * s, 1 / (size * n)):
            view = view * (1 - mask[..., None]) + colour * mask[..., None]
        self.px[rows, cols] = view

    def weave(self, threads, depth, seed):
        """Rows of knots, with fine uneven dye."""
        n = self.n
        y, x = np.mgrid[0:n, 0:n] / n * threads * math.tau
        rib = np.sin(x) * np.sin(y) * depth
        self.px *= (1 + rib + noise((n, n), 256, seed) * depth * .8 + noise((n, n), 90, seed + 1) * depth * .5)[..., None]
        return self


def leaf(x, y, w, at, length, wide, turn):
    """Pointed leaf from the origin of `at`, turned about it."""
    c, s = math.cos(turn), math.sin(turn)
    u, v = (x - at[0]) * c + (y - at[1]) * s, (y - at[1]) * c - (x - at[0]) * s
    t = np.clip(u / length, 0, 1)
    edge = wide * np.sin(t * math.pi) ** .8 - np.abs(v)
    return soft(np.where((u > 0) & (u < length), edge, -1), w * 1.5), soft(.012 + w * .3 - np.abs(v), w) * (u > .1 * length) * (u < .85 * length)


def rose(petals, stems, colours, heart):
    """Full-blown flower with two leaf sprays. Colours run from outside to inside."""
    def draw(x, y, w):
        out = []
        for k in range(stems):
            a = k * math.tau / stems + .4
            for turn, size in ((a, .95), (a + .55, .62), (a - .55, .62)):
                body, rib = leaf(x, y, w, (.32 * math.cos(a), .32 * math.sin(a)), size, .17 * size + .03, turn)
                out += [(body, colours["leaf"]), (rib, colours["vein"])]
        r, ang = np.hypot(x, y), np.arctan2(y, x)
        for i, colour in enumerate(colours["bloom"]):
            size = .60 * (1 - i * .27)
            scallop = size * (.80 + .20 * np.abs(np.sin(ang * petals / 2 + i * .9)) ** .6)
            out += [(soft(scallop - r, w * 1.5), colours["edge"]), (soft(scallop - .035 - r, w * 1.5), colour)]
        out.append((soft(.09 - r, w * 1.5), heart))
        return out
    return draw


def bud(colour, green):
    def draw(x, y, w):
        body, rib = leaf(x, y, w, (0, 0), .9, .2, 0)
        body2, _ = leaf(x, y, w, (0, 0), .8, .16, 2.2)
        return [(body, green), (rib, green * 1.35), (body2, green), (soft(.30 - np.hypot(x + .12, y), w * 1.5), colour * .75),
                (soft(.22 - np.hypot(x + .14, y - .03), w * 1.5), colour)]
    return draw


def scatter(count, gap, seed):
    """Well-spaced points on a torus."""
    rng, pts = np.random.default_rng(seed), []
    for _ in range(40000):
        p = rng.random(2)
        if all(math.hypot(*np.abs((p - q + .5) % 1 - .5)) > gap for q in pts):
            pts.append(p)
            if len(pts) == count:
                break
    return pts, rng


# --- Library --------------------------------------------------------------------------

def sycamore():
    """Pale quartered sycamore with a rippled figure. One repeat is 2.3 x 1.16 m."""
    shape = h, w = 1024, 2048
    y, x = np.mgrid[0:h, 0:w]
    drift = noise(shape, (3, 5), 1) * .5 + noise(shape, (7, 11), 2) * .25
    lines = np.sin(((y / h) * 46 + drift * 1.6) * math.tau) * .35 + noise(shape, (9, 340), 3) * .65
    # Fiddleback bars cross the grain in broken bands.
    bars = np.sin((x / w * 128 + noise(shape, (24, 26), 4) * .8 + drift) * math.tau) * np.clip(noise(shape, (40, 22), 5) + .35, 0, 1)
    fleck = np.clip(noise(shape, (170, 512), 6) - .66, 0, 1)
    tone = 1 + .034 * lines + .030 * bars - .22 * fleck + .015 * drift
    save("sycamore", rgb("cfae7e") * np.stack([tone, tone ** 1.25, tone ** 1.7], -1))


def tapestry():
    """Flowers on a dark ground, for tub chairs and settees."""
    c = Cloth(1024, rgb("38402f"))
    leaves = {"leaf": rgb("6d7448"), "vein": rgb("474f30"), "edge": rgb("3d2019")}
    red = rose(5, 3, {**leaves, "bloom": [rgb("8c4634"), rgb("a9614a"), rgb("bd8062")]}, rgb("d3b57c"))
    cream = rose(6, 3, {**leaves, "bloom": [rgb("a98f64"), rgb("c4ab7c"), rgb("d4c196")]}, rgb("8c4634"))
    pts, rng = scatter(34, .138, 21)
    for i, p in enumerate(pts):
        c.motif(*p, .070 + .010 * rng.random(), rng.random() * math.tau, cream if i % 3 == 0 else red)
    pts, rng = scatter(60, .10, 22)
    for i, p in enumerate(pts):
        if all(math.hypot(*np.abs((p - q + .5) % 1 - .5)) > .088 for q in scatter(34, .138, 21)[0]):
            c.motif(*p, .026, rng.random() * math.tau, bud(rgb("b98f55"), rgb("5f683f")))
    save("tapestry", c.weave(256, .10, 23).px)


def silk():
    """Tone-on-tone stripe with a small figure."""
    n = 512
    y, x = np.mgrid[0:n, 0:n] / n
    stripe = soft(np.abs((y * 4) % 1 - .5) - .27, .03)
    u, v = (x * 6) % 1 - .5, ((y * 4 + .5) % 1 - .5)
    figure = soft(.30 - np.abs(u) * 1.0 - np.abs(v) * 1.2 + .06 * np.cos(np.arctan2(v, u) * 4), .04)
    tone = .93 + .07 * stripe + .06 * figure + noise((n, n), (12, 256), 31) * .025
    save("silk", rgb("c5b483") * tone[..., None])


# --- Stateroom ------------------------------------------------------------------------

def cabin_carpet():
    """Small lozenge diaper."""
    c, m = Cloth(1024, rgb("5d2f2b")), 12
    n = c.n
    y, x = np.mgrid[0:n, 0:n] / n * m
    d = np.abs((x + y) % 1 - .5), np.abs((x - y) % 1 - .5)
    line = np.minimum(*d)
    mix = lambda mask, colour: c.px * (1 - mask[..., None]) + colour * mask[..., None]
    c.px = mix(soft(.055 - line, .02), rgb("9a7a4e"))
    c.px = mix(soft(.02 - line, .02), rgb("3a2320"))
    for i in range(m):
        for j in range(m):
            for off, colour in ((0, rgb("b59a68")), (.5, rgb("4c5a50"))):
                c.motif(((i + off) / m) % 1, ((j + .5 + off) / m) % 1, .017, 0, lambda x, y, w, colour=colour: [
                    (soft(.72 * np.abs(np.cos(2 * np.arctan2(y, x))) ** .6 + .12 - np.hypot(x, y), w), colour),
                    (soft(.2 - np.hypot(x, y), w), rgb("5d2f2b"))])
    save("cabin_carpet", c.weave(256, .07, 41).px)


def floral():
    """Printed cotton: pink sprays on cream."""
    c = Cloth(1024, rgb("e6dcc3"))
    leaves = {"leaf": rgb("7f9163"), "vein": rgb("596b45"), "edge": rgb("a4505a")}
    pink = rose(5, 3, {**leaves, "bloom": [rgb("cf7f86"), rgb("dc9ca0"), rgb("eabfbd")]}, rgb("d9b45e"))
    blue = rose(6, 2, {**leaves, "edge": rgb("5f7391"), "bloom": [rgb("8498b4"), rgb("a5b4c8")]}, rgb("e2cf8e"))
    big, rng = scatter(24, .165, 51)
    for i, p in enumerate(big):
        c.motif(*p, (.078 if i % 3 else .058) * (.92 + .16 * rng.random()), rng.random() * math.tau, pink if i % 3 else blue)
    pts, rng = scatter(60, .095, 52)
    for p in pts:
        if all(math.hypot(*np.abs((p - q + .5) % 1 - .5)) > .092 for q in big):
            c.motif(*p, .021, rng.random() * math.tau, bud(rgb("cf7f86"), rgb("7f9163")))
    save("floral", c.weave(256, .025, 53).px)


# --- Third class ----------------------------------------------------------------------

def pattern_tile():
    """Twelve 0.3 m tiles a side: a four-tile star figure, each tile fired a little differently."""
    n, m = 2048, 12
    y, x = np.mgrid[0:n, 0:n] / n * m
    ix, iy = x.astype(int), y.astype(int)
    u, v = x - ix, y - iy
    # Mirror alternate tiles, so that four corners meet in one figure.
    a, b = np.where(ix % 2, 1 - u, u), np.where(iy % 2, 1 - v, v)
    w = m / n * 1.2
    buff, red, slate, pale = rgb("b29a72"), rgb("84452f"), rgb("454a4c"), rgb("c9b894")
    px = np.ones((n, n, 3)) * buff
    mix = lambda px, edge, colour: px * (1 - soft(edge, w)[..., None]) + colour * soft(edge, w)[..., None]
    far, near = np.hypot(a, b), np.hypot(1 - a, 1 - b)
    px = mix(px, .52 - far, slate)
    px = mix(px, .45 - far, pale)
    ang = np.arctan2(b, a)
    px = mix(px, .38 * (.45 + .55 * np.abs(np.cos(ang * 4)) ** 1.5) - far, red)
    px = mix(px, .11 - far, slate)
    px = mix(px, .44 - (1 - a) - (1 - b), red)
    px = mix(px, .34 - (1 - a) - (1 - b), pale)
    px = mix(px, .22 - (1 - a) - (1 - b), slate)
    px = mix(px, np.minimum(.028 - np.abs(near - .80), far - .56), slate)
    fired = np.random.default_rng(61).uniform(-.035, .035, (m, m))[iy, ix]
    tone = 1 + fired + noise((n, n), 300, 62) * .035 + noise((n, n), 96, 63) * .025
    joint = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))
    tone *= 1 - .48 * soft(.008 - joint, w)
    save("pattern_tile", px * tone[..., None])


def salmon_lino():
    """Jaspe linoleum: short streaks of pigment, all at one scale."""
    n = 1024
    s = (n, n)
    warp = noise(s, 24, 71) * 9
    y, x = np.mgrid[0:n, 0:n]
    streak = noise(s, (40, 230), 72)[(y + warp).astype(int) % n, x] * .6 + noise(s, (80, 400), 73) * .4
    tone = 1 + .075 * streak + .02 * noise(s, 400, 74)
    save("salmon_lino", rgb("bd8069") * np.stack([tone ** .8, tone, tone ** 1.05], -1))


# --- Boiler room ----------------------------------------------------------------------

def boiler_plate():
    """Oiled black plate with soot, scale and a little rust."""
    n = 1024
    s = (n, n)
    grime = noise(s, 13, 81) * .35 + noise(s, 31, 82) * .35 + noise(s, 80, 83) * .2 + noise(s, 256, 84) * .2
    rust = np.clip(noise(s, 37, 85) * .5 + noise(s, 110, 86) * .6 - .28, 0, 1)
    base = rgb("4b4845") * (1 + .30 * grime)[..., None]
    save("boiler_plate", base * (1 - rust[..., None]) + rgb("6b412a") * rust[..., None])


def chequer_plate():
    """Raised lozenges, alternating in direction, worn bright on top."""
    n, m = 1024, 8
    y, x = np.mgrid[0:n, 0:n] / n * m
    ix, iy = x.astype(int), y.astype(int)
    u, v = x - ix - .5, y - iy - .5
    a = np.where((ix + iy) % 2, u + v, u - v) / math.sqrt(2)
    b = np.where((ix + iy) % 2, u - v, u + v) / math.sqrt(2)
    body = .5 - np.sqrt((a / 1.0) ** 2 + (b / .30) ** 2)
    height = np.clip(body / .16, 0, 1)
    height = height * height * (3 - 2 * height)
    grit = noise((n, n), 256, 91) * .5 + noise((n, n), 90, 92) * .5
    tone = .62 + .55 * height + .10 * grit
    save("chequer_plate", rgb("5d5b58") * tone[..., None])
    save("chequer_plate_normal", relief(height + grit * .035, 9), True)


def coal():
    """Broken faces: a tiling cell pattern in which every cell tilts its own way."""
    n = 1024
    rng = np.random.default_rng(101)
    y, x = np.mgrid[0:n, 0:n] / n
    height, shade = np.zeros((n, n)), np.zeros((n, n))
    for count, weight in ((150, 1.0), (900, .35)):
        pts, tilt = rng.random((count, 2)), rng.uniform(-1, 1, (count, 3))
        best = np.full((n, n), 9.0)
        layer, tone = np.zeros((n, n)), np.zeros((n, n))
        reach = 2.6 / math.sqrt(count)
        for (px, py), (tx, ty, tz) in zip(pts, tilt):
            r = int(reach * n)
            cols, rows = np.arange(int(px * n) - r, int(px * n) + r) % n, np.arange(int(py * n) - r, int(py * n) + r) % n
            area = np.ix_(rows, cols)
            dx, dy = (x[area] - px + .5) % 1 - .5, (y[area] - py + .5) % 1 - .5
            d = dx * dx + dy * dy
            near = d < best[area]
            best[area] = np.where(near, d, best[area])
            layer[area] = np.where(near, (dx * tx + dy * ty) / reach * 2 + tz * .3, layer[area])
            tone[area] = np.where(near, tz, tone[area])
        height += layer * weight
        shade += tone * weight
    height += noise((n, n), 200, 102) * .04
    save("coal", rgb("37363a") * (1 + .22 * shade + .15 * noise((n, n), 128, 103))[..., None])
    save("coal_normal", relief(height, 14), True)


# --- Swimming bath --------------------------------------------------------------------

def pool_tile():
    """White glazed tiles, 6 x 3 inches, laid like bricks. The rows run along the image's height."""
    n, rows, across = 1024, 8, 4
    y, x = np.mgrid[0:n, 0:n] / n
    row = (x * rows).astype(int)
    along = y * across + .5 * (row % 2)
    col = along.astype(int) % across
    u, v = x * rows - row, along - along.astype(int)
    fired = np.random.default_rng(121).uniform(-.030, .022, (rows, across))[row, col]
    # Metres to the nearest joint.
    joint = np.minimum(np.minimum(u, 1 - u) * .076, np.minimum(v, 1 - v) * .152)
    line, lip = soft(.0011 - joint, .0007), soft(.0032 - joint, .0025)
    tone = (1 + fired + noise((n, n), 64, 122) * .008) * (1 - .05 * lip)
    px = rgb("e9ece6") * tone[..., None]
    save("pool_tile", px * (1 - line[..., None]) + rgb("a3a59d") * line[..., None])


def bath_floor():
    """Linoleum cut in 0.15 m hexagons, one sky blue to every two white. 1.8 x 1.0392 m."""
    w, h, a = 2048, 1184, .15
    y, x = np.mgrid[0:h, 0:w]
    x, y = (x + .5) / w * 1.8, (y + .5) / h * 1.0392
    r0, first, second = np.round(y / (a * math.sqrt(3) / 2)), np.full((h, w), 9.0), np.full((h, w), 9.0)
    colour, place = np.zeros((h, w), int), np.zeros((h, w), int)
    for dr in (-1, 0, 1):
        r = r0 + dr
        q0 = np.round(x / a - r / 2)
        for dq in (-1, 0, 1):
            q = q0 + dq
            d = np.hypot(x - a * (q + r / 2), y - a * math.sqrt(3) / 2 * r)
            near = d < first
            second = np.where(near, first, np.minimum(second, d))
            first = np.where(near, d, first)
            colour = np.where(near, ((q - r) % 3).astype(int), colour)
            # A number for each tile that is the same after 12 tiles across or 8 rows.
            row = (r % 8).astype(int)
            column = np.floor(np.round((q + r / 2) * 2) / 2 % 12).astype(int)
            place = np.where(near, row * 12 + column, place)
    cut = np.random.default_rng(131).uniform(-.030, .030, 96)[place]
    fleck = noise((h, w), (420, 240), 132) * .030 + noise((h, w), (150, 88), 133) * .025
    px = np.where((colour == 0)[..., None], rgb("7fa3bd"), rgb("dfe0d8")) * (1 + cut + fleck)[..., None]
    joint = soft(.0011 - (second - first) / 2, .0012)[..., None]
    save("bath_floor", px * (1 - .42 * joint))


ALL = [sycamore, tapestry, silk, cabin_carpet, floral, pattern_tile, salmon_lino, boiler_plate, chequer_plate, coal, pool_tile, bath_floor]

if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for make in ALL:
        if not wanted or make.__name__ in wanted:
            make()
