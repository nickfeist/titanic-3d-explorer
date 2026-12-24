"""Makes the ship's marks on the sea in assets/textures/sea/. Needs numpy, which Blender brings:

    blender --background --factory-startup --python-exit-code 1 --python tools/sea/build_wash_textures.py

wash_near.exr  starboard water within 40 m of the centreline, z -146 to 174
wash_far.exr   the same out to 384 m, z -150 to 2450 (rows are closer near the ship)
               r height in m, g slope across, b slope along, a share covered by foam
foam.png       tiling foam. Each channel is spread evenly from 0 to 1, so that "above 1 - c"
               covers a share c: r bubble lace, g churned water, b old streaks, a large patches

The waves are those of a thin ship in deep water at 21 knots (Kelvin's pattern, by Michell's
theory), less high than the theory has them. Crest, foam and propeller wash are drawn by eye. The sea is drawn passing
at only 4.6 m/s, but waves of that speed would be 14 m long and too small for this ship.
"""

import os
import struct
import zlib

import bpy
import numpy as np

OUT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures", "sea"))
rng = np.random.default_rng(1912)
SPEED = 21 * 0.5144
STEM = -134.5
# Half the breadth of the plating at the waterline, measured from the ship's mesh.
HULL_Z = [-134.5, -134, -132, -130, -128, -126, -124, -122, -120, -118, -116, -114, -112, -110, -108, -106, -104, -102,
          -98, -90, -80, -70, -60, -50, -40, -30, 60, 70, 80, 90, 98, 102, 106, 110, 114, 118, 120, 122, 124, 126, 128, 130, 132]
HULL_X = [0, .51, 1.12, 1.66, 2.14, 2.66, 3.12, 3.5, 3.89, 4.31, 4.75, 5.19, 5.58, 5.99, 6.47, 6.82, 7.28, 7.75,
          8.9, 10.33, 11.58, 12.46, 13.3, 13.79, 14.07, 14.11, 14.11, 14.07, 13.9, 13.48, 12.85, 11.82, 10.98, 10.06, 9.03, 8.1, 7.5, 6.85, 6.14, 5.23, 4.03, 2.58, 0]


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def save_exr(name, rgba):
    """Half floats, one line to a block, packed with zlib. Blender writes twice the size."""
    h, w = rgba.shape[:2]
    def field(key, kind, data):
        return key + b"\0" + kind + b"\0" + struct.pack("<I", len(data)) + data
    channels = b"".join(c + b"\0" + struct.pack("<iIii", 1, 0, 1, 1) for c in (b"A", b"B", b"G", b"R")) + b"\0"
    box = struct.pack("<4i", 0, 0, w - 1, h - 1)
    head = (struct.pack("<II", 20000630, 2) + field(b"channels", b"chlist", channels) + field(b"compression", b"compression", b"\2")
            + field(b"dataWindow", b"box2i", box) + field(b"displayWindow", b"box2i", box) + field(b"lineOrder", b"lineOrder", b"\0")
            + field(b"pixelAspectRatio", b"float", struct.pack("<f", 1)) + field(b"screenWindowCenter", b"v2f", struct.pack("<2f", 0, 0))
            + field(b"screenWindowWidth", b"float", struct.pack("<f", 1)) + b"\0")
    blocks = []
    for y in range(h):
        raw = np.frombuffer(rgba[y, :, ::-1].T.astype("<f2").tobytes(), np.uint8)
        mixed = np.concatenate([raw[0::2], raw[1::2]]).astype(int)
        mixed[1:] = (mixed[1:] - mixed[:-1] + 384) & 255
        packed = zlib.compress(mixed.astype(np.uint8).tobytes(), 9)
        blocks.append(struct.pack("<iI", y, min(len(packed), len(raw))) + (packed if len(packed) < len(raw) else raw.tobytes()))
    at = len(head) + 8 * h
    table = b""
    for block in blocks:
        table += struct.pack("<Q", at)
        at += len(block)
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(head + table + b"".join(blocks))


def save_png(name, rgba):
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(name, width=w, height=h, alpha=True, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(rgba[::-1].astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name)
    img.file_format = "PNG"
    img.save()


# --- Waves of the hull, on a grid of 1 m.
NZ, NX, Z0 = 4096, 2048, -900.0
z = Z0 + np.arange(NZ)
breadth = np.interp(z, HULL_Z, HULL_X, left=0, right=0)
kz = 2 * np.pi * np.fft.fftfreq(NZ)[:, None]
kx = 2 * np.pi * np.fft.fftfreq(NX)[None, :]
k = np.maximum(np.hypot(kx, kz), 1e-6)
source = 2 * SPEED * np.fft.fft(np.gradient(breadth))[:, None]  # on the centreline
source = source * (1 - np.exp(-k * 9.0)) / k  # over the draught
below = 9.81 * k - (SPEED * kz) ** 2 + 2j * 0.035 * SPEED * kz
waves = np.fft.ifft2(SPEED * 1j * kz * source / below * np.exp(-(k * 0.9) ** 2)).real
waves = waves[:, :NX // 2]
print("waves at the stem %.2f, highest %.2f, lowest %.2f" % (waves[int(STEM - Z0) + 3, 1], waves.max(), waves.min()))


def bilinear(x, zz):
    u, v = np.clip(x, 0, NX // 2 - 2), np.clip(zz - Z0, 0, NZ - 2)
    i, j = u.astype(int), v.astype(int)
    # Smooth weights keep the slopes of the fine map free of facets.
    a, b = u - i, v - j
    return ((waves[j, i] * (1 - a) + waves[j, i + 1] * a) * (1 - b)
            + (waves[j + 1, i] * (1 - a) + waves[j + 1, i + 1] * a) * b)


def crest_x(aft):
    return 0.55 + 0.44 * np.maximum(aft, 0) ** 0.97


def lane_width(run):
    return 8.5 + 0.55 * np.sqrt(np.maximum(run, 0))


def water(x, zz):
    aft = zz - STEM
    s = x - np.interp(zz, HULL_Z, HULL_X, left=0, right=0)  # from the plating
    run = zz - 118.0
    h = bilinear(x, zz) * WAVE_GAIN * (1 - step(1500, 2300, zz)) * (1 + 2.6 * step(20, 330, x + 0.4 * np.maximum(zz, 0)))
    h = np.tanh(h / 1.5) * 1.5
    # The bow wave: steep in front, long behind, and it peels away from the plating.
    out = x - crest_x(aft)
    wide = 0.45 + 0.05 * np.maximum(aft, 0)
    ridge = np.where(out > 0, np.exp(-(out / (wide * 0.55)) ** 2), np.exp(-(out / (wide * 1.5)) ** 2))
    tall = step(-1.5, 5, aft) * np.exp(-np.maximum(aft - 5, 0) / 30)
    h += 1.25 * tall * ridge
    # One long crest spreads from the bow and one from the stern, and each breaks in places.
    lines = 0
    for start in (aft, run - 6):
        off = x - crest_x(start)
        thick = 0.9 + 0.012 * np.maximum(start, 0)
        line = np.exp(-(off / np.where(off > 0, thick, 2.6 * thick)) ** 2) * step(12, 45, start) * np.exp(-np.maximum(start, 0) / 210)
        h += 0.55 * line
        lines = lines + line
    # Water piles up on the plating behind the stem, falls away, and rises again aft.
    h += 0.55 * np.exp(-((aft - 7) / 8) ** 2) * np.exp(-np.maximum(s, 0) / 1.3)
    h -= 0.35 * np.exp(-((aft - 50) / 22) ** 2) * np.exp(-np.maximum(s, 0) / 5)
    # The wash of three propellers heaves up behind the counter.
    h += 0.55 * np.exp(-((run - 27) / 12) ** 2) * np.exp(-(x / 7) ** 2)

    # Foam is made on the crest and then lies still while the ship passes, so it trails straight aft.
    made = (np.maximum(x - 0.55, 0) / 0.44) ** (1 / 0.97)
    age = aft - made
    born = np.exp(-(made / 40) ** 2) * step(-1, 2, aft)
    trail = born * step(-1.6, 0.6, age) * (0.62 * np.exp(-np.maximum(age, 0) / 60) + 0.95 * np.exp(-np.maximum(age, 0) / (9 + made * 0.4)))
    beside = step(-1, 5, aft) * (1 - step(125, 150, zz))
    band = beside * (0.36 + 0.55 * np.exp(-np.maximum(aft, 0) / 70)) * np.exp(-(np.maximum(s, 0) / (0.9 + aft.clip(0) * 0.007)) ** 1.3)
    shed = beside * 0.24 * step(20, 90, aft) * np.exp(-(np.maximum(s, 0) / (2.0 + aft.clip(0) * 0.018)) ** 2)
    width = lane_width(run)
    inside = 1 - step(0.72, 1.08, x / width)
    edge = np.exp(-((x / width - 0.88) / 0.17) ** 2)
    boil = step(4, 22, run) * inside * (0.76 * np.exp(-np.maximum(run - 25, 0) / 85) + 0.20 * np.exp(-np.maximum(run, 0) / 420))
    rim = step(8, 40, run) * edge * 0.42 * np.exp(-np.maximum(run, 0) / 620)
    # The spreading waves break here and there along their crests.
    arms = 0.85 * step(0.25, 0.75, h) * step(12, 24, s) * step(10, 60, aft) * np.exp(-np.maximum(aft, 0) / 420)
    foam = 1 - (1 - 0.62 * np.minimum(lines, 1)) * (1 - arms) * (1 - trail) * (1 - band) * (1 - shed) * (1 - boil) * (1 - rim)
    foam *= 1 - step(1500, 2350, zz)
    return h, np.clip(foam, 0, 0.98)


WAVE_GAIN = 0.36


def sheet(name, xs, zs):
    x, zz = np.meshgrid(xs, zs)
    h, foam = water(x, zz)
    for _ in range(2):  # the bilinear facets
        h[1:-1] = (h[:-2] + 2 * h[1:-1] + h[2:]) / 4
        h[:, 1:-1] = (h[:, :-2] + 2 * h[:, 1:-1] + h[:, 2:]) / 4
    if name == "wash_far.exr":
        fade = 1 - step(320, 380, x)
        h, foam = h * fade, foam * fade
    dz, dx = np.gradient(h, zs, xs)
    print(name, h.shape, "height %.2f to %.2f, slope to %.2f" % (h.min(), h.max(), max(abs(dx).max(), abs(dz).max())))
    fine = np.array([512, 1024, 1024, 256])  # round numbers pack small
    save_exr(name, np.round(np.dstack([h, dx, dz, foam]) * fine) / fine)


sheet("wash_near.exr", (np.arange(320) + 0.5) * 0.125, -146 + (np.arange(1280) + 0.5) * 0.25)
sheet("wash_far.exr", (np.arange(384) + 0.5), -150 + 2600 * ((np.arange(1536) + 0.5) / 1536) ** 2)

# --- Foam.
N = 1024
f = np.fft.fftfreq(N) * N
fx, fy = f[None, :], f[:, None]
gy, gx = np.mgrid[0:N, 0:N] / N


def noise(peak, spread, stretch=1.0):
    r = np.hypot(fx, fy / stretch)
    amp = np.exp(-0.5 * (np.log(np.maximum(r, 0.1) / peak) / spread) ** 2) / np.maximum(r, 1)
    amp[0, 0] = 0
    n = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * amp).real
    return n / n.std()


def even(v):
    order = np.empty(v.size)
    order[np.argsort(v, axis=None)] = np.linspace(0, 1, v.size)
    return order.reshape(v.shape)


def cells(count, warp_x, warp_y):
    """Distance to the walls between bubbles, 0 on a wall."""
    px = (gx + warp_x) * count
    py = (gy + warp_y) * count
    jx, jy = rng.random((2, count, count))
    ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
    one = np.full(px.shape, 9.0)
    two = np.full(px.shape, 9.0)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx, cy = (ix + ox) % count, (iy + oy) % count
            d = np.hypot(ix + ox + jx[cy, cx] - px, iy + oy + jy[cy, cx] - py)
            two = np.where(d < one, one, np.minimum(two, d))
            one = np.minimum(one, d)
    return two - one


wx, wy = noise(5, 0.6) * 0.016, noise(5, 0.6) * 0.016
wx += noise(22, 0.5) * 0.004
wy += noise(22, 0.5) * 0.004
walls = np.exp(-cells(11, wx, wy) * 5.0) + 0.75 * np.exp(-cells(27, wx, wy) * 4.0) + 0.45 * np.exp(-cells(70, wx, wy) * 3.0)
lace = even(walls + noise(6, 0.7) * 0.22 + noise(150, 0.6) * 0.07)
churn = even(np.abs(noise(9, 0.8)) * -0.8 + noise(26, 0.8) * 0.45 + noise(90, 0.8) * 0.25 + walls * 0.35)
streaks = even(np.exp(-cells(9, wx * 2.5, wy * 5) * 4.5) + noise(20, 0.7, 0.22) * 0.33 + noise(80, 0.6, 0.35) * 0.12)
patches = even(noise(5, 0.8) + noise(20, 0.7) * 0.4)
save_png("foam.png", np.dstack([lace, churn, streaks, patches]))
