"""Furniture, curtains and books for the second-class library.

Documented on Olympic (Bedford Lemere G10777, 1911, and the colour print of the
  room): tub chairs with a mahogany rail that sweeps from the back down to padded
  arms, on turned front legs and splayed back legs; upholstered high-backed
  armchairs and settees; small round tables on turned legs; two-tier side tables
  by the columns near the bookcase; desks with a stationery rack and a cone-shaded
  lamp; curtains with a scalloped top, deeper at the outer side of each pair.
  The print shows green cloth in a lozenge trellis, the photograph a small star
  in each figure. diaper_texture() joins the two.
Reconstruction: the plan, the numbers of each piece, carved and turned profiles.
Estimate: every size, from usual practice, and every colour.

Each piece stands on spot(x, 0, z, yaw) and faces its d axis. solid() records a
collider for each one. build_second_class_library.py prints them with -- --colliders.
"""
import math
import os

import bpy
import numpy as np

from interior_kit import UP, Frame, V
from interior_light import ROOT
from interior_parts import BRASS, GLOBE, block, spot

WOOD, CLOTH, SILK = "RoomV_Mahogany", "RoomV_Diaper", "RoomV_CurtainSilk"
PAPER, LEATHER, BOOKS, SHADE, LINEN = "RoomV_NotePaper", "RoomV_Leather", "RoomV_Books", "RoomV_ShadeSilk", "RoomV_Linen"
REFLECT = {"Room_Diaper": .24, "Room_CurtainSilk": .30, "Room_NotePaper": .72, "Room_Leather": .05, "Room_Books": .12, "Room_ShadeSilk": .45}
SOLIDS = []                             # (centre, size), for the scene's collider list
SPINES, ROWS = 16, 4                    # cells in library_books.png


# --- Textures ----------------------------------------------------------------------------

def _hex(code):
    return np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def _save(name, px):
    h, w = px.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    out = np.ones((h, w, 4), np.float32)
    out[..., :3] = np.clip(px, 0, 1)
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = os.path.join(ROOT, "textures", name + ".png")
    img.file_format = "PNG"
    img.save()


def diaper_texture(n=1024):
    """Green lozenge trellis with a star in each figure. One repeat is .32 m square:
    6 figures across and 4 up. The kit's first UV axis runs up the chair."""
    v, u = np.mgrid[0:n, 0:n] / n
    a, b = v * 6, u * 4
    p, q = (a + b) % 1 - .5, (a - b) % 1 - .5
    line = np.minimum(.5 - np.abs(p), .5 - np.abs(q))
    soft = lambda x, w: np.clip(x / w + .5, 0, 1)[..., None]
    px = np.ones((n, n, 3)) * _hex("858f74")
    px = px * (1 - .16 * soft(.12 - line, .05))
    px = px + (_hex("bfc4a4") - px) * soft(.058 - line, .025)
    px = px + (_hex("76826a") - px) * soft(.016 - line, .012)
    r, t = np.hypot((p + q) * .72, p - q), np.arctan2(p - q, (p + q) * .72)
    px = px + (_hex("adb393") - px) * soft(.12 + .13 * np.abs(np.cos(3 * t)) ** 1.5 - r, .03)
    px = px + (_hex("858f74") - px) * soft(.055 - r, .025)
    weave = np.sin(u * 128 * math.tau) * np.sin(v * 128 * math.tau)
    grain = np.random.default_rng(3).normal(0, 1, (n, n))
    _save("library_diaper", px * (1 + .055 * weave + .03 * grain)[..., None])


def books_texture():
    """Cloth and leather spines, tooled with plain gilt rules and small ornaments.
    There is no lettering. The lowest eighth of each cell is bare cloth, for covers."""
    w, h, rng = 64, 256, np.random.default_rng(116)
    cloth = [_hex(c) for c in ("5a2a22", "6d3b26", "3f2a1e", "2c3b2c", "44502f", "28354a", "3a2b3d", "7a5a36", "8b7147", "1f1d1c", "5c1f22", "35403f")]
    gilt, px = _hex("b8954e"), np.zeros((h * ROWS, w * SPINES, 3))
    y, x = np.mgrid[0:h, 0:w]
    vv, uu = (y + .5) / h, (x + .5) / w - .5
    for i in range(SPINES * ROWS):
        base = cloth[(i * 7 + i // 12) % len(cloth)] * rng.uniform(.85, 1.2)
        cell = np.ones((h, w, 3)) * base
        cell *= (1 + .05 * rng.normal(0, 1, (h, w)) + .05 * np.sin(vv * rng.uniform(5, 14) + i))[..., None]
        rule = lambda c, t: (np.abs(vv - c) < t)
        gold = np.zeros((h, w), bool)
        kind = i % 4
        if kind == 0:                                         # raised bands with small stars
            bands = [.24, .40, .56, .72, .88]
            for c in bands:
                cell *= np.where(rule(c, .014), 1.35, 1)[..., None] * np.where(rule(c - .02, .007), .6, 1)[..., None]
                gold |= rule(c + .021, .003)
            for c in bands[:-1]:
                gold |= np.abs(uu) * 1.1 + np.abs(vv - c - .08) * 4 < .13
        elif kind == 1:                                       # leather label between double rules
            label = rule(.74, .062) & (np.abs(uu) < .43)
            cell = np.where(label[..., None], _hex("5d1f1c" if i % 8 == 1 else "1d1b1a"), cell)
            for c in (.67, .81, .20, .92):
                gold |= rule(c, .004)
            gold |= np.abs(uu) * .9 + np.abs(vv - .74) * 5 < .16
        elif kind == 2:                                       # plain rules
            for c in (.18, .20, .90, .92):
                gold |= rule(c, .0035)
        else:                                                 # one tooled ornament
            r, t = np.hypot(uu, (vv - .70) * 4), np.arctan2((vv - .70) * 4, uu)
            gold |= (r < .10 + .17 * np.abs(np.cos(2 * t))) & (r > .06)
            gold |= rule(.93, .005) | rule(.17, .005)
        worn = rng.uniform(.45, 1, (h, w))
        cell = np.where((gold & (vv > .14))[..., None], cell + (gilt - cell) * worn[..., None], cell)
        cell *= (1 - .35 * np.clip((np.abs(uu) - .38) / .12, 0, 1) * (vv > .14))[..., None]
        r, c = divmod(i, SPINES)
        px[r * h:(r + 1) * h, c * w:(c + 1) * w] = cell
    _save("library_books", px)


# --- Shapes -------------------------------------------------------------------------------

def solid(f, u, d, top, low=0.0):
    """Record a level box round a piece. Turned pieces are rounded, so theirs is trimmed."""
    hu, hd = (u[1] - u[0]) / 2, (d[1] - d[0]) / 2
    c = f.at(sum(u) / 2, 0, sum(d) / 2)
    x, z = (abs(f.u[i]) * hu + abs(f.n[i]) * hd for i in (0, 2))
    trim = min(1, 1.02 * max(hu, hd) / max(x, z))
    SOLIDS.append(((round(c.x, 3), round((top + low) / 2, 3), round(c.z, 3)), (round(2 * x * trim, 3), round(top - low, 3), round(2 * z * trim, 3))))


def _stitch(k, mat, rings, uv, closed=False, soft=True):
    """Loft closed rings with UVs in metres from uv(ring, point): (up, across)."""
    m, n = len(rings[0]), len(rings)
    faces, uvs = [], []
    ju, jv = k.rng.random(), k.rng.random()
    at = lambda i, j: (uv(i, j)[0] / 2.3 + ju, uv(i, j)[1] / 1.16 + jv)
    for i in range(n if closed else n - 1):
        for j in range(m):
            q, p = (j + 1) % m, (i + 1) % n
            faces.append((i * m + j, i * m + q, p * m + q, p * m + j))
            uvs.append([at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)])
    if not closed:
        for i, order in ((0, range(m - 1, -1, -1)), (n - 1, range(m))):
            faces.append(tuple(i * m + j for j in order))
            uvs.append([at(i, j) for j in order])
    k._solid(k.detail, mat, [p for r in rings for p in r], faces, uvs, soft)


def _dense(outline, step=.13):
    out = []
    for i, a in enumerate(outline):
        b = outline[(i + 1) % len(outline)]
        n = max(1, math.ceil(math.dist(a, b) / step))
        out += [(a[0] + (b[0] - a[0]) * j / n, a[1] + (b[1] - a[1]) * j / n) for j in range(n)]
    return out


def _inset(outline, e):
    """Move an anticlockwise outline inwards by e."""
    out, m = [], len(outline)
    for i, p in enumerate(outline):
        a, b = outline[i - 1], outline[(i + 1) % m]
        n1, n2 = ((a[1] - p[1]), (p[0] - a[0])), ((p[1] - b[1]), (b[0] - p[0]))
        l1, l2 = math.hypot(*n1) or 1, math.hypot(*n2) or 1
        x, y = n1[0] / l1 + n2[0] / l2, n1[1] / l1 + n2[1] / l2
        s = e * 2 / max(.8, x * x + y * y)
        out.append((p[0] + x * s, p[1] + y * s))
    return out


def pad(k, mat, f, outline, d0, d1, r=.022, crown=.010, up=1):
    """Upholstered slab cut to an anticlockwise (u, v) outline. up picks the axis the
    pattern stands along."""
    outline = _dense(outline)
    rows = [(r * .95, d0), (r * .28, d0 + r * .30), (0, d0 + r), (0, d1 - r), (r * .28, d1 - r * .30), (r * .95, d1), (r * 2.6, d1 + crown)]
    rings, flat = [], []
    for e, d in rows:
        pts = _inset(outline, e)
        rings.append([f.at(a, b, d) for a, b in pts])
        flat.append([(p[up] + d, p[1 - up] + (d if abs(d - d1) > r * 1.1 else d1)) for p in pts])
    _stitch(k, mat, rings, lambda i, j: flat[i][j % len(outline)])


def _cloth(k, mat, rows, uv, towards):
    """One thin sheet from rows of points, lit and wound to face a point."""
    m, pts = len(rows[0]), [p for r in rows for p in r]
    faces = [(i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j) for i in range(len(rows) - 1) for j in range(m - 1)]
    facing = 0
    for a, b, c, _ in faces:
        facing += (pts[b] - pts[a]).cross(pts[c] - pts[a]).dot(towards - pts[a])
    if facing < 0:
        faces = [q[::-1] for q in faces]
    at = lambda q: (uv(q // m, q % m)[0] / 2.3, uv(q // m, q % m)[1] / 1.16)
    k._store(k.detail, mat, pts, faces, [[at(q) for q in face] for face in faces], True)


def _roll(k, mat, f, u, v, d, sides=10):
    """Small stuffed roll along u, for arm pads."""
    cv, cd, hv, hd = sum(v) / 2, sum(d) / 2, (v[1] - v[0]) / 2, (d[1] - d[0]) / 2
    rows = []
    for t, s in ((0, .45), (.08, .86), (.35, 1), (.70, 1), (.92, .86), (1, .45)):
        rows.append([f.at(u[0] + (u[1] - u[0]) * t, cv + hv * s * math.sin(a), cd + hd * s * math.cos(a)) for a in [(j + .5) * math.tau / sides for j in range(sides)]])
    _stitch(k, mat, rows, lambda i, j: (i * .04, j * .018))


def turned(k, x, y0, y1, r=.024, mat=WOOD, segs=9):
    """Turned leg with a ring at the top, a swelling and a small foot. x is its base."""
    h = y1 - y0
    k.lathe(mat, V(x) + UP * y0, [(r * s, h * t) for s, t in (
        (.62, .002), (.72, .02), (.56, .05), (.62, .10), (.98, .50), (1.0, .62), (.72, .70), (1.12, .73), (1.12, .76), (.70, .79), (.80, .84), (1.18, .88), (1.18, 1.0))], segs)


# --- Seats --------------------------------------------------------------------------------

def tub_chair(k, x, z, yaw):
    """Open-armed tub chair, .66 x .63 x .90 m."""
    f = spot(x, 0, z, yaw)
    lean = lambda v: .105 * max(0, v - .36)

    def plan(a, e):
        s, c = math.sin(a), max(0, math.cos(a))
        return math.copysign(abs(s) ** .85, s) * (.268 + e), -.02 - c ** .85 * (.268 + e)

    def height(a):
        t = min(1, max(0, (abs(a) / (math.pi / 2) - .50) / .50))
        return .895 - .015 * (a / .8) ** 2 * (abs(a) < .8) - (.015 if abs(a) >= .8 else 0) - .235 * t * t * (3 - 2 * t)

    # Upholstered shell.
    n = 16
    angles = [math.pi * (i / n - .5) for i in range(n + 1)]
    rings, flat, run = [], [], 0.0
    for i, a in enumerate(angles):
        top = height(a) - .010
        if i:
            run += math.dist(plan(a, 0), plan(angles[i - 1], 0))
        outer = [(q, .35 + (top - .35) * q) for q in (0, .33, .67, 1)]
        ring = [(lean(v), v) for _, v in outer] + [(lean(v) - .046 - .030 * math.sin(q * math.pi) ** .7, v) for q, v in reversed(outer)]
        rings.append([f.at(plan(a, e)[0], v, plan(a, e)[1]) for e, v in ring])
        flat.append([(v, run) for _, v in ring])
    _stitch(k, CLOTH, rings, lambda i, j: flat[i][j % 8])
    # Show-wood rail: over the back, down the sides and forward as the arms.
    path = [(plan(a, lean(height(a)) - .024), height(a), a) for a in angles]
    end = path[-1][0][0]
    front = [((end, .05), .655, 9), ((end, .12), .648, 9), ((end - .004, .19), .640, 9)]
    path = [((-u, d), v, -9) for (u, d), v, _ in reversed(front)] + path + front
    pts = [f.at(u, v, d) for (u, d), v, _ in path]
    ring8 = [(math.cos(q * math.tau / 8 + .39), math.sin(q * math.tau / 8 + .39)) for q in range(8)]
    rows = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = max(-math.pi / 2, min(math.pi / 2, path[i][2]))
        out = f.u * math.sin(a) - f.n * math.cos(a)
        out = (out - t * out.dot(t)).normalized()
        rise = t.cross(out)
        rows.append([p + out * c * .030 + rise * s * .018 for c, s in ring8])
    k._loft(WOOD, rows, True, False, soft=True)
    for s in (-1, 1):
        u = s * (end - .004)
        k.lathe(WOOD, f.at(u - .031, .634, .196), [(.020, 0), (.027, .004), (.027, .058), (.020, .062)], 14, f.u)
        g = Frame(f.at(u, 0, 0), f.n, f.u)
        _roll(k, CLOTH, g, (-.035, .165), (.650, .704), (-.034, .034))
        turned(k, f.at(s * .268, 0, .155), .34, .636, .021)
        turned(k, f.at(s * .235, 0, .222), 0, .31, .027)
        k.tube(WOOD, [f.at(s * (.185 + .055 * t ** 1.8), .32 - .32 * t, -.215 - .115 * t ** 1.8) for t in (0, .25, .5, .75, 1)], [.022, .020, .018, .016, .017], 6)
    # Seat rail and seat.
    back = [plan(a, 0) for a in angles[::2]]
    level = Frame(f.at(0, 0, 0), f.u, UP, f.n)
    rail = [(.27, .262)] + [(u, d) for u, d in reversed(back)] + [(-.27, .262)]
    rail = rail if _area(rail) > 0 else rail[::-1]
    pad(k, WOOD, level, rail, .295, .356, .006, 0, 0)
    pad(k, CLOTH, level, _inset(rail, .010), .350, .442, .028, .018)
    solid(f, (-.31, .31), (-.33, .27), .88)


def _area(pts):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1])) / 2


def high_back(k, x, z, yaw, half=.335):
    """High-backed armchair, .67 x .72 x 1.09 m. A larger half width makes the settee."""
    f = spot(x, 0, z, yaw)
    level = Frame(f.at(0, 0, 0), f.u, UP, f.n)
    pad(k, CLOTH, level, [(-half + .02, -.28), (half - .02, -.28), (half - .02, .275), (-half + .02, .275)], .245, .375, .018, 0)
    # Seat cushions.
    count = 1 if half < .5 else 2
    a, wide = half - .085, 2 * (half - .085) / count
    for i in range(count):
        u0 = -a + wide * i
        pad(k, CLOTH, level, [(u0 + .004, -.20), (u0 + wide - .004, -.20), (u0 + wide - .004, .285), (u0 + .004, .285)], .368, .470, .034, .016)
    # Back, leaning, with a low arched top.
    tilt = math.radians(10)
    up = UP * math.cos(tilt) - f.n * math.sin(tilt)
    lean = Frame(f.at(0, .25, -.215), f.u, f.n * math.cos(tilt) + UP * math.sin(tilt), up)
    arch = [(math.copysign(abs(math.cos(q * math.pi / 12)) ** .35, 6 - q) * half * .97, .74 + .105 * math.sin(q * math.pi / 12) ** .8) for q in range(13)]
    pad(k, CLOTH, lean, [(-half * .97, 0), (half * .97, 0)] + arch, -.065, .062, .030, .016)
    # Arms sweep up into the back.
    side = [(-.265, .25), (.270, .25), (.280, .615), (.15, .628), (0, .650), (-.10, .70), (-.18, .79), (-.245, .93), (-.335, .955), (-.31, .70)]
    for s in (-1, 1):
        g = Frame(f.at(s * (half - .042), 0, 0), f.n, f.u)
        pad(k, CLOTH, g, side, -.046, .046, .024, .004)
        # Turned post standing proud of the arm.
        base = f.at(s * (half - .035), 0, .298)
        k.lathe(WOOD, base, [(r, y) for r, y in ((.014, .002), (.017, .012), (.013, .03), (.020, .13), (.023, .20), (.016, .225), (.026, .24), (.026, .262), (.018, .28), (.021, .40), (.016, .52),
                                                  (.025, .535), (.025, .55), (.018, .57), (.022, .61), (.027, .625), (.022, .645), (.010, .655), (.001, .658))], 12)
        k.tube(WOOD, [f.at(s * (half - .055 + .035 * t * t), .26 - .26 * t, -.235 - .09 * t * t) for t in (0, .33, .67, 1)], [.023, .020, .017, .017], 6)
    if half > .5:
        turned(k, f.at(0, 0, .25), 0, .255, .026)
        turned(k, f.at(0, 0, -.22), 0, .255, .024)
    solid(f, (-half, half), (-.42, .31), 1.08)


def settee(k, x, z, yaw, length=1.52):
    high_back(k, x, z, yaw, length / 2)


# --- Tables -------------------------------------------------------------------------------

def round_table(k, x, z, yaw=0, r=.375):
    """Small round reading table, .71 m high, on four turned legs."""
    f = spot(x, 0, z, yaw)
    k.lathe(WOOD, f.at(0, 0, 0), [(r - .012, .682), (r, .688), (r + .004, .697), (r - .002, .705), (r - .012, .710), (r - .030, .708)], 32)
    # The top is veneered in one direction.
    level = Frame(f.at(0, 0, 0), f.u, UP, f.n)
    ring = [(math.cos(i * math.tau / 32), math.sin(i * math.tau / 32)) for i in range(33)]
    _cloth(k, WOOD, [[level.at(a * q, b * q, .7085) for a, b in ring] for q in (.001, r * .33, r * .66, r - .029)],
           lambda i, j: ((0, r * .33, r * .66, r)[i] * ring[j][0], (0, r * .33, r * .66, r)[i] * ring[j][1]), f.at(0, 2, 0))
    k.lathe(WOOD, f.at(0, 0, 0), [(r - .060, .600), (r - .052, .604), (r - .052, .614), (r - .058, .618), (r - .058, .684)], 32)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        turned(k, f.at((r - .075) * math.cos(a), 0, (r - .075) * math.sin(a)), 0, .690, .027)
    solid(f, (-r + .02, r - .02), (-r + .02, r - .02), .70)
    return Frame(f.at(0, .709, 0), f.u, UP, f.n)


def cloth_square(k, top, r=.375, half=.33):
    """Linen square laid cornerwise, with its points hanging over the edge as in the print."""
    segs, rows = 56, []
    for q in (0, .35, .70, .94, 1.0, 1.02, 1.34, 1.67, 2.0):  # from 1.02 on, a share of what hangs
        row = []
        for j in range(segs + 1):
            a = j * math.tau / segs
            c, t = math.cos(a), math.sin(a)
            far = half / max(abs(c), abs(t))
            hang = max(0, far - r) * max(0, q - 1.02) / .98
            out = min(far, r * min(q, 1)) + (.012 + .10 * hang if q > 1 and far > r else 0)
            row.append(top.at(c * out, t * out, .003 - hang))
        rows.append(row)
    _cloth(k, PAPER, rows, lambda i, j: (i * .05, j * .05), top.at(0, 0, 1))


def side_table(k, x, z, yaw=0, w=1.0, deep=.40):
    """Two-tier table beside a column, for books and papers."""
    f = spot(x, 0, z, yaw)
    a, d = w / 2, deep / 2
    for lo, hi, o in ((.752, .780, .015), (.300, .322, 0)):
        block(k, WOOD, f, (-a - o, a + o), (lo, hi), (-d - o, d + o), .007, .25)
    for s in (-1, 1):
        for t in (-1, 1):
            p = f.at(s * (a - .035), 0, t * (d - .035))
            turned(k, p, 0, .302, .023)
            turned(k, p, .320, .690, .021)
        block(k, WOOD, f, sorted((s * (a - .055), s * (a - .015))), (.688, .753), (-d + .055, d - .055), .004)
    for t in (-1, 1):
        block(k, WOOD, f, (-a + .012, a - .012), (.688, .753), sorted((t * (d - .015), t * (d - .055))), .004, .25)
    solid(f, (-a, a), (-d, d), .78)
    return f


def desk_lamp(k, p):
    """Turned brass lamp with a scalloped cone shade, .40 m high. Returns the baked light."""
    p = V(p)
    k.lathe(BRASS, p, [(.062, 0), (.064, .006), (.056, .014), (.030, .022), (.014, .034), (.011, .060), (.018, .078), (.020, .092), (.012, .108), (.008, .130),
                       (.008, .205), (.015, .212), (.017, .222), (.017, .246), (.010, .250)], 20)
    bulb = p + UP * .285
    k.ball(GLOBE, bulb, .030, 12, (1, 1.25, 1), layer=k.plain)
    # The shade faces inwards. Its cloth is drawn from both sides, so the bulb's baked
    # light shows through it, as it would through silk.
    segs, rows = 48, 7
    grid = []
    for i in range(rows + 1):
        t, row = i / rows, []
        for j in range(segs + 1):
            a = j * math.tau / segs
            r = .040 + .110 * t ** .92 + .0022 * math.cos(a * 24) * (.4 + t)
            row.append(p + V(math.cos(a) * r, .375 - .150 * t - (.014 * abs(math.sin(a * 4)) if i == rows else 0), math.sin(a) * r))
        grid.append(row)
    _cloth(k, SHADE, grid, lambda i, j: (i * .027, j * .013), p + UP * .3)
    k.tube(BRASS, [p + V(math.cos(a) * .040, .377, math.sin(a) * .040) for a in [i * math.tau / 20 for i in range(20)]], .0028, 5, True)
    for i in range(3):
        a = i * math.tau / 3
        k.tube(BRASS, [p + UP * .345, p + V(math.cos(a) * .038, .375, math.sin(a) * .038)], .0018, 4)
    k.tube(BRASS, [p + UP * .315, p + UP * .372], .003, 5)
    return bulb, 10, .022


def writing_table(k, x, z, yaw):
    """Desk 1.10 x .58 x .75 m with a leather top, blotter, stationery rack and lamp.
    The sitter is on the d side. Returns the lamp."""
    f = spot(x, 0, z, yaw)
    a, d, y = .55, .29, .75
    block(k, WOOD, f, (-a, a), (y - .028, y), (-d, d), .008, .2)
    k.sweep(WOOD, [f.at(u, y - .028, v) for u, v in ((-a + .02, -d + .02), (a - .02, -d + .02), (a - .02, d - .02), (-a + .02, d - .02))],
            [(-.010, 0), (-.010, -.018), (.012, -.018), (.018, 0)], UP, True, .3)
    for t in (-1, 1):
        block(k, WOOD, f, (-a + .05, a - .05), (y - .150, y - .030), sorted((t * (d - .032), t * (d - .055))), .004, .25)
    for s in (-1, 1):
        block(k, WOOD, f, sorted((s * (a - .032), s * (a - .055))), (y - .150, y - .030), (-d + .05, d - .05), .004, .25)
        for t in (-1, 1):
            k.box(WOOD, f.at(s * (a - .047), y - .092, t * (d - .047)), (.052, .125, .052), .004)
            turned(k, f.at(s * (a - .047), 0, t * (d - .047)), 0, y - .152, .026)
    # Two drawers with brass knobs.
    for s in (-1, 1):
        u = s * .235
        k.sweep(WOOD, [f.at(q, v, d - .033) for q, v in ((u - .21, y - .137), (u + .21, y - .137), (u + .21, y - .044), (u - .21, y - .044))], [(-.006, 0), (-.003, .006), (.003, .006), (.006, 0)], f.n, True, .25)
        k.lathe(BRASS, f.at(u, y - .09, d - .034), [(.012, 0), (.005, .004), (.005, .012), (.012, .018), (.012, .024), (.004, .029)], 12, f.n)
    top = Frame(f.at(0, y, 0), f.u, UP, f.n)
    # Leather writing surface, cut into squares so that the lamplight falls off across it.
    _sheet(k, LEATHER, top, (-a + .05, a - .05), (-d + .230, d - .035), .0012, (12, 4))
    # Blotter: board, paper and four leather corners.
    block(k, LEATHER, f, (-.215, .215), (y + .001, y + .006), (-.075, .225), .002, .1)
    _sheet(k, PAPER, top, (-.205, .205), (-.065, .215), .0066, (7, 5))
    for s in (-1, 1):
        for t, e in ((-.075, 1), (.225, -1)):
            c = [(s * .215, t), (s * .160, t), (s * .215, t + e * .055)]
            k._store(k.detail, LEATHER, [top.at(*q, .0080) for q in c], [(0, 1, 2) if s * e < 0 else (0, 2, 1)], [[(0, 0)] * 3], False)
    # Letter paper, turned a little, and a pen.
    turn = k.rng.uniform(-.25, .25)
    c, s = math.cos(turn), math.sin(turn)
    leaf = Frame(top.at(.02, .075, 0), top.u * c + top.v * s, UP, top.v * c - top.u * s)
    _sheet(k, PAPER, leaf, (-.065, .065), (-.10, .10), .0092, (2, 3))
    k.tube(WOOD, [leaf.at(.09, -.08, .013), leaf.at(.105, .08, .013)], [.0032, .0045], 6)
    # Stationery rack against the wall.
    lo, hi, p, q = y + .001, y + .185, -d + .01, -d + .200
    block(k, WOOD, f, (-.36, .36), (lo, lo + .010), (p, q), .002, .2)
    block(k, WOOD, f, (-.375, .375), (hi, hi + .014), (p, q + .008), .004, .2)
    block(k, WOOD, f, (-.36, .36), (lo + .01, hi), (p, p + .010), .002, .2)
    for i in range(6):
        u = -.355 + .142 * i
        block(k, WOOD, f, (u - .005, u + .005), (lo + .009, hi + .001), (p + .008, q - .004), .002)
    for i in range(5):
        u = -.284 + .142 * i
        for j in range(k.rng.randint(2, 4)):
            e = -.045 + .022 * j + k.rng.uniform(-.004, .004)
            block(k, PAPER, f, (u + e - .0035, u + e + .0035), (lo + .011, lo + k.rng.uniform(.095, .145)), (p + .015, q - .012 - .012 * k.rng.random()), .001)
    # Inkwell in a brass stand.
    g = f.at(.30, y, -.03)
    k.lathe(BRASS, g, [(.045, .001), (.046, .006), (.038, .010), (.030, .011)], 20)
    k.lathe("RoomV_DarkGlass", g, [(.026, .010), (.028, .014), (.028, .038), (.018, .046)], 16)
    k.lathe(BRASS, g, [(.019, .045), (.020, .050), (.014, .060), (.005, .066), (.001, .067)], 16)
    solid(f, (-a, a), (-d, d), y)
    solid(f, (-.36, .36), (-d, -d + .20), hi + .3, y)
    return desk_lamp(k, f.at(0, hi + .014, -d + .137))


def _sheet(k, mat, f, u, v, d, cells):
    """Flat sheet cut into cells, lit at each corner."""
    n, m = cells
    pts = [f.at(u[0] + (u[1] - u[0]) * i / n, v[0] + (v[1] - v[0]) * j / m, d) for i in range(n + 1) for j in range(m + 1)]
    faces = [(i * (m + 1) + j, (i + 1) * (m + 1) + j, (i + 1) * (m + 1) + j + 1, i * (m + 1) + j + 1) for i in range(n) for j in range(m)]
    if (pts[m + 1] - pts[0]).cross(pts[1] - pts[0]).dot(f.n) < 0:
        faces = [q[::-1] for q in faces]
    k._store(k.detail, mat, pts, faces, [[((q // (m + 1)) * .05, (q % (m + 1)) * .05) for q in face] for face in faces])


# --- Books --------------------------------------------------------------------------------

def book(k, f, u, v, d, wide, high, deep, cell=None, lean=0.0, fore=False):
    """One book, spine to the front (+d), standing at (u, v) with its left edge at u.
    lean tips its top along u. The page edges show above and below,
    and with fore=True behind, for a book that lies on a table."""
    cell = k.rng.randrange(SPINES * ROWS) if cell is None else cell
    r, c = divmod(cell, SPINES)
    across = lambda t: (c + .06 + .88 * t) / SPINES
    along = lambda t: (r + .15 + .83 * t) / ROWS
    plain = ((c + .5) / SPINES, (r + .06) / ROWS)
    cs, sn = math.cos(lean), math.sin(lean)
    at = lambda a, b, e: f.at(u + a * cs + b * sn, v + b * cs - a * sn, d + e)
    e = min(.006, wide * .22)
    arc = [(0, -e), (wide * .18, -e * .3), (wide * .5, 0), (wide * .82, -e * .3), (wide, -e)]
    pts, faces, uvs = [], [], []
    for b in (0, high * .5, high):
        pts += [at(a, b, q) for a, q in arc]
    for i in range(2):
        for j in range(4):
            q = (i * 5 + j, i * 5 + j + 1, i * 5 + j + 6, i * 5 + j + 5)
            faces.append(q)
            uvs.append([(across(arc[x % 5][0] / wide), along((x // 5) / 2)) for x in q])
    back = len(pts)
    pts += [at(a, b, -deep) for a, b in ((0, 0), (wide, 0), (wide, high), (0, high))]
    faces += [(back, 0, 5, 10, back + 3), (4, back + 1, back + 2, 14, 9)]
    uvs += [[plain] * 5, [plain] * 5]
    k._store(k.detail, BOOKS, pts, faces, uvs, True)
    # Leaves, sunk a little below the boards.
    t = min(.0025, wide * .12)
    for b, order in ((high - .003, (0, 1, 2, 3)), (.003, (3, 2, 1, 0))):
        quad = [at(t, b, -e - .001), at(wide - t, b, -e - .001), at(wide - t, b, -deep), at(t, b, -deep)]
        k._store(k.detail, PAPER, quad, [order], [[(0, 0)] * 4])
    if fore:
        k._store(k.detail, PAPER, [at(a, b, -deep + .003) for a, b in ((t, .003), (wide - t, .003), (wide - t, high - .003), (t, high - .003))], [(3, 2, 1, 0)], [[(0, 0)] * 4])


def shelf(k, f, u0, u1, v, clear, back, deep):
    """Fill one shelf with runs of books. Some lean at the end of a run."""
    rng, u = k.rng, u0 + .004
    while u < u1 - .03:
        # Sets of matching volumes among single books.
        same = rng.random() < .35
        n, cell = (rng.randint(4, 9), rng.randrange(SPINES * ROWS)) if same else (rng.randint(3, 8), None)
        wide, high, thick = rng.uniform(.022, .038), rng.uniform(.66, .92) * clear, rng.uniform(.62, .88) * deep
        for _ in range(n):
            if not same:
                wide, high, thick = rng.uniform(.015, .047), rng.uniform(.58, .93) * clear, rng.uniform(.58, .90) * deep
            if u + wide > u1 - .004:
                return
            book(k, f, u, v, back + deep - rng.uniform(.012, .030), wide, high, thick, cell)
            u += wide + .0012
        if rng.random() < .30 and u < u1 - .16:
            wide, high = rng.uniform(.018, .030), rng.uniform(.62, .80) * clear
            a = rng.uniform(.14, .24)
            # It rests its top corner on its neighbour's side.
            book(k, f, u + high * math.sin(a) + .002, v, back + deep - .02, wide, high, .66 * deep, None, -a)
            u += high * math.sin(a) + wide * math.cos(a) + .006 + rng.uniform(.0, .05)


def fill_bookcase(k):
    """Books on the clear shelves measured in the F07 handoff note."""
    f = Frame((0, 0, -6.1), (1, 0, 0), (0, 0, 1))
    for y in (.945, 1.274, 1.594):
        for s in (-1, 1):
            a, b, c = .92, 1.72, 2.52
            for lo, hi in ((a, c - .80 - .018), (b + .018, c)):
                shelf(k, f, *sorted((s * lo, s * hi)), y + .001, .300, .016, .222)
    for y in (.945, 1.247, 1.539, 1.832):
        for lo, hi in ((-.82, -.018), (.018, .82)):
            shelf(k, f, lo, hi, y + .001, .262, .016, .268)


def loose_book(k, top, u, v, turn=0.0, size=(.135, .200, .026), cell=None):
    """A closed book lying flat on a table. top has d upwards."""
    c, s = math.cos(turn), math.sin(turn)
    w, h, t = size
    a, b = top.u * c + top.v * s, top.v * c - top.u * s
    # Lay the standing book on its side: its spine faces along -a.
    g = Frame(top.at(u, v, .001) + a * (-w / 2) + b * (h / 2), top.n, -a, -b)
    book(k, g, 0, 0, 0, t, h, w, cell, fore=True)


def open_book(k, top, u, v, turn=0.0):
    """An open book: two curved blocks of blank leaves on a cloth cover."""
    c, s = math.cos(turn), math.sin(turn)
    g = Frame(top.at(u, v, 0), top.u * c + top.v * s, UP, top.v * c - top.u * s)
    block(k, LEATHER, g, (-.142, .142), (-.102, .102), (.001, .005), .001, .1)
    for side in (-1, 1):
        ring = [(.001, .012), (.018, .021), (.050, .022), (.090, .018), (.134, .011), (.134, .005), (.001, .005)]
        rows = [[g.at(side * a, q, b) for a, b in ring] for q in (-.096, -.032, .032, .096)]
        _stitch(k, PAPER, rows, lambda i, j: (0, 0))


# --- Curtains -----------------------------------------------------------------------------

def window_curtains(k, f, u):
    """Scalloped valance over each light of a pair and a narrow curtain tied back at each
    outer side, all inside the opening. f is the wall's frame and u the pair's centre."""
    half, sill, head = .79, 1.08, 2.10
    room = f.at(u, 1.6, 3)
    for s in (-1, 1):
        # Valance: shallow by the column, deep at the outer side.
        a, b, n, folds, rows = u + s * .058, u + s * (half - .010), 60, 11, 5
        grid = []
        for i in range(n + 1):
            t = i / n
            drop = .150 + .185 * max(0, (t - .52) / .48) ** 1.5 + .026 * abs(math.sin(t * math.pi * 4))
            grid.append([f.at(a + (b - a) * t, head - .012 - drop * j / rows,
                              -.046 + (.005 + .011 * j / rows) * math.sin(t * folds * math.tau) + .004 * math.sin(t * 40 + 3 * j / rows)) for j in range(rows + 1)])
        _cloth(k, SILK, grid, lambda i, j: (j * .05, i * .0135), room)
        k.tube(SILK, [r[rows] - UP * .002 for r in grid[::2]], .0050, 5)
        k.tube(BRASS, [f.at(a - s * .008, head - .014, -.046), f.at(b + s * .008, head - .014, -.046)], .0055, 8)
        # Curtain gathered to the jamb by a cord.
        tie, folds, n, rows, grid = 1.44, 5, 35, 14, []
        for j in range(rows + 1):
            v = head - .02 - (head - .02 - sill - .006) * j / rows
            pull = 1 - .60 * math.exp(-((v - tie) / (.26 if v > tie else .34)) ** 2)
            grid.append([f.at(u + s * (half - .014 - .245 * i / n * pull), v, -.058 + .015 * math.sin(i / n * folds * math.tau + .5 * math.sin(v * 5)) * (.8 + .2 * pull))
                         for i in range(n + 1)])
        _cloth(k, SILK, grid, lambda i, j: (i * .070, j * .0125), room)
        x = half - .014 - .050
        k.tube(SILK, [f.at(u + s * (x + .058 * math.cos(q)), tie + .018 * math.cos(q), -.058 + .024 * math.sin(q)) for q in [i * math.tau / 20 for i in range(20)]], .0058, 6, True)


# --- The room -----------------------------------------------------------------------------

def seat_round(k, x, z, turn=45, seats=4, reach=.68, r=.375):
    """Round table with tub chairs drawn up to it. Returns the table top."""
    top = round_table(k, x, z, turn, r)
    for i in range(seats):
        yaw = turn + 360 * i / seats + k.rng.uniform(-5, 5)
        a = math.radians(yaw)
        # A chair on the +n side of yaw faces back towards the table.
        out = reach + k.rng.uniform(-.015, .025)
        tub_chair(k, x + math.sin(a) * out, z + math.cos(a) * out, yaw)
    return top


def furnish(k, walls, windows):
    """Place everything. Keeps ROUTES in tests/m2c/second_class_library.gd 1.2 m wide.
    Returns the table lamps."""
    SOLIDS.clear()
    lamps = []
    for name, centres in windows.items():
        for u in centres:
            window_curtains(k, walls[name][0], u)
    fill_bookcase(k)
    for s in (-1, 1):
        # Writing tables stand on the piers, so that every window can be approached.
        for z in (-3.175, -.325):
            lamps.append(writing_table(k, s * 8.50, z, s * 90))
            tub_chair(k, s * 7.89, z + k.rng.uniform(-.03, .03), -s * 90 + k.rng.uniform(-6, 6))
        settee(k, s * 8.03, 2.13, 0, 1.48)
        high_back(k, s * 8.26, -5.49, 180 - s * 32)
        if s < 0:
            # Port: a table, a settee group and a table inside the columns, two tables between them.
            a = seat_round(k, -1.98, -2.95)
            b = seat_round(k, -1.98, 2.98)
            settee(k, -1.98, -.62, 180)
            c = round_table(k, -1.98, .22)
            for e in (-1, 1):
                high_back(k, -1.98 + e * .42, 1.10, e * 10)
            d = seat_round(k, -4.22, -1.60)
            g = seat_round(k, -4.22, 1.60, reach=.70)
            column_table = -3.6
        else:
            # Starboard: the same pieces, parted by an aisle that runs straight from the deck
            # stairs, at X 5.5 forward, to the stair door aft. Its line is (5.5, -4.9) to (0, 6).
            a = seat_round(k, 1.75, -2.90)
            b = seat_round(k, 2.50, 3.10)
            high_back(k, 1.25, -1.12, 180)
            c = round_table(k, 1.25, -.35, 0, .29)
            high_back(k, 1.25, .42, 0)
            settee(k, 4.46, -.75, 90)
            d = round_table(k, 3.80, -.60, 0, .28)
            g = seat_round(k, 4.01, 1.46)
            column_table = 3.32
        # Two-tier tables beside the columns nearest the bookcase.
        t = side_table(k, column_table, -3.72, 0, .92, .38)
        upper, lower = Frame(t.at(0, .780, 0), t.u, UP, t.n), Frame(t.at(0, .322, 0), t.u, UP, t.n)
        for i in range(3):
            loose_book(k, Frame(upper.at(0, 0, .0275 * i), upper.u, UP, upper.v), -.24, 0, k.rng.uniform(-.2, .2), (.15, .215, .027))
        loose_book(k, upper, .20, .01, k.rng.uniform(-.4, .4), (.19, .26, .018))
        shelf(k, Frame(lower.o - t.n * .13, t.u, t.n), -.36, .20, .001, .27, .01, .20)
        # Against the aft wall, either side of the stair door.
        settee(k, s * 3.70, 5.65, 0, 1.46)
        settee(k, s * 5.30, 5.65, 0, 1.46)
        h = round_table(k, s * 2.56, 5.70, 0, .30)
        high_back(k, s * 6.65, 5.48, s * 38)
        # Reading matter. None of it has lettering.
        for top, w in ((a, 0), (g, 1)):
            cloth_square(k, top)
            loose_book(k, Frame(top.at(0, 0, .004), top.u, UP, top.v), .02, .05, k.rng.uniform(-.8, .8))
        loose_book(k, b, -.12, .03, .5)
        loose_book(k, Frame(b.at(0, 0, .0275), b.u, UP, b.v), -.11, .04, .25, (.12, .18, .020))
        open_book(k, c, .04, .02, .2 * s)
        loose_book(k, d, .06, -.03, -.5, (.16, .23, .022))
        loose_book(k, h, .02, 0, .3 * s)
    # Along the forward wall, clear of the bookcase and the deck stairs.
    settee(k, 4.02, -5.65, 180, 1.46)
    settee(k, -4.05, -5.65, 180)
    high_back(k, -5.55, -5.63, 174)
    top = round_table(k, -6.28, -5.72, 0, .28)
    loose_book(k, top, 0, .02, .4)
    high_back(k, -7.02, -5.63, 186)
    return lamps
