#!/usr/bin/env python3
"""Draws the Blue Ensign: assets/textures/blue_ensign.png. Standard library only.

The Union Flag is built on the official 60 x 30 grid: St George's cross 6 wide with a 2 wide
border, St Andrew's diagonals 6 wide, and St Patrick's red 2 wide, counterchanged so that the
broad white is uppermost at the hoist. It fills the upper quarter at the staff (the left)."""
import math, os, struct, zlib

W, H, N = 1024, 512, 3
BLUE, RED, WHITE = (14, 30, 82), (168, 20, 38), (226, 223, 213)
SLOPE = math.hypot(30, 15)


def union(u, v):
    """u 0..60 from the hoist, v 0..30 from the top."""
    x, y = u - 30.0, v - 15.0
    if abs(x) < 3 or abs(y) < 3:
        return RED
    if abs(x) < 5 or abs(y) < 5:
        return WHITE
    # Signed distance below the diagonal from top hoist, and from bottom hoist.
    down = (30 * y - 15 * x) / SLOPE / 1.0
    up = (30 * y + 15 * x) / SLOPE
    for d, offset in ((down, 1 if x < 0 else -1), (up, -1 if x < 0 else 1)):
        if abs(d) < 3:
            return RED if 0 <= d * offset < 2 else WHITE
    return BLUE


def colour(x, y):
    if x < W / 2 and y < H / 2:
        return union(x / (W / 2) * 60, y / (H / 2) * 30)
    return BLUE


rows = bytearray()
for j in range(H):
    rows.append(0)
    for i in range(W):
        total = [0, 0, 0]
        for a in range(N):
            for b in range(N):
                c = colour(i + (a + .5) / N, j + (b + .5) / N)
                total = [t + k for t, k in zip(total, c)]
        # Wool bunting: a faint weave.
        weave = 1.0 + 0.025 * ((i // 3 + j // 3) % 2 * 2 - 1)
        rows += bytes(min(255, round(t / N / N * weave)) for t in total)


def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))


out = os.path.join(os.path.dirname(__file__), '..', 'assets', 'textures', 'blue_ensign.png')
with open(out, 'wb') as f:
    f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W, H, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(bytes(rows), 9)) + chunk(b'IEND', b''))
