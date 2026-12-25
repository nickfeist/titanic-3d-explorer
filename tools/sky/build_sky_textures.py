"""Makes the day sky's textures in assets/textures/sky/. Needs numpy, which Blender brings:

    blender --background --factory-startup --python-exit-code 1 --python tools/sky/build_sky_textures.py

cloud_shape.png   128^3 Perlin-Worley noise with mip levels, folded into a picture 256 wide
cloud_detail.png  64^3 Worley noise for the edges, folded in the same way
cirrus.png        a tile of thin ice cloud
air.hdr           colour of clear air for the sun at 24 degrees: across, the angle from the
                  sun's bearing (0 to 180); down, the height above the horizon (90 to 0, squared)
"""

import os
import struct
import zlib

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures", "sky")
SUN_ELEVATION = np.radians(24.0)
rng = np.random.default_rng(1912)


def save_png(name, grey):
    grey = np.asarray(grey, np.uint8)
    rows = b"".join(b"\0" + row.tobytes() for row in grey)
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", grey.shape[1], grey.shape[0], 8, 0, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def save_hdr(name, rgb):
    top = np.maximum(rgb.max(axis=2), 1e-9)
    power = np.ceil(np.log2(top) + 1e-6)
    scale = 256.0 / 2.0 ** power
    out = np.zeros(rgb.shape[:2] + (4,), np.uint8)
    out[..., :3] = np.clip(rgb * scale[..., None], 0, 255)
    out[..., 3] = power + 128
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % rgb.shape[:2])
        f.write(out.tobytes())


# Tiling noise volumes.

def grid(n):
    c = (np.arange(n) + 0.5) / n
    return np.meshgrid(c, c, c, indexing="ij")


def perlin(n, cells):
    g = rng.normal(size=(cells, cells, cells, 3))
    g /= np.linalg.norm(g, axis=-1, keepdims=True)
    p = np.stack(grid(n), -1) * cells
    low = np.floor(p).astype(int)
    f = p - low
    w = f * f * f * (f * (f * 6 - 15) + 10)
    total = np.zeros((n, n, n))
    for c in np.ndindex(2, 2, 2):
        at = (low + c) % cells
        dot = np.sum(g[at[..., 0], at[..., 1], at[..., 2]] * (f - c), -1)
        total += dot * np.prod(np.where(np.array(c), w, 1 - w), -1)
    return total


def worley(n, cells):
    """1 at a point, falling to 0 between points: round billows."""
    points = rng.random((cells, cells, cells, 3))
    p = np.stack(grid(n), -1) * cells
    low = np.floor(p).astype(int)
    f = p - low
    best = np.full((n, n, n), 9.0)
    for c in np.ndindex(3, 3, 3):
        o = np.array(c) - 1
        at = (low + o) % cells
        best = np.minimum(best, np.sum((points[at[..., 0], at[..., 1], at[..., 2]] + o - f) ** 2, -1))
    return 1.0 - np.minimum(np.sqrt(best), 1.0)


def stretch(a, low=0.5, high=99.5):
    a0, a1 = np.percentile(a, [low, high])
    return np.clip((a - a0) / (a1 - a0), 0, 1)


def save_volume(name, volume):
    """Mip after mip, slice after slice, as a RenderingDevice takes them."""
    levels = []
    while True:
        levels.append(np.round(volume * 255).astype(np.uint8).tobytes())
        if volume.shape[0] == 1:
            break
        h = volume.shape[0] // 2
        volume = volume.reshape(h, 2, h, 2, h, 2).mean(axis=(1, 3, 5))
    data = b"".join(levels)
    data += b"\0" * (-len(data) % 256)
    save_png(name, np.frombuffer(data, np.uint8).reshape(-1, 256))


def volumes():
    n = 128
    soft = stretch(sum(perlin(n, 4 * 2 ** i) * 0.5 ** i for i in range(4)))
    round_ = stretch(worley(n, 4) * 0.6 + worley(n, 8) * 0.28 + worley(n, 16) * 0.12)
    # Perlin noise joins the clouds up, and Worley noise gives them their billows.
    save_volume("cloud_shape.png", stretch(soft * 0.45 + round_ * 0.55))
    n = 64
    save_volume("cloud_detail.png", stretch(worley(n, 4) * 0.55 + worley(n, 8) * 0.3 + worley(n, 16) * 0.15))


def cirrus():
    n = 1024
    k = np.fft.fftfreq(n) * n
    kx, ky = np.meshgrid(k, k)

    def field(stretch_x, stretch_y, slope, low):
        size = np.sqrt((kx * stretch_x) ** 2 + (ky * stretch_y) ** 2)
        power = np.where(size > low, np.maximum(size, 1e-6) ** -slope, 0) * np.exp(-(size / 400) ** 2)
        a = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) * power).real
        return a / a.std()

    def warp(a, dx, dy):
        y, x = np.mgrid[0:n, 0:n].astype(float)
        x, y = x + dx, y + dy
        x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
        u, v = x - x0, y - y0
        at = lambda i, j: a[(y0 + j) % n, (x0 + i) % n]
        return (at(0, 0) * (1 - u) + at(1, 0) * u) * (1 - v) + (at(0, 1) * (1 - u) + at(1, 1) * u) * v

    bend_x, bend_y = field(1, 1, 2.6, 0.5), field(1, 1, 2.6, 0.5)
    threads = warp(field(1.0, 7.0, 1.55, 2.0), bend_x * 40, bend_y * 34)
    threads = warp(threads, field(1, 1, 2.0, 4) * 7, field(1, 1, 2.0, 4) * 7)
    where = field(1.0, 1.7, 2.3, 0.5)
    a = np.clip(threads * 0.28 + where * 0.42 - 0.12, 0, None)
    a = 1.0 - np.exp(-a * 1.3)
    save_png("cirrus.png", np.round(np.clip(a / np.percentile(a, 99.8), 0, 1) * 255))


# Clear air: single scattering, with the light of all further scatterings after Hillaire (2020).

GROUND, TOP = 6371.0, 6471.0
RAYLEIGH = np.array([5.802e-3, 13.558e-3, 33.1e-3])
OZONE = np.array([0.650e-3, 1.881e-3, 0.085e-3])
MIE_SCATTER, MIE_LOSS = 5.2e-3, 5.8e-3  # Clean sea air with a little haze.
MIE_G = 0.76


def air(h):
    ray = np.exp(-h / 8.0)[..., None] * RAYLEIGH
    mie = np.exp(-h / 1.2)[..., None]
    loss = ray + mie * MIE_LOSS + np.maximum(0, 1 - np.abs(h - 25) / 15)[..., None] * OZONE
    return ray, mie * MIE_SCATTER, loss


def exit_length(r, mu):
    return -r * mu + np.sqrt(np.maximum(r * r * (mu * mu - 1) + TOP * TOP, 0))


def hits_ground(r, mu):
    return (mu < 0) & (r * r * (mu * mu - 1) + GROUND * GROUND > 0)


def through(r, mu, steps=60):
    """Light that is left after the way from radius r to space."""
    r, mu = np.broadcast_arrays(np.asarray(r, float), np.asarray(mu, float))
    ds = exit_length(r, mu) / steps
    depth = 0
    for i in range(steps):
        t = (i + 0.5) * ds
        depth = depth + air(np.sqrt(r * r + t * t + 2 * r * mu * t) - GROUND)[2] * ds[..., None]
    return np.exp(-depth) * ~hits_ground(r, mu)[..., None]


def many_scatterings(h_axis, mu_axis):
    """Light per unit of sun for each height and sun height, the same from all sides."""
    h, mu_sun = np.meshgrid(h_axis, mu_axis, indexing="ij")
    r = GROUND + h
    light, share = 0, 0
    turns, tilts = 8, 16
    for i in range(tilts):
        mu = -1 + (i + 0.5) * 2 / tilts
        for j in range(turns):
            angle = (j + 0.5) * np.pi / turns
            cos_sun = mu * mu_sun + np.sqrt((1 - mu * mu) * (1 - mu_sun ** 2)) * np.cos(angle)
            ground = hits_ground(r, mu)
            length = np.where(ground, -r * mu - np.sqrt(np.maximum(r * r * (mu * mu - 1) + GROUND * GROUND, 0)), exit_length(r, mu))
            left, ds = 1.0, length / 24
            for s in range(24):
                t = (s + 0.5) * ds
                rs = np.sqrt(r * r + t * t + 2 * r * mu * t)
                ray, mie, loss = air(rs - GROUND)
                step = np.exp(-loss * ds[..., None])
                part = (1 - step) / loss * left
                sun = through(rs, (r * mu_sun + t * cos_sun) / rs, 16)
                light = light + part * (ray + mie) * sun
                share = share + part * (ray + mie)
                left = left * step
            light = light + left * ground[..., None] * 0.06 / np.pi * np.maximum(mu_sun, 0)[..., None] * through(np.full_like(r, GROUND), mu_sun, 16)
    count = turns * tilts
    return light / count / (4 * np.pi) * 4 * np.pi / (4 * np.pi) / (1 - share / count)


def clear_air():
    wide, high = 256, 256
    heights = np.linspace(0, 100, 24) ** 2 / 100
    suns = np.linspace(-0.2, 1, 24)
    psi = many_scatterings(heights, suns)
    around = np.linspace(0, np.pi, wide)
    up = (1 - np.arange(high) / (high - 1)) ** 2 * np.pi / 2
    turn, lift = np.meshgrid(around, up)
    r = GROUND + 0.02
    mu, mu_sun = np.sin(lift), np.sin(SUN_ELEVATION)
    cos_sun = mu * mu_sun + np.cos(lift) * np.cos(SUN_ELEVATION) * np.cos(turn)
    phase_ray = 3 / (16 * np.pi) * (1 + cos_sun ** 2)
    g = MIE_G
    phase_mie = 3 / (8 * np.pi) * (1 - g * g) * (1 + cos_sun ** 2) / ((2 + g * g) * (1 + g * g - 2 * g * cos_sun) ** 1.5)
    length = exit_length(r, mu)
    total, left, steps = 0, 1.0, 90
    for s in range(steps):
        t0, t1 = (s / steps) ** 2 * length, ((s + 1) / steps) ** 2 * length
        t, ds = (t0 + t1) / 2, t1 - t0
        rs = np.sqrt(r * r + t * t + 2 * r * mu * t)
        at_sun = (r * mu_sun + t * cos_sun) / rs
        ray, mie, loss = air(rs - GROUND)
        x = np.sqrt(np.clip(rs - GROUND, 0, 100) * 100) / 100 * 23
        y = np.clip((at_sun + 0.2) / 1.2, 0, 1) * 23
        i, j = np.minimum(x.astype(int), 22), np.minimum(y.astype(int), 22)
        u, v = (x - i)[..., None], (y - j)[..., None]
        extra = (psi[i, j] * (1 - v) + psi[i, j + 1] * v) * (1 - u) + (psi[i + 1, j] * (1 - v) + psi[i + 1, j + 1] * v) * u
        source = through(rs, at_sun, 24) * (ray * phase_ray[..., None] + mie * phase_mie[..., None]) + extra * (ray + mie)
        step = np.exp(-loss * ds[..., None])
        total = total + left * source * (1 - step) / loss
        left = left * step
    save_hdr("air.hdr", total * 10.0)  # The sun above the air is 10.
    print("sun at the sea", through(np.array(r), np.array(mu_sun)))
    for deg in (0, 2, 10, 24, 45, 90):
        row = int(round((1 - np.sqrt(deg / 90)) * 255))
        print(deg, np.round(total[row, [0, 128, 255]] * 10, 3).tolist())


os.makedirs(OUT, exist_ok=True)
clear_air()
volumes()
cirrus()
