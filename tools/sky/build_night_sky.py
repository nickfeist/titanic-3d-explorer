"""Makes the night sky of 14 April 1912 in assets/textures/sky/. Needs numpy, which Blender brings:

    blender --background --factory-startup --python-exit-code 1 --python tools/sky/build_night_sky.py

Reads the Yale Bright Star Catalogue, third_party_sources/bsc5/bsc5.dat.gz (see ATTRIBUTION.md).
Everything is turned to the ship: bow -Z, starboard +X, seen from 41 46 N, 50 14 W, heading 266.

stars.png            one star in three texels: bearing from the bow (24 bits of a turn), height
                     (24 bits, 0 is -90 degrees and full is 90), then magnitude, colour index
                     and 255 for a planet. 96 stars to a row, brightest first.
stars_milky_way.png  the Milky Way: across, the bearing from the bow; down, sqrt(sin(height)), 1 to 0
stars_sea.hdr        the same map with the bright stars drawn out, for the calm sea to mirror
"""

import gzip
import os
import struct
import zlib

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "assets", "textures", "sky")
CATALOGUE = os.path.join(ROOT, "third_party_sources", "bsc5", "bsc5.dat.gz")
LATITUDE, LONGITUDE, HEADING = 41.0 + 46.0 / 60.0, -(50.0 + 14.0 / 60.0), 266.0
JULIAN_DAY = 2419507.5 + (1.0 + 18.0 / 60.0) / 24.0  # 15 April 1912, 01:18 Greenwich: 10:20 pm on board
CENTURIES = (JULIAN_DAY - 2451545.0) / 36525.0
LOWEST = -1.0  # degrees: a little below the horizon, for eyes high above the sea

# Kepler elements for 1800 to 2050 and their change in a century, from E. M. Standish, JPL,
# "Approximate Positions of the Planets": a, e, I, L, longitude of perihelion, of node.
PLANETS = {
    "Mercury": ((0.38709927, 0.20563593, 7.00497902, 252.25032350, 77.45779628, 48.33076593),
                (0.00000037, 0.00001906, -0.00594749, 149472.67411175, 0.16047689, -0.12534081)),
    "Venus": ((0.72333566, 0.00677672, 3.39467605, 181.97909950, 131.60246718, 76.67984255),
              (0.00000390, -0.00004107, -0.00078890, 58517.81538729, 0.00268329, -0.27769418)),
    "Earth": ((1.00000261, 0.01671123, -0.00001531, 100.46457166, 102.93768193, 0.0),
              (0.00000562, -0.00004392, -0.01294668, 35999.37244981, 0.32327364, 0.0)),
    "Mars": ((1.52371034, 0.09339410, 1.84969142, -4.55343205, -23.94362959, 49.55953891),
             (0.00001847, 0.00007882, -0.00813131, 19140.30268499, 0.44441088, -0.29257343)),
    "Jupiter": ((5.20288700, 0.04838624, 1.30439695, 34.39644051, 14.72847983, 100.47390909),
                (-0.00011607, -0.00013253, -0.00183714, 3034.74612775, 0.21252668, 0.20469106)),
    "Saturn": ((9.53667594, 0.05386179, 2.48599187, 49.95424423, 92.59887831, 113.66242448),
               (-0.00125060, -0.00050991, 0.00193609, 1222.49362201, -0.41897216, -0.28867794)),
}
# Magnitude and colour index. Only Mars is up; its magnitude is from JPL Horizons.
PLANET_LOOK = {"Mars": (1.26, 1.36)}


def png(name, pixels):
    pixels = np.asarray(pixels, np.uint8)
    kind = 2 if pixels.ndim == 3 else 0
    rows = b"".join(b"\0" + row.tobytes() for row in pixels)
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", pixels.shape[1], pixels.shape[0], 8, kind, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def hdr(name, rgb):
    top = np.maximum(rgb.max(axis=2), 1e-20)
    power = np.floor(np.log2(top)) + 1
    out = np.zeros(rgb.shape[:2] + (4,), np.uint8)
    out[..., :3] = np.clip(rgb * (256.0 / np.exp2(power))[..., None], 0, 255)
    out[..., 3] = np.clip(power + 128, 0, 255)
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % rgb.shape[:2] + out.tobytes())


def turn(axis, degrees):
    c, s = np.cos(np.radians(degrees)), np.sin(np.radians(degrees))
    return np.array({"x": ((1, 0, 0), (0, c, s), (0, -s, c)), "y": ((c, 0, -s), (0, 1, 0), (s, 0, c)),
                     "z": ((c, s, 0), (-s, c, 0), (0, 0, 1))}[axis])


def unit(longitude, latitude):
    a, d = np.radians(longitude), np.radians(latitude)
    return np.stack([np.cos(d) * np.cos(a), np.cos(d) * np.sin(a), np.sin(d)], -1)


def precession():
    """From the equator of 2000 to that of the night (IAU 1976)."""
    t = CENTURIES
    zeta = (2306.2181 * t + 0.30188 * t**2 + 0.017998 * t**3) / 3600.0
    z = (2306.2181 * t + 1.09468 * t**2 + 0.018203 * t**3) / 3600.0
    theta = (2004.3109 * t - 0.42665 * t**2 - 0.041833 * t**3) / 3600.0
    return turn("z", -z) @ turn("y", theta) @ turn("z", -zeta)


SIDEREAL = (280.46061837 + 360.98564736629 * (JULIAN_DAY - 2451545.0) + 0.000387933 * CENTURIES**2 + LONGITUDE) % 360.0
# Rows are the ship's axes in the hour-angle frame of the place: x south, y east, z up.
LOCAL = turn("y", 90.0 - LATITUDE) @ turn("z", SIDEREAL)
_h = np.radians(HEADING)
SHIP = np.array([[np.sin(_h), np.cos(_h), 0], [0, 0, 1], [np.cos(_h), -np.sin(_h), 0]]) @ LOCAL @ precession()


def seen(direction_2000):
    """Bearing from the bow and height, in degrees, raised by refraction."""
    v = direction_2000 @ SHIP.T
    height = np.degrees(np.arcsin(np.clip(v[..., 1], -1, 1)))
    low = np.maximum(height, -1.5)
    height = height + 1.02 / np.tan(np.radians(low + 10.3 / (low + 5.11))) / 60.0
    return np.degrees(np.arctan2(v[..., 0], -v[..., 2])) % 360.0, height


def place(name):
    start, change = (np.array(row) for row in PLANETS[name])
    a, e, tilt, mean, perihelion, node = start + change * CENTURIES
    m = np.radians((mean - perihelion + 180.0) % 360.0 - 180.0)
    x = m
    for _ in range(20):
        x -= (x - e * np.sin(x) - m) / (1 - e * np.cos(x))
    flat = np.array([a * (np.cos(x) - e), a * np.sqrt(1 - e * e) * np.sin(x), 0.0])
    return turn("z", -node) @ turn("x", -tilt) @ turn("z", node - perihelion) @ flat


def catalogue():
    stars = []
    for line in gzip.open(CATALOGUE, "rt", encoding="latin1"):
        if not line[75:83].strip():
            continue  # novae and other entries that are no stars
        ra = 15.0 * (int(line[75:77]) + int(line[77:79]) / 60 + float(line[79:83]) / 3600)
        dec = (int(line[84:86]) + int(line[86:88]) / 60 + int(line[88:90]) / 3600) * (-1 if line[83] == "-" else 1)
        years = CENTURIES * 100.0
        dec_then = dec + float(line[154:160].strip() or 0) * years / 3600
        ra += float(line[148:154].strip() or 0) * years / 3600 / np.cos(np.radians(dec))
        stars.append((ra, dec_then, float(line[102:107]), float(line[109:114].strip() or 0.4)))
    return np.array(stars)


def noise(points, seed):
    """Smooth noise from 0 to 1 for points of shape (..., 3)."""
    table = np.random.default_rng(seed).random((64, 64, 64))
    cell = np.floor(points).astype(int)
    f = points - cell
    f = f * f * (3 - 2 * f)
    total = 0.0
    for i in range(8):
        corner = [(i >> k) & 1 for k in range(3)]
        weight = np.prod([f[..., k] if corner[k] else 1 - f[..., k] for k in range(3)], axis=0)
        total = total + weight * table[tuple((cell[..., k] + corner[k]) % 64 for k in range(3))]
    return total


def cloudy(v, scale, octaves, seed):
    total, size = 0.0, 0.0
    for i in range(octaves):
        total = total + noise(v * scale * 2.03**i + 17.3 * i, seed + i) * 0.55**i
        size += 0.55**i
    return total / size


def grid(width, height):
    turn_ = (np.arange(width) + 0.5) / width * 2 * np.pi
    y = (1 - (np.arange(height) + 0.5) / height) ** 2
    turn_, y = np.meshgrid(turn_, y)
    flat = np.sqrt(1 - y * y)
    return np.stack([np.sin(turn_) * flat, y, -np.cos(turn_) * flat], -1)


GALAXY = np.stack([unit(266.40510, -28.936175), np.cross(unit(192.85948, 27.12825), unit(266.40510, -28.936175)), unit(192.85948, 27.12825)])


def milky_way(width, height):
    """A disc of stars and dust. Large features stand where they are in the sky; the rest is noise."""
    v = grid(width, height) @ SHIP @ GALAXY.T
    l = np.degrees(np.arctan2(v[..., 1], v[..., 0]))
    b = np.degrees(np.arcsin(np.clip(v[..., 2], -1, 1)))
    def near(longitude, wide, latitude=0.0, high=90.0):
        away = (l - longitude + 180) % 360 - 180
        return np.exp(-0.5 * (away / wide) ** 2 - 0.5 * ((b - latitude) / high) ** 2)
    along = 0.30 + 0.75 * near(0, 45) + 0.42 * near(78, 15) + 0.20 * near(120, 22) + 0.45 * near(287, 16) + 0.12 * near(235, 18)
    wide = 6.5 + 5.0 * near(0, 25) + 2.0 * near(230, 40)
    middle = b + 1.0 + 2.2 * (cloudy(v, 4.0, 2, 1) - 0.5)
    glow = along * (0.72 * np.exp(-np.abs(middle / wide) ** 1.5) + 0.28 * np.exp(-np.abs(middle) / 15.0))
    glow *= 0.45 + 1.1 * cloudy(v, 9.0, 5, 10)
    glow += 0.45 * near(80, 5, 0, 3) + 0.25 * near(27, 4, -2, 3) + 0.2 * near(287, 4, -1, 2)
    # Dust: the Great Rift from Cygnus southward, thinner lanes elsewhere.
    lanes = np.clip((cloudy(v, 7.0, 6, 30) - 0.43) * 5.0, 0, 1.6)
    rift = near(45, 28, 3.0, 3.4) * 1.8 + near(15, 20, 4, 5) + near(300, 5, -1, 3) * 1.6 + 0.75 * np.exp(-0.5 * (middle / 3.2) ** 2)
    glow *= np.exp(-lanes * rift * 1.5)
    # Air: dimmer toward the horizon.
    up = grid(width, height)[..., 1]
    return glow * 10 ** (-0.4 * loss(np.degrees(np.arcsin(up)))) * (1 - np.exp(-up / 0.02))


def loss(height):
    """Magnitudes lost in the air on a very clear night. It is held to 2.2, so stars reach the horizon."""
    height = np.maximum(height, 0.0)
    air = 1 / (np.sin(np.radians(height)) + 0.50572 * (height + 6.07995) ** -1.6364)
    return 2.2 * (1 - np.exp(-0.16 * (air - 1) / 2.2))


def tint(index):
    """Linear colour of a star, brightest channel 1. scripts/world/sky/night_stars.gd has it too."""
    index = np.asarray(index)[..., None]
    return np.clip(np.concatenate([1.0 + 0 * index, 0.93 - 0.20 * index, 1.08 - 0.56 * index], -1) /
                   np.maximum(1.0, 1.08 - 0.56 * index), 0.05, 1)


def build():
    stars = catalogue()
    bearing, height = seen(unit(stars[:, 0], stars[:, 1]))
    rows = [(bearing[i], height[i], stars[i, 2], stars[i, 3], 0) for i in range(len(stars))]
    sun = -place("Earth")
    eps = 23.43928
    for name in list(PLANETS) + ["Sun"]:
        if name == "Earth":
            continue
        ecliptic = sun + (place(name) if name != "Sun" else 0)
        side, up = seen(turn("x", -eps) @ (ecliptic / np.linalg.norm(ecliptic)))
        print("%-8s bearing true %.2f, from the bow %.2f, height %.2f" % (name, (side + HEADING) % 360, side, up))
        if name != "Sun" and up > LOWEST:
            rows.append((float(side), float(up)) + PLANET_LOOK[name] + (255,))
    rows = np.array([row for row in rows if row[1] > LOWEST])
    print("sidereal time %.3f h, %d lights kept, %d stars above the horizon" % (SIDEREAL / 15, len(rows), ((rows[:, 1] > 0) & (rows[:, 4] == 0)).sum()))
    rows[:, 3] += 0.22 * loss(rows[:, 1])
    rows[:, 2] += loss(rows[:, 1])
    rows = rows[np.argsort(rows[:, 2])]

    def three(share):
        whole = np.clip(np.round(share * 0xFFFFFF), 0, 0xFFFFFF).astype(int)
        return np.stack([whole >> 16, whole >> 8 & 255, whole & 255], -1)
    looks = np.stack([np.clip((rows[:, 2] + 2) * 24, 0, 255), np.clip((rows[:, 3] + 0.5) * 80, 0, 255), rows[:, 4]], -1)
    texels = np.stack([three(rows[:, 0] / 360), three((rows[:, 1] + 90) / 180), looks.astype(int)], 1)
    sheet = np.zeros((int(np.ceil(len(rows) / 96)) * 96, 3, 3), int)
    sheet[:, 2, 0] = 255  # the end: magnitude 8.6
    sheet[: len(rows)] = texels
    png("stars.png", sheet.reshape(-1, 288, 3))

    band = milky_way(1536, 384)
    grain = np.random.default_rng(3).random(band.shape) - 0.5
    print("Milky Way: at most %.2f" % band.max())
    png("stars_milky_way.png", np.clip(band / 0.4 * 255 + grain, 0, 255))

    # The sea spreads a star far up and down and little sideways.
    size = (1024, 256)
    dirs = grid(*size)
    up = np.degrees(np.arcsin(dirs[..., 1]))
    side = np.degrees(np.arctan2(dirs[..., 0], -dirs[..., 2]))
    sea = np.zeros(up.shape + (3,))
    for star in rows[rows[:, 2] < 3.6]:
        across = ((side - star[0] + 180) % 360 - 180) * np.cos(np.radians(up))
        spread = np.exp(-0.5 * (across / 0.34) ** 2 - 0.5 * ((up - star[1]) / (1.3 + 0.05 * max(star[1], 0))) ** 2)
        sea += spread[..., None] * tint(star[3]) * 10 ** (-0.4 * 0.62 * star[2])
    hdr("stars_sea.hdr", sea)


build()
