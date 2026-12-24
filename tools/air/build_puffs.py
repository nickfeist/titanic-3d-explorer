"""Makes assets/textures/air_puffs.png: four soft puffs for steam and breath. Needs numpy,
which Blender brings:

    blender --background --factory-startup --python-exit-code 1 --python tools/air/build_puffs.py

Red and green: which way the surface faces, blue: thickness, alpha: cover.
"""

import os
import struct
import zlib

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures", "air_puffs.png")
N = 256
rng = np.random.default_rng(1912)


def field(cells, octaves):
    """Smooth noise from 0 to 1."""
    total = np.zeros((N, N))
    for o in range(octaves):
        c = cells * 2 ** o
        g = rng.random((c + 1, c + 1))
        at = np.arange(N) / N * c
        i = at.astype(int)
        f = at - i
        f = f * f * (3 - 2 * f)
        rows = g[i] * (1 - f)[:, None] + g[i + 1] * f[:, None]
        total += (rows[:, i] * (1 - f) + rows[:, i + 1] * f) * 0.5 ** o
    return total / (2 - 0.5 ** (octaves - 1))


def puff():
    y, x = np.mgrid[0:N, 0:N] / N * 2 - 1
    x = x + (field(3, 4) - 0.5) * 0.55
    y = y + (field(3, 4) - 0.5) * 0.55
    height = np.zeros((N, N))
    for _ in range(22):
        a, d = rng.uniform(0, 2 * np.pi), 0.44 * np.sqrt(rng.random())
        r = rng.uniform(0.2, 0.38)
        d2 = ((x - d * np.cos(a)) ** 2 + (y - d * np.sin(a)) ** 2) / r ** 2
        height += r * np.exp(-2.2 * d2)
    v, u = np.mgrid[0:N, 0:N] / N * 2 - 1
    height *= np.clip((0.97 - np.hypot(u, v)) / 0.35, 0, 1) ** 2 * (0.55 + 0.9 * field(6, 4))
    height /= np.percentile(height, 99)
    dy, dx = np.gradient(height, 2.0 / N)
    size = np.sqrt(1 + 0.4 * (dx ** 2 + dy ** 2))
    k = np.sqrt(0.4)
    return np.stack([0.5 - 0.5 * k * dx / size, 0.5 + 0.5 * k * dy / size, np.clip(height, 0, 1), 1 - np.exp(-2.4 * height)], -1)


image = np.concatenate([np.concatenate([puff(), puff()], 1), np.concatenate([puff(), puff()], 1)], 0)
rows = np.round(np.clip(image, 0, 1) * 255).astype(np.uint8)
raw = b"".join(b"\0" + row.tobytes() for row in rows)


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


with open(OUT, "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 2 * N, 2 * N, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
