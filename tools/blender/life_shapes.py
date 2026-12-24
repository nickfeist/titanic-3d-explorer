"""The everyday props that build_life_props.py exports, one function each.

Each prop is built in Godot axes about its own origin: on the floor or table under its
middle, or for a hung prop at its hook. Its front faces -Z. A prop that leans, or hangs,
has its wall at +Z, at the distance given in its note.

Evidence: sizes and shapes follow ordinary British goods of the years before 1912 and are
estimates. None copies a named object from the ship, and none has a maker's or company mark.
"""
import math
import random

from mathutils import Matrix, Vector

from interior_kit import UP, Kit, V
from life_textures import SHEET

PROPS = {}
PRINT = "Prop_Print"


def prop(key, title, places, rests="table", end=14, wall=None, hung=False):
    """places: where it suits. end: metres at which it is no longer drawn."""
    def keep(build):
        PROPS[key] = dict(title=title, places=places, rests=rests, end=end, wall=wall, hung=hung, build=build)
        return build
    return keep


# --- Shapes ---------------------------------------------------------------------------

def turned(x=0, y=0, z=0, yaw=0, pitch=0, roll=0):
    """Move after turning: roll about Z, then pitch about X, then yaw about Y, in degrees."""
    r = [Matrix.Rotation(math.radians(a), 4, axis) for a, axis in ((yaw, "Y"), (pitch, "X"), (roll, "Z"))]
    return Matrix.Translation((x, y, z)) @ r[0] @ r[1] @ r[2]


class At:
    """Build inside with this placing. Unlike Kit.placed it nests and can tilt."""

    def __init__(self, k, matrix):
        self.k, self.m = k, matrix

    def __enter__(self):
        self.was = self.k._place
        self.k._place = self.was @ self.m if self.was else self.m

    def __exit__(self, *_):
        self.k._place = self.was


def rbox(k, mat, c, size, r=.01, seg=3, soft=True, step=None, n=None):
    """Box with rounded edges and corners, lofted along its longest side."""
    s = V(size) * .5
    long = max(range(3), key=lambda i: s[i])
    a, b = [i for i in range(3) if i != long]
    r = min(r, *(q * .98 for q in s))
    rings = []
    turns = [math.pi / 2 * i / seg for i in range(seg + 1)]
    count = n or max(1, math.ceil((2 * s[long] - 2 * r) / (step or 9)))
    stations = [(-s[long] + r - r * math.cos(t), r * math.sin(t)) for t in turns]
    stations += [(-s[long] + r + (2 * s[long] - 2 * r) * i / count, r) for i in range(1, count)]
    stations += [(s[long] - r + r * math.sin(t), r * math.cos(t)) for t in turns]
    for along, q in stations:
        ring = []
        for sa, sb, start in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)):
            for t in turns:
                w = start * math.pi / 2 + t
                p = V(0, 0, 0)
                p[long] = along
                p[a], p[b] = sa * (s[a] - r) + q * math.cos(w), sb * (s[b] - r) + q * math.sin(w)
                ring.append(V(c) + p)
        rings.append(ring)
    k._loft(mat, rings, True, False, soft=soft)


def oval(k, mat, base, profile, sx=1.0, sz=1.0, segs=28, bend=None, soft=True):
    """Turned shape from (radius, height), squeezed to an oval. bend(angle, radius, height)
    adds to the height, for a curled brim."""
    rings = []
    for r, h in profile:
        r = max(r, 1e-4)
        rings.append([V(base) + V(r * sx * math.cos(a), h + (bend(a, r, h) if bend else 0), r * sz * math.sin(a))
                      for a in [i * math.tau / segs for i in range(segs)]])
    k._loft(mat, rings, True, False, soft=soft)


def smooth(points, n=4):
    """Catmull-Rom curve through points."""
    pts = [V(p) for p in points]
    out = []
    for i in range(len(pts) - 1):
        a, b, c, d = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for j in range(n):
            t = j / n
            out.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out + [pts[-1]]


def rope(k, path, r, sides=8, closed=False, mat="Prop_Rope"):
    """Rope with its lay in the texture: one tile round it, and 4.2 diameters along."""
    path, rings, normal = [V(p) for p in path], [], None
    n = len(path)
    for i, p in enumerate(path):
        t = ((path[(i + 1) % n] if closed or i < n - 1 else p) - (path[i - 1] if closed or i else p)).normalized()
        if normal is None:
            normal = t.cross(UP if abs(t.y) < .9 else V(1, 0, 0)).normalized()
        normal = (normal - t * normal.dot(t)).normalized()
        b = t.cross(normal)
        rings.append([p + (normal * math.cos(q * math.tau / sides) + b * math.sin(q * math.tau / sides)) * r for q in range(sides)])
    along = [0.0]
    for i in range(n if closed else n - 1):
        along.append(along[-1] + (path[(i + 1) % n] - path[i]).length / (8.4 * r))
    if closed:
        along = [a * round(along[-1]) / along[-1] for a in along]
    faces, uvs = [], []
    for i in range(n if closed else n - 1):
        for j in range(sides):
            q, m = (j + 1) % sides, (i + 1) % n
            faces.append((i * sides + j, i * sides + q, m * sides + q, m * sides + j))
            uvs.append([(along[i], j / sides), (along[i], (j + 1) / sides), (along[i + 1], (j + 1) / sides), (along[i + 1], j / sides)])
    if not closed:
        for i, order in ((0, range(sides - 1, -1, -1)), (n - 1, range(sides))):
            faces.append(tuple(i * sides + j for j in order))
            uvs.append([(along[i], .5)] * sides)
    k._solid(k.detail, mat, [p for ring in rings for p in ring], faces, uvs, True)


def leaf(k, front, back, w, l, lift=None, t=.0004, n=(8, 8), mat=PRINT, turn=0):
    """A sheet of paper lying face up, with its foot towards the reader at -Z... +Z is its
    top. lift(a, b) gives its height for a, b from -.5 to .5. turn=1 lays the print sideways."""
    lift = lift or (lambda a, b: 0)
    nx, nz = n
    verts, faces, uvs = [], [], []
    for y in (t, 0):
        verts += [V((i / nx - .5) * w, lift(i / nx - .5, j / nz - .5) + y, (j / nz - .5) * l) for j in range(nz + 1) for i in range(nx + 1)]
    m = (nx + 1) * (nz + 1)

    def uv(key, i, j, mirror):
        u0, v0, u1, v1 = SHEET[key]
        a, b = i / nx, 1 - j / nz       # Read from +Z: the top of the page is at -Z
        if mirror:
            a = 1 - a
        if turn:
            a, b = 1 - b, a
        e = .002
        return (u0 + e + (u1 - u0 - 2 * e) * a, v0 + e + (v1 - v0 - 2 * e) * b)

    for j in range(nz):
        for i in range(nx):
            q = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            faces.append(tuple(b * (nx + 1) + a for a, b in q))
            uvs.append([uv(front, a, b, False) for a, b in q])
            faces.append(tuple(m + b * (nx + 1) + a for a, b in reversed(q)))
            uvs.append([uv(back, a, b, True) for a, b in reversed(q)])
    rim = [(i, 0) for i in range(nx)] + [(nx, j) for j in range(nz)] + [(i, nz) for i in range(nx, 0, -1)] + [(0, j) for j in range(nz, 0, -1)]
    for (a, b), (c, d) in zip(rim, rim[1:] + rim[:1]):
        x, y = b * (nx + 1) + a, d * (nx + 1) + c
        faces.append((x, y, m + y, m + x))
        uvs.append([uv(front, a, b, False)] * 4)
    k._solid(k.detail, mat, verts, faces, uvs)


def plate(k, key, w, l, t=.0004, r=.004, back=None, mat=PRINT, seg=4):
    """A flat card with rounded corners, lying face up."""
    out = []
    for sx, sz, s in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)):
        for i in range(seg + 1):
            a = (s + i / seg) * math.pi / 2
            out.append((sx * (w / 2 - r) + r * math.cos(a), sz * (l / 2 - r) + r * math.sin(a)))
    m = len(out)
    verts = [V(x, t, z) for x, z in out] + [V(x, 0, z) for x, z in out]

    def uv(name, x, z, mirror):
        u0, v0, u1, v1 = SHEET[name]
        a = .5 - x / w if mirror else .5 + x / w
        return (u0 + (u1 - u0) * (.01 + .98 * a), v0 + (v1 - v0) * (.01 + .98 * (.5 - z / l)))

    faces = [tuple(range(m - 1, -1, -1)), tuple(range(m, 2 * m))] + [(i, (i + 1) % m, m + (i + 1) % m, m + i) for i in range(m)]
    uvs = [[uv(key, *out[i], False) for i in range(m - 1, -1, -1)], [uv(back or key, *q, True) for q in out]]
    uvs += [[uv(key, *out[i], False)] * 4 for i in range(m)]
    k._solid(k.detail, mat, verts, faces, uvs)


def extrude(k, mat, outline, t, soft=False, edge=0.0):
    """A flat piece cut to an (x, y) outline, t thick about z = 0, with eased edges."""
    m = len(outline)
    cx, cy = sum(p[0] for p in outline) / m, sum(p[1] for p in outline) / m

    def inset(e):
        out = []
        for i in range(m):
            a, b, c = Vector(outline[i - 1]), Vector(outline[i]), Vector(outline[(i + 1) % m])
            n = (b - a).normalized() + (c - b).normalized()
            n = Vector((-n.y, n.x)).normalized() if n.length > 1e-6 else Vector((0, 0))
            out.append(b + n * e * sign)
        return out

    area = sum(outline[i - 1][0] * outline[i][1] - outline[i][0] * outline[i - 1][1] for i in range(m))
    sign = 1 if area > 0 else -1
    rows = [(inset(edge), -t / 2), (outline, -t / 2 + edge), (outline, t / 2 - edge), (inset(edge), t / 2)] if edge else [(outline, -t / 2), (outline, t / 2)]
    k._loft(mat, [[V(x, y, z) for x, y in o] for o, z in rows], True, False, soft=soft)


def folded(k, mat, width, depth, layers, t, wave=.004, sag=.006, n=10):
    """Cloth folded back and forth. The folds run along x, and x = +-width/2 are its edges."""
    pts, half = [], depth / 2 - t * .55
    for i in range(layers):
        y, s = t * (.5 + i * 1.04), 1 if i % 2 else -1
        for j in range(7):
            q = j / 6
            pts.append((s * half * (1 - 2 * q) * (1 - .012 * i), y))
        if i < layers - 1:
            for a in (-45, 0, 45):
                pts.append((-s * (half * (1 - .012 * i) + t * .52 * math.cos(math.radians(a))), y + t * .52 * (1 + math.sin(math.radians(a)))))
    path = [Vector(p) for p in pts]
    left, right = [], []
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        q = Vector((-d.y, d.x)) * t * .47
        left.append(p + q)
        right.append(p - q)
    ring = left + right[::-1]
    top = max(p.y for p in ring)
    rings = []
    rng = k.rng
    phase = [rng.uniform(0, 6) for _ in range(4)]
    for i in range(n + 1):
        x = (i / n - .5) * width
        row = []
        for p in ring:
            h = p.y / top
            droop = sag * h * (abs(2 * i / n - 1) ** 4)
            w = wave * h * (math.sin(x * 21 + phase[0] + p.x * 6) + .6 * math.sin(p.x * 27 + phase[1] + x * 9))
            out = 1 + .012 * math.sin(phase[2] + p.y / t * 2.1)
            row.append(V(x * out, max(p.y + w * .6 - droop, 0), p.x * (1 + .01 * math.sin(phase[3] + x * 14))))
        rings.append(row)
    k._loft(mat, rings, True, False, soft=True)
    return top


def strap(k, mat, path, w, t, n):
    """A flat strap bent along a path in one plane. n is that plane's normal, and the
    strap is w wide along it."""
    e = t * .3
    k.sweep(mat, path, [(-t / 2, -w / 2 + e), (-t / 2 + e, -w / 2), (t / 2 - e, -w / 2), (t / 2, -w / 2 + e), (t / 2, w / 2 - e), (t / 2 - e, w / 2), (-t / 2 + e, w / 2), (-t / 2, w / 2 - e)], n)


def band(k, mat, base, profile, segs=36):
    """A turned ring from a closed (radius, height) section, open in the middle."""
    rings = [[V(base) + V(q * math.cos(a), h, q * math.sin(a)) for a in [i * math.tau / segs for i in range(segs)]] for q, h in profile]
    k._loft(mat, rings, True, True, soft=True)


def ring(c, r, axis=UP, n=20, sx=1.0):
    axis = V(axis).normalized()
    x = axis.cross(V(0, 0, 1) if abs(axis.z) < .9 else V(1, 0, 0)).normalized()
    y = axis.cross(x)
    return [V(c) + x * math.cos(a) * r * sx + y * math.sin(a) * r for a in [i * math.tau / n for i in range(n)]]


# --- On deck --------------------------------------------------------------------------

@prop("rug_folded", "Travelling rug, folded", "Deck chairs and benches, library, staterooms", "seat or floor", 30)
def rug(k):
    top = folded(k, "Prop_Tartan", .44, .33, 5, .017)
    for i in range(40):           # Fringe along one edge
        z = (i / 39 - .5) * .30
        y = .013 + .017 * 1.04 * (i % 5)
        with At(k, turned(.218, y, z)):
            k.tube("Prop_TartanFringe", [V(0, 0, 0), V(.016, -.003, k.rng.uniform(-.004, .004)), V(.034, max(-y + .003, -.014), k.rng.uniform(-.008, .008))], [.0026, .0022, .0030], 4)


@prop("blanket_folded", "Wool blanket, folded", "Deck chairs, third-class cabin, any berth. Dyed: set wash", "seat or floor", 30)
def blanket(k):
    folded(k, "Prop_Wool", .46, .36, 4, .024, wave=.005, sag=.010)


def book(k, w, h, t, cover, gilt=True):
    """Closed book lying flat, its spine at -x and its head at -z."""
    b = .0028
    for y in (b / 2, t - b / 2):
        rbox(k, cover, (.002, y, 0), (w, b, h), .0012, 2)
    hump = [(-w / 2 + .010, 0), (-w / 2 + .002, .0002), (-w / 2 - .004, t * .22), (-w / 2 - .0058, t * .5), (-w / 2 - .004, t * .78), (-w / 2 + .002, t - .0002), (-w / 2 + .010, t),
            (-w / 2 + .010, t - b * .9), (-w / 2 - .0005, t * .75), (-w / 2 - .002, t * .5), (-w / 2 - .0005, t * .25), (-w / 2 + .010, b * .9)]
    k._loft(cover, [[V(x, y, z) for x, y in hump] for z in (-h / 2, 0, h / 2)], True, False, soft=True)
    # Leaves: the lines run along the edges.
    u0, v0, u1, v1 = SHEET["leaves"]
    x0, x1, z = -w / 2 + .0005, w / 2 - .0035, h / 2 - .0035
    c = [V(x, y, q) for y in (b, t - b) for x, q in ((x0, -z), (x1, -z), (x1, z), (x0, z))]
    faces, uvs = [(3, 2, 1, 0), (4, 5, 6, 7)], [[(u0 + .01, v0 + .01)] * 4] * 2
    for i in range(4):
        j = (i + 1) % 4
        faces.append((i, j, 4 + j, 4 + i))
        uvs.append([(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    k._solid(k.detail, PRINT, c, faces, uvs)
    if gilt:
        for q in (-.40, -.34, .34, .40):
            k.box("Prop_Gilt", (-w / 2 - .0054, t / 2, q * h), (.0014, t * .52, .0012), 0)
        e = .010
        for x, q, sx, sz in ((0, -h / 2 + e, w - 2 * e, .0008), (0, h / 2 - e, w - 2 * e, .0008), (-w / 2 + e + .003, 0, .0008, h - 2 * e), (w / 2 - e + .002, 0, .0008, h - 2 * e)):
            k.box("Prop_Gilt", (x + .002, t, q), (sx, .0004, sz), 0)


@prop("book_closed", "Book, closed", "Library, café, deck chairs, staterooms. Dyed: set wash", "table or seat", 12)
def book_closed(k):
    book(k, .132, .198, .027, "Prop_BookCloth")


@prop("book_stack", "Three books, stacked", "Library, staterooms", "table", 14)
def book_stack(k):
    y = 0
    for w, h, t, cover, yaw in ((.152, .228, .034, "Prop_BookGreen", 4), (.132, .200, .026, "Prop_BookRed", -11), (.118, .178, .022, "Prop_BookBlue", 17)):
        with At(k, turned(.004, y, 0, yaw)):
            book(k, w, h, t, cover)
        y += t + .0004


@prop("book_open", "Book, open and face up", "Library, café, benches", "table or seat", 12)
def book_open(k):
    for s in (-1, 1):
        rbox(k, "Prop_BookGreen", (s * .072, .0018, 0), (.136, .003, .206), .0012, 2)
    k.box("Prop_BookGreen", (0, .0016, 0), (.016, .003, .206), .001)
    u0, v0, u1, v1 = SHEET["pages"]
    for s in (-1, 1):
        # The leaves rise from the gutter and fall to the edge.
        curve = [(.001, .012 + .002 * (s > 0)), (.012, .021), (.030, .0245), (.060, .0225), (.095, .0165), (.129, .010 + .002 * (s < 0))]
        row = len(curve)
        verts = [V(s * x, y, z) for z in (-.098, 0, .098) for x, y in curve] + [V(s * x, .003, z) for z in (-.098, 0, .098) for x, _ in curve]
        faces, uvs, m = [], [], 3 * row
        low, high = (v0, (v0 + v1) / 2) if s > 0 else ((v0 + v1) / 2, v1)
        at = lambda i: (u0 + .003 + (u1 - u0 - .006) * ((verts[i].x / .129 if s > 0 else 1 + verts[i].x / .129)), low + .003 + (high - low - .006) * (.5 - verts[i].z / .196))
        for j in range(2):
            for i in range(row - 1):
                q = (j * row + i, (j + 1) * row + i, (j + 1) * row + i + 1, j * row + i + 1)
                faces += [q, tuple(m + a for a in reversed(q))]
                uvs += [[at(a) for a in q], [at(0)] * 4]
        a0, b0, a1, b1 = SHEET["leaves"]
        rim = [i for i in range(row)] + [row * 2 - 1] + [2 * row + i for i in range(row - 1, -1, -1)] + [row]
        for a, b in zip(rim, rim[1:] + rim[:1]):
            faces.append((a, b, m + b, m + a))
            uvs.append([(a0, b1), (a1, b1), (a1, b0), (a0, b0)])
        if s < 0:
            faces, uvs = [tuple(reversed(f)) for f in faces], [list(reversed(u)) for u in uvs]
        k._solid(k.detail, PRINT, verts, faces, uvs, True)
    k.tube("Prop_Ribbon", smooth([(.002, .0135, -.09), (.004, .0225, 0), (.010, .0235, .07), (.012, .017, .101), (.016, .0015, .120), (.024, .0012, .150)], 3), .0014, 4)


def lock(k, x, y, z, w=.034, h=.030):
    """A brass case lock on a front face at -z."""
    rbox(k, "Prop_Brass", (x, y, z), (w, h, .005), .002, 2)
    k.lathe("Prop_Brass", (x, y - h * .10, z - .002), [(.0075, 0), (.0070, .0022), (.004, .0026)], 14, V(0, 0, -1))
    k.box("Prop_Ink", (x, y - h * .10, z - .0050), (.0016, .006, .0012), 0)
    rbox(k, "Prop_Brass", (x, y + h * .42, z - .003), (w * .55, h * .5, .005), .0018, 2)


@prop("suitcase", "Leather suitcase, standing", "Staterooms, deck entrances, General Room", "floor", 40)
def suitcase(k):
    w, h, d = .58, .37, .165
    rbox(k, "Prop_Hide", (0, h / 2, -.034), (w, h, d - .070), .016, 3)
    rbox(k, "Prop_Hide", (0, h / 2, .050), (w, h, .064), .016, 3)
    rbox(k, "Prop_HideDark", (0, h / 2, .015), (w - .010, h - .010, d - .04), .014, 3)
    for x in (-1, 1):
        for y in (0, 1):
            for z in (-.0765, .0765):       # Caps sewn over the corners
                s = V(x * (w / 2 - .030), y * h + (.030 if not y else -.030), z)
                rbox(k, "Prop_HideDark", s, (.064, .064, .016 if z < 0 else .016), .008, 3)
                for a in (-1, 1):
                    k.ball("Prop_Brass", (s.x + a * .020, s.y - a * (x if y else -x) * .020, z * 1.108), .0028, 6, (1, 1, .5))
    # Handle and locks are on top, over the join.
    for x in (-.075, .075):
        rbox(k, "Prop_Brass", (x, h + .003, -.012), (.030, .007, .024), .002, 2)
        k.tube("Prop_Brass", ring((x, h + .013, -.012), .009, (1, 0, 0), 12), .0022, 6, True)
    grip = smooth([(-.075, h + .018, -.012), (-.062, h + .034, -.012), (0, h + .040, -.012), (.062, h + .034, -.012), (.075, h + .018, -.012)], 5)
    k.tube("Prop_HideDark", grip, [.004 + .006 * min(1, 2.4 * min(i, len(grip) - 1 - i) / len(grip)) for i in range(len(grip))], 10)
    for x in (-.20, .20):
        rbox(k, "Prop_Brass", (x, h + .002, .000), (.042, .006, .050), .002, 2)
        rbox(k, "Prop_Brass", (x, h + .006, -.010), (.020, .006, .022), .002, 2)
    with At(k, turned(.13, .22, -.0822, 0, -90) @ turned(yaw=184)):
        plate(k, "label", .085, .085, .0006, .003)


@prop("cabin_trunk", "Cabin trunk, canvas and wood", "Third-class cabin, staterooms, General Room, deck entrances", "floor", 50)
def cabin_trunk(k):
    w, h, d = .88, .36, .50
    rbox(k, "Prop_Canvas", (0, .012 + (h - .10) / 2, 0), (w, h - .10, d), .006, 2)
    rbox(k, "Prop_Canvas", (0, h - .042, 0), (w, .084, d), .008, 2)
    k.box("Prop_HideDark", (0, h - .0865, 0), (w + .004, .006, d + .004), .001)
    for y, t in ((h - .098, .018), (h - .073, .018), (.025, .022)):       # Bound edges
        rbox(k, "Prop_HideDark", (0, y, 0), (w + .008, t, d + .008), .003, 2)
    for x in (-.30, 0, .30):
        rbox(k, "Prop_TrunkWood", (x, h + .004, 0), (.048, .012, d + .018), .004, 2)
        for z in (-1, 1):
            rbox(k, "Prop_TrunkWood", (x, .135, z * (d / 2 + .004)), (.048, .195, .012), .004, 2)
            for y in (.05, .21):
                k.ball("Prop_Brass", (x, y, z * (d / 2 + .010)), .0055, 8, (1, 1, .5))
            k.ball("Prop_Brass", (x, h + .010, z * .19), .0055, 8, (1, .5, 1))
    for x in (-1, 1):
        for z in (-1, 1):
            for y in (.022, h - .012):
                rbox(k, "Prop_Brass", (x * (w / 2 - .022), y, z * (d / 2 - .022)), (.056, .036, .056), .007, 3)
        for z in (-.09, .09):
            rbox(k, "Prop_HideDark", (x * (w / 2 + .004), .19, z), (.010, .050, .040), .003, 2)
        k.tube("Prop_HideDark", smooth([(x * (w / 2 + .008), .19, -.09), (x * (w / 2 + .024), .178, -.045), (x * (w / 2 + .028), .174, 0), (x * (w / 2 + .024), .178, .045), (x * (w / 2 + .008), .19, .09)], 4), .009, 8)
    lock(k, 0, h - .095, -d / 2 - .012, .060, .056)
    for x in (-.17, .17):
        rbox(k, "Prop_Brass", (x, h - .085, -d / 2 - .007), (.030, .075, .008), .003, 2)
    with At(k, turned(-.15, .155, -d / 2 - .0002, 0, -90) @ turned(yaw=175)):
        plate(k, "label", .10, .10, .0006, .003)


@prop("travel_bag", "Leather travelling bag", "Staterooms, deck entrances, General Room", "floor or seat", 40)
def travel_bag(k):
    w, d, h = .42, .21, .235
    rings = []
    for y, sx, sz in ((.004, .93, .86), (.0, .97, .93), (.012, 1.0, 1.0), (.05, 1.02, 1.05), (.10, 1.01, 1.02), (.15, .985, .84), (.19, .965, .54), (.222, .95, .26), (h, .95, .17)):
        row = []
        for i in range(36):
            a = i * math.tau / 36
            c, s = math.cos(a), math.sin(a)
            p = .42
            row.append(V(math.copysign(abs(c) ** p, c) * w / 2 * sx, y, math.copysign(abs(s) ** p, s) * d / 2 * sz
                         * (1 - .10 * (y > .08) * math.exp(-(c / .5) ** 2) * (1 if abs(s) > .4 else 0))))
        rings.append(row)
    k._loft("Prop_Hide", rings, True, False, soft=True)
    for z in (-1, 1):
        rbox(k, "Prop_Brass", (0, h + .003, z * .008), (w * .955, .014, .011), .003, 2)
        for x in (-.075, .075):
            k.tube("Prop_Brass", ring((x, .205, z * .058), .010, (1, 0, .1), 12), .0022, 6, True)
            rbox(k, "Prop_HideDark", (x, .180, z * .066), (.026, .044, .010), .003, 2)
        up = .325 if z < 0 else .315
        path = smooth([(-.075, .208, z * .060), (-.066, .265, z * .045), (-.038, up - .010, z * .022), (0, up, z * .016), (.038, up - .010, z * .022), (.066, .265, z * .045), (.075, .208, z * .060)], 4)
        k.tube("Prop_HideDark", path, .0062, 8)
    lock(k, 0, h + .000, -.017, .036, .026)
    for x in (-1, 1):
        for z in (-1, 1):
            k.lathe("Prop_Brass", (x * .16, 0, z * .07), [(.007, 0), (.008, .004), (.007, .008)], 10)


@prop("hat_box", "Leather hat box", "Staterooms, first-class deck entrances", "floor or seat", 35)
def hat_box(k):
    oval(k, "Prop_HideDark", (0, 0, 0), [(.150, 0), (.157, .003), (.160, .010), (.160, .150), (.150, .152)], 1, .88, 40)
    oval(k, "Prop_HideDark", (0, .150, 0), [(.160, 0), (.1645, .001), (.1645, .044), (.161, .052), (.150, .057), (.08, .061), (.0001, .062)], 1, .88, 40)
    for y in (.004, .148, .192):
        oval(k, "Prop_Hide", (0, y, 0), [(.158, 0), (.1655, .001), (.1668, .005), (.1655, .009), (.158, .010)], 1, .88, 40)
    strap(k, "Prop_Hide", smooth([(0, .010, -.1425), (0, .15, -.1445), (0, .195, -.146), (0, .213, -.128), (0, .2135, 0), (0, .213, .128), (0, .195, .146), (0, .010, .1425)], 3), .022, .003, V(1, 0, 0))
    k.tube("Prop_Hide", smooth([(0, .213, -.050), (0, .232, -.034), (0, .238, 0), (0, .232, .034), (0, .213, .050)], 4), .0055, 8)
    k.tube("Prop_Brass", ring((0, .120, -.1475), .013, (0, 0, 1), 4, 1.1), .0022, 6, True)


@prop("bucket_wood", "Wooden deck bucket", "All open decks", "floor", 45)
def bucket_wood(k):
    h, n = .27, 16
    wall = lambda y: .118 + .030 * y / h
    k.lathe("Prop_BucketWood", (0, 0, 0), [(wall(0) - .012, .010), (wall(0) - .006, 0), (wall(0), .002), (wall(.09), .09, 1), (wall(.18), .18, 1), (wall(h), h - .003, 1), (wall(h) - .004, h),
                                           (wall(h) - .015, h), (wall(h) - .018, h - .004), (wall(.03) - .018, .030), (.0001, .029)], 48, flute=(n, .022))
    for y in (.045, .205):
        r = wall(y) + .0015
        band(k, "Prop_Galvanised", (0, y, 0), [(r - .004, 0), (r + .0005, .001), (r + .0025, .013), (r + .002, .024), (r - .004, .025)], 40)
    for s in (-1, 1):
        rbox(k, "Prop_BucketWood", (s * (wall(h) - .004), h + .012, 0), (.018, .056, .056), .008, 3)
    path = smooth([(-.150, .278, .030), (-.160, .274, 0), (-.158, .285, -.040), (-.120, .305, -.110), (-.045, .300, -.160), (.045, .300, -.160), (.120, .305, -.110), (.158, .285, -.040), (.160, .274, 0), (.150, .278, .030)], 5)
    rope(k, path, .0075)
    for s in (-1, 1):
        k.ball("Prop_Rope", (s * .155, .277, .030), .0135, 10)


@prop("bucket_steel", "Galvanised bucket", "Open decks, Boiler Room", "floor", 45)
def bucket_steel(k):
    h = .255
    r = lambda y: .098 + .047 * y / h
    k.lathe("Prop_Galvanised", (0, 0, 0), [(.092, .010), (.095, 0), (.099, 0), (r(.02), .020), (r(.10), .10), (r(.107) + .002, .107), (r(.114), .114), (r(.2), .20), (r(h), h), (r(h) + .004, h + .003), (r(h) + .003, h + .007), (r(h) - .002, h + .004),
                                            (r(h) - .003, h - .004), (r(.012) - .003, .014), (.0001, .013)], 44)
    for s in (-1, 1):
        rbox(k, "Prop_Galvanised", (s * (r(.225) + .002), .228, 0), (.006, .034, .040), .002, 2)
        k.tube("Prop_Iron", ring((s * (r(.24) + .009), .238, 0), .008, (0, 0, 1), 10), .0025, 5, True)
    reach = r(.24) + .010
    # The bail rests on the rim.
    k.tube("Prop_Iron", smooth([(-reach, .240, 0), (-reach + .004, .250, -.030), (-.125, .268, -.095), (-.060, .270, -.150), (.060, .270, -.150), (.125, .268, -.095), (reach - .004, .250, -.030), (reach, .240, 0)], 4), .0032, 7)
    k.lathe("Prop_ToolWood", (-.048, .270, -.151), [(.007, 0), (.010, .006), (.011, .048), (.010, .090), (.007, .096)], 12, V(1, 0, 0))


@prop("rope_coil", "Coil of rope", "Forecastle, well decks, poop, Boat Deck", "floor", 45)
def rope_coil(k):
    r, path, rng = .0125, [], k.rng
    for turn in range(9):
        layer, i = divmod(turn, 3)
        for q in range(26):
            t = q / 26
            a = (turn + t) * math.tau
            rad = .185 + (i + t if i < 2 else 2 + t * (0 if layer == 2 else -1)) * r * 1.95 * (-1 if layer % 2 else 1) + (.049 if layer % 2 else 0)
            y = r + layer * r * 1.75 + (r * 1.75 * t ** 3 if i == 2 and layer < 2 else 0)
            path.append(V(rad * math.cos(a), y + rng.uniform(-.0008, .0008), rad * math.sin(a) * (1 + .02 * math.sin(a * 2))))
    end = path[-1]
    path += smooth([end + V(.012, .002, .05), end + V(.035, -.012, .10), end + V(.075, -.040, .13), V(end.x + .11, r, end.z + .16), V(end.x + .16, r, end.z + .15)], 4)
    rope(k, path, r)
    k.tube("Prop_Cotton", [path[-3] + (path[-1] - path[-3]) * t for t in (.35, .5, .75, .9)], r * 1.09, 8)


@prop("rope_quoits", "Rope quoits", "Boat Deck, promenades, poop", "floor or seat", 25)
def quoits(k):
    for x, z, y, pitch, yaw in ((-.055, .02, .012, 0, 0), (.095, -.03, .012, 0, 40), (.030, .055, .0265, 6.5, 65)):
        with At(k, turned(x, y, z, yaw, pitch)):
            rope(k, ring((0, 0, 0), .078, n=28), .012, 8, True)
            a = math.radians(yaw * 3)
            k.tube("Prop_Cotton", [V(.078 * math.cos(a + t), 0, .078 * math.sin(a + t)) for t in (-.22, -.07, .07, .22)], .0131, 8)


@prop("mop", "Cotton mop, leaning", "Open decks, near a wall or rail", "floor", 40, wall=.30)
def mop(k):
    top, foot = V(0, 1.29, .283), V(0, .080, -.02)
    way = (top - foot).normalized()
    k.lathe("Prop_ToolWood", foot, [(.0125, 0), (.0135, .1), (.0135, 1.18), (.0125, 1.235), (.007, 1.246)], 14, way)
    k.lathe("Prop_Galvanised", foot - way * .035, [(.022, 0), (.030, .008), (.030, .030), (.018, .050), (.0145, .075), (.0125, .076)], 18, way)
    rng = k.rng
    for i in range(64):
        a, reach = i * 2.39996, .055 + .115 * math.sqrt((i + .5) / 64)
        d = V(math.cos(a), 0, math.sin(a) * .85)
        side = V(-d.z, 0, d.x) * rng.uniform(-.03, .03)
        start = foot - way * .030 + d * .017
        path = smooth([start, start + d * .022 + V(0, -.012, 0), foot * 1 + d * reach * .62 + side * .4 + V(0, -foot.y + .024 + .010 * rng.random(), 0),
                       V(foot.x, 0, foot.z) + d * reach + side + V(0, .005 + .004 * rng.random(), 0), V(foot.x, 0, foot.z) + d * (reach + .03) + side * 1.9 + V(0, .0045, 0)], 2)
        rope(k, path, .0044, 5, mat="Prop_CottonCord")


@prop("deck_broom", "Deck scrubbing broom, leaning", "Open decks, near a wall or rail", "floor", 40, wall=.34)
def deck_broom(k):
    top, foot = V(0, 1.32, .318), V(0, .060, .0)
    way = (top - foot).normalized()
    rbox(k, "Prop_BucketWood", (0, .063, 0), (.30, .034, .072), .009, 3)
    k.lathe("Prop_ToolWood", foot, [(.013, 0), (.0135, .1), (.0135, 1.24), (.012, 1.285), (.007, 1.296)], 14, way)
    k.lathe("Prop_BucketWood", foot + way * .010, [(.022, 0), (.022, .016), (.0145, .034)], 16, way)
    rng = k.rng
    for i in range(15):
        for j in range(4):
            x, z = (i - 7) * .0195, (j - 1.5) * .0165
            lean = V(x * .09 + rng.uniform(-.003, .003), 0, z * .25 + rng.uniform(-.003, .003))
            k.tube("Prop_Bristle", [V(x, .050, z), V(x, .025, z) + lean * .5, V(x, 0, z) + lean], [.0058, .0068, .0088], 7)


@prop("hand_lantern", "Oil hand lamp", "Decks, crew spaces, Boiler Room. hand_lantern_lit.tscn is the lit one", "floor or table", 45)
def hand_lantern(k):
    m = "Prop_Galvanised"
    k.lathe(m, (0, 0, 0), [(.070, 0), (.074, .003), (.074, .012), (.068, .018), (.068, .052), (.063, .062), (.040, .070), (.036, .080), (.048, .086), (.050, .094), (.038, .098)], 36)
    k.lathe("Prop_Brass", (0, .096, 0), [(.022, 0), (.024, .006), (.018, .014), (.011, .020), (.004, .021)], 20)
    k.lathe("Prop_Glass", (0, .094, 0), [(.040, 0), (.052, .025), (.055, .055), (.050, .088), (.040, .110), (.0385, .110), (.0485, .088), (.0535, .055), (.0505, .025), (.0385, 0)], 28)
    k.lathe(m, (0, .200, 0), [(.050, 0), (.052, .004), (.044, .012), (.034, .018), (.034, .040), (.048, .046), (.050, .052), (.030, .066), (.012, .072), (.0001, .073)], 32)
    k.lathe("Prop_Brass", (.030, .062, -.038), [(.011, -.006), (.011, .006), (.0085, .009), (.0001, .010)], 14)       # Filler cap
    for a in (45, 135, 225, 315):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        k.tube(m, [V(.049 * c, .090, .049 * s), V(.066 * c, .118, .066 * s), V(.067 * c, .180, .067 * s), V(.050 * c, .204, .050 * s)], .0028, 6)
    k.tube(m, ring((0, .148, 0), .0675, n=32), .0025, 6, True)
    for s in (-1, 1):
        k.tube(m, ring((s * .037, .232, 0), .006, (0, 0, 1), 8), .002, 5, True)
    k.tube(m, smooth([(-.042, .232, 0), (-.060, .255, .012), (-.052, .300, .030), (0, .325, .040), (.052, .300, .030), (.060, .255, .012), (.042, .232, 0)], 7), .0028, 6)
    k.lathe("Prop_Flame", (0, .118, 0), [(.0035, 0), (.0075, .008), (.0070, .015), (.0035, .027), (.0004, .036)], 10)


# --- Paper and games ------------------------------------------------------------------

@prop("newspaper_folded", "Newspaper, folded", "Any table or seat, deck chairs", "table or seat", 14)
def newspaper_folded(k):
    w, l = .285, .200
    lift = lambda i: (lambda a, b: .0016 * i + .010 * max(0, b + .18) ** 1.5 * i * .55 + .0012 * math.sin(a * 7 + i) * (b + .5))
    for i in range(6):
        with At(k, turned(.0012 * math.sin(i * 2.1), 0, .0008 * i)):
            leaf(k, "front" if i == 5 else "inner", "inner", w - .0015 * (5 - i), l, lift(i), .0011, (10, 8), "Prop_PrintHalf")
    ends = [[V(x * w, .0052 + .0052 * math.cos(t) , -l / 2 - .0035 * math.sin(t)) for t in [math.pi * i / 6 for i in range(7)]] + [V(x * w, .001, -l / 2 + .004), V(x * w, .0094, -l / 2 + .004)] for x in (-.5, 0, .5)]
    k._loft("Prop_Newsprint", ends, True, False, soft=True)


@prop("newspaper_open", "Newspaper, spread open", "Library and General Room tables, 0.8 m or wider", "table", 16)
def newspaper_open(k):
    for i, (yaw, lift) in enumerate(((0, 0), (1.6, .0012))):
        for s in (-1, 1):
            wave = lambda a, b, s=s, i=i: lift + .0008 + .010 * math.exp(-((a * s + .5) / .10) ** 2) * (.6 + .4 * i) + .0035 * (1 + math.sin(b * 8 + a * 5 + i * 2 + s)) * (.35 + a * s) ** 2 \
                + (.020 * max(0, a * s + b - .62) ** 1.3 if i else 0)
            with At(k, turned(0, 0, 0, yaw)):
                with At(k, turned(s * .185, 0, 0)):
                    leaf(k, "front" if s > 0 else "inner", "inner", .37, .545, wave, .0004, (14, 12))


@prop("letter", "Letter, envelope and pen", "Writing desks, library, café, staterooms", "table", 10)
def letter(k):
    fold = lambda a, b: .0004 + .0035 * abs(math.sin(math.pi * (b + .5) * 1.5)) ** .8 * .8 + .003 * max(0, b * a + .05)
    with At(k, turned(-.045, 0, 0, 9)):
        leaf(k, "letter", "letter", .128, .196, fold, .0003, (6, 12))
    with At(k, turned(.075, .0004, -.035, -14)):
        leaf(k, "envelope", "envelope", .146, .100, lambda a, b: .0012 * (1 - 4 * a * a) * (1 - 4 * b * b), .0012, (6, 4))
    with At(k, turned(.055, .0044, .070, -36)):
        k.lathe("Prop_Ink", (-.070, 0, 0), [(.0020, 0), (.0032, .010), (.0040, .05), (.0040, .09), (.0032, .125), (.0014, .150)], 10, V(1, 0, 0))
        k.lathe("Prop_Brass", (.068, 0, 0), [(.0040, -.006), (.0042, .008), (.0034, .014)], 10, V(1, 0, 0))
        k.lathe("Prop_Steel", (.080, 0, 0), [(.0030, 0), (.0026, .010), (.0004, .026)], 8, V(1, 0, 0))


@prop("letters_tied", "Letters tied with ribbon", "Staterooms, third-class cabin, writing desks", "table", 10)
def letters_tied(k):
    y = 0
    for i in range(7):
        with At(k, turned(k.rng.uniform(-.003, .003), y, k.rng.uniform(-.003, .003), k.rng.uniform(-3, 3))):
            leaf(k, "envelope", "envelope", .146 - .004 * (i % 3), .100 - .003 * (i % 2), None, .0030, (1, 1))
        y += .0032
    t = .0010
    for a, b, half in ((V(1, 0, 0), V(0, 0, 1), .0745), (V(0, 0, 1), V(1, 0, 0), .052)):
        out = [a * -half + UP * .0, a * -half + UP * (y + .0004), a * half + UP * (y + .0004), a * half]
        strap(k, "Prop_Ribbon", out, .007, t, b)
    for s in (-1, 1):
        k.tube("Prop_Ribbon", smooth([(0, y + .002, 0), (s * .014, y + .010, .006), (s * .026, y + .008, .002), (s * .016, y + .003, -.004), (0, y + .002, 0)], 4), .0019, 5)
        k.tube("Prop_Ribbon", smooth([(0, y + .002, 0), (s * .010, y + .003, .014), (s * .020, y + .0018, .030)], 3), .0018, 5)


@prop("postcards", "Three postcards", "General Room, library, staterooms, café", "table", 9)
def postcards(k):
    for x, z, y, yaw, face in ((-.05, .01, 0, 12, "postcard"), (.035, -.025, .0009, -17, "envelope"), (.050, .045, .0018, 5, "postcard")):
        with At(k, turned(x, y, z, yaw)):
            plate(k, face, .138, .088, .0006, .0012, seg=2)


@prop("playing_cards", "Card game in progress", "General Room, library, crew tables", "table", 9)
def playing_cards(k):
    size = (.063, .088)
    for i, (x, z, yaw) in enumerate(((-.03, .00, 14), (.02, -.02, -9), (.005, .035, 78), (.055, .02, 31))):
        with At(k, turned(x, .0004 * i, z, yaw)):
            plate(k, f"card{i}", *size, .0004, .004, "back")
    with At(k, turned(-.135, 0, -.045, -8)):
        for i in range(4):
            with At(k, turned(.0006 * math.sin(i * 3), .0032 * i, 0, 1.2 * math.sin(i * 2))):
                plate(k, "back", *size, .0030, .004)
    for hand, (hx, hz, turn) in enumerate(((.02, .165, 0), (-.01, -.165, 180))):
        with At(k, turned(hx, 0, hz, turn)):
            for i in range(5):
                a = (i - 2) * 9
                with At(k, turned(-.075 * math.sin(math.radians(-a)), .0004 * i, .075 - .075 * math.cos(math.radians(a)), -a)):
                    plate(k, "back", *size, .0004, .004, f"card{5 + hand * 3 + i % 3}")


@prop("card_pack", "Pack of cards", "General Room, library, crew tables", "table", 9)
def card_pack(k):
    for i in range(6):
        with At(k, turned(.0008 * math.sin(i * 2.7), .0030 * i, .0008 * math.cos(i * 1.9), 1.4 * math.sin(i * 2.2))):
            plate(k, "back", .063, .088, .0029, .004)
    with At(k, turned(.052, 0, .024, 34)):
        plate(k, "card0", .063, .088, .0004, .004, "back")


# --- Crockery and food ----------------------------------------------------------------

def handle(k, mat, x, y0, y1, out, r, dz=0, sides=8):
    k.tube(mat, smooth([(x - .002, y1, dz), (x + out * .75, y1 + .004, dz), (x + out, (y0 + y1) / 2 + .006, dz), (x + out * .6, y0 + .002, dz), (x - .002, y0, dz)], 5), r, sides)


@prop("cup_saucer", "Cup of tea and saucer", "Café, library, staterooms", "table", 10)
def cup_saucer(k):
    k.lathe("Prop_China", (0, 0, 0), [(.026, .002), (.028, 0), (.031, 0), (.032, .004), (.056, .009), (.072, .017), (.074, .0185), (.0725, .0195), (.055, .0125), (.030, .0075), (.0001, .0070)], 40)
    band(k, "Prop_GiltLine", (0, .0187, 0), [(.0700, -.0008), (.0722, .0006), (.0732, .0008), (.0738, 0)], 40)
    c = V(.002, .0072, 0)
    k.lathe("Prop_China", c, [(.017, .002), (.019, 0), (.021, 0), (.0205, .005), (.029, .013), (.036, .028), (.0395, .045), (.0415, .056), (.0408, .0570), (.0395, .0560), (.0375, .045), (.034, .029), (.027, .015), (.0001, .009)], 36)
    band(k, "Prop_GiltLine", c + UP * .0560, [(.0408, -.003), (.0418, -.0022), (.0418, .0003), (.0409, .0012), (.0398, .0004)], 36)
    k.lathe("Prop_Tea", c + UP * .0440, [(.0370, -.0006), (.0373, 0), (.0001, .0002)], 28)
    with At(k, turned(yaw=-35)):
        handle(k, "Prop_China", .040, .020, .048, .024, .0030)
    with At(k, turned(-.008, .0150, .053, 8)):
        spoon(k)


def spoon(k):
    k.sweep("Prop_Silver", smooth([(-.034, .0015, 0), (0, .0025, 0), (.030, .001, 0), (.046, .003, 0)], 3), [(-.0016, 0), (-.0012, .0012), (.0012, .0012), (.0016, 0)], UP)
    with At(k, turned(-.044, .0008, 0)):
        oval(k, "Prop_Silver", (0, 0, 0), [(.004, 0), (.0085, .0018), (.0105, .0038), (.0098, .0038), (.0075, .0024), (.0001, .0012)], 1.35, .9, 16)


@prop("teapot", "China teapot", "Café, library, staterooms", "table", 12)
def teapot(k):
    k.lathe("Prop_China", (0, 0, 0), [(.036, .003), (.040, 0), (.043, 0), (.043, .006), (.058, .020), (.071, .044), (.074, .064), (.069, .085), (.054, .102), (.042, .108), (.040, .112), (.036, .112)], 40)
    k.lathe("Prop_China", (0, .1105, 0), [(.0405, 0), (.041, .003), (.036, .008), (.020, .014), (.008, .017), (.006, .022), (.010, .027), (.0105, .031), (.007, .036), (.0001, .0375)], 32)
    band(k, "Prop_GiltLine", (0, .109, 0), [(.0410, -.0020), (.0425, -.0008), (.0422, .0012), (.0405, .0018)], 40)
    k.tube("Prop_China", smooth([(-.060, .034, 0), (-.090, .048, 0), (-.104, .074, 0), (-.118, .100, 0), (-.132, .108, 0)], 4), [.018, .017, .016, .0145, .013, .012, .011, .010, .0095, .009, .0085, .008, .0078, .0076, .0075, .0078, .0082], 14)
    k.lathe("Prop_Ink", (-.1325, .1082, 0), [(.0055, 0), (.0055, .0006)], 12, V(-.86, .5, 0))
    handle(k, "Prop_China", .062, .036, .094, .050, .0060, sides=10)


@prop("plate_used", "Plate, knife and fork", "Café, General Room, staterooms", "table", 11)
def plate_used(k):
    k.lathe("Prop_China", (0, 0, 0), [(.060, .003), (.064, 0), (.068, 0), (.070, .004), (.088, .012), (.122, .019), (.1245, .0205), (.122, .0215), (.088, .0155), (.076, .009), (.066, .0065), (.0001, .0060)], 48)
    band(k, "Prop_BlueLine", (0, .0207, 0), [(.1165, -.0002), (.1185, .0004), (.1215, .0010), (.1230, .0008), (.1238, 0)], 48)
    with At(k, turned(.014, .0125, -.012, 8, 5)):
        rbox(k, "Prop_Bone", (0, .004, .080), (.017, .010, .080), .004, 3)
        k._loft("Prop_Silver", [[V(x * w + .0015, .004 + y, z) for x, y in ((-1, 0), (0, .0011), (1, 0), (0, -.0011))] for z, w in ((.042, .006), (.030, .0085), (-.04, .0095), (-.075, .0080), (-.090, .0025))], True, False)
    with At(k, turned(-.020, .0125, -.012, -6, 5)):
        k.sweep("Prop_Silver", smooth([(0, .0035, .112), (0, .0055, .060), (0, .0040, 0), (0, .0030, -.030)], 3), [(-.0045, 0), (-.0030, .0022), (.0030, .0022), (.0045, 0)], UP)
        rbox(k, "Prop_Silver", (0, .0040, -.040), (.021, .0022, .022), .001, 2)
        for i in range(4):
            x = (i - 1.5) * .0060
            k.sweep("Prop_Silver", smooth([(x, .0030, -.045), (x, .0020, -.072), (x, .0045, -.096)], 3), [(-.0013, 0), (-.0009, .0016), (.0009, .0016), (.0013, 0)], UP)
    for i in range(9):
        a, r = i * 2.4, .018 + .042 * k.rng.random()
        k.ball("Prop_Crust", (r * math.cos(a) + .01, .0072, r * math.sin(a)), k.rng.uniform(.0009, .0022), 5, (1, .7, 1.2))


@prop("enamel_mug", "Enamel mug", "Boiler Room, third class, crew spaces, decks", "table or floor", 14)
def enamel_mug(k):
    k.lathe("Prop_CrewEnamel", (0, 0, 0), [(.036, .003), (.039, 0), (.041, .002), (.0415, .020), (.0425, .080), (.0415, .0805), (.0405, .020), (.038, .005), (.0001, .0045)], 32)
    band(k, "Prop_EnamelBlue", (0, .080, 0), [(.0412, -.004), (.0432, -.003), (.0440, 0), (.0430, .0022), (.0412, .0015)], 32)
    k.lathe("Prop_Tea", (0, .050, 0), [(.0400, 0), (.0001, .0002)], 24)
    k.sweep("Prop_CrewEnamel", smooth([(.041, .066, 0), (.064, .070, 0), (.072, .048, 0), (.060, .022, 0), (.0405, .018, 0)], 5), [(-.0015, -.006), (.0015, -.006), (.0022, 0), (.0015, .006), (-.0015, .006)], V(0, 0, 1))


@prop("bottle", "Glass bottle, corked", "General Room, crew spaces, Boiler Room", "table or floor", 14)
def bottle(k):
    k.lathe("Prop_BottleGlass", (0, 0, 0), [(.022, .012), (.030, .002), (.0345, .001), (.0365, .006), (.0370, .020), (.0370, .135), (.0355, .152), (.0270, .172), (.0165, .190), (.0142, .205), (.0142, .236), (.0172, .238), (.0176, .248), (.0160, .252), (.0120, .252)], 32)
    k.lathe("Prop_Cork", (0, .250, 0), [(.0105, 0), (.0112, .010), (.0100, .012), (.0001, .012)], 16)


@prop("lunch_tin", "Lunch tin", "Boiler Room, crew spaces, General Room", "table or floor", 16)
def lunch_tin(k):
    rbox(k, "Prop_WornTin", (0, .036, 0), (.205, .072, .128), .022, 4)
    rbox(k, "Prop_WornTin", (0, .078, 0), (.211, .026, .134), .012, 4)
    rbox(k, "Prop_WornTin", (0, .067, 0), (.214, .005, .137), .0024, 2)
    for x in (-.060, .060):
        k.tube("Prop_Iron", ring((x, .094, 0), .006, (0, 0, 1), 10), .0018, 5, True)
    k.tube("Prop_Iron", smooth([(-.060, .097, 0), (-.056, .101, -.024), (-.034, .0945, -.050), (.034, .0945, -.050), (.056, .101, -.024), (.060, .097, 0)], 4), .0022, 6)
    rbox(k, "Prop_WornTin", (0, .070, -.068), (.026, .030, .005), .002, 2)
    for x in (-.055, .055):
        k.tube("Prop_WornTin", [V(x - .015, .066, .0685), V(x + .015, .066, .0685)], .0034, 8)


@prop("tea_can", "Tea can with a cup lid", "Boiler Room, crew spaces", "table or floor", 16)
def tea_can(k):
    k.lathe("Prop_EnamelBlue", (0, 0, 0), [(.048, .003), (.052, 0), (.054, .002), (.055, .012), (.055, .140), (.050, .152), (.046, .156), (.046, .164), (.044, .165)], 36)
    k.lathe("Prop_EnamelBlue", (0, .160, 0), [(.0478, -.002), (.0492, -.001), (.0485, .036), (.0465, .040), (.0001, .041)], 36)
    band(k, "Prop_Iron", (0, .1585, 0), [(.0480, -.0015), (.0502, -.0005), (.0502, .0015), (.0480, .002)], 36)
    k.tube("Prop_EnamelBlue", smooth([(.047, .190, 0), (.066, .190, 0), (.068, .172, 0), (.048, .168, 0)], 4), .0026, 6)
    for s in (-1, 1):
        rbox(k, "Prop_EnamelBlue", (0, .136, s * .0555), (.018, .022, .005), .002, 2)
        k.tube("Prop_Iron", ring((0, .138, s * .060), .005, (1, 0, 0), 8), .0017, 5, True)
    # The wire handle has fallen to one side.
    k.tube("Prop_Iron", smooth([(0, .140, -.062), (-.035, .141, -.060), (-.080, .134, -.040), (-.094, .130, 0), (-.080, .134, .040), (-.035, .141, .060), (0, .140, .062)], 4), .0020, 6)
    k.lathe("Prop_ToolWood", (-.0935, .1305, -.032), [(.004, 0), (.0062, .005), (.0068, .032), (.0062, .059), (.004, .064)], 10, V(0, 0, 1))


# --- Clothes --------------------------------------------------------------------------

def button(k, p, n, r=.010, mat="Prop_Horn"):
    k.lathe(mat, p, [(r * .9, 0), (r, .0015), (r * .85, .0034), (r * .6, .0026), (.0001, .0024)], 14, n)


@prop("coat_hung", "Overcoat on a brass hook", "Cabins, General Room and entrances, on a wall. Dyed: set wash", "wall hook", 30, wall=0.0, hung=True)
def coat_hung(k):
    # The hook, and the coat's loop over it. The wall is at z = 0 and the coat hangs at -z.
    rbox(k, "Prop_Brass", (0, .010, -.003), (.030, .070, .006), .003, 2)
    k.tube("Prop_Brass", smooth([(0, .000, -.004), (0, -.012, -.030), (0, -.004, -.050), (0, .014, -.054)], 5), .0048, 8)
    k.ball("Prop_Brass", (0, .017, -.054), .0075, 10)
    phases = [(3, .3, .30), (5, 1.7, .32), (8, 4.0, .22), (11, 2.2, .16)]

    # (height, half width, half depth, depth of the folds, middle z)
    shape = [(-.012, .034, .020, .00, -.034), (-.030, .066, .032, .05, -.040), (-.060, .108, .044, .10, -.050), (-.105, .150, .056, .13, -.062), (-.160, .176, .064, .15, -.070),
             (-.240, .186, .070, .17, -.076), (-.340, .184, .073, .20, -.080), (-.460, .186, .076, .24, -.083), (-.580, .192, .079, .28, -.086), (-.700, .199, .083, .32, -.089),
             (-.820, .206, .087, .35, -.092), (-.930, .211, .090, .38, -.095), (-1.030, .214, .092, .40, -.097), (-1.036, .206, .084, .40, -.097), (-1.000, .180, .060, .40, -.097)]
    n, rings = 72, []
    for y, w, d, deep, z in shape:
        row = []
        for i in range(n):
            a = i * math.tau / n
            fold = sum(q * math.sin(f * a + p + y * 1.1) for f, p, q in phases)
            back = .55 if math.sin(a) > 0 else 1.0       # Flatter against the wall
            r = 1 + deep * fold * back
            q = min(z + math.sin(a) * d * r, -.006)
            row.append(V(math.cos(a) * w * (1 + deep * fold * .45), y - .012 * math.sin(3 * a + 1) * (y < -.9), q))
        rings.append(row)
    k._loft("Prop_CoatWool", rings, True, False, soft=True)

    def front(x, y):
        """The cloth's front face at a height, for what is sewn to it."""
        for upper, lower in zip(rings, rings[1:]):
            if lower[0].y <= y <= upper[0].y:
                t = (upper[0].y - y) / max(1e-6, upper[0].y - lower[0].y)
                row = [p.lerp(q, t) for p, q in zip(upper, lower)]
                near = sorted((p for p in row if p.z < -.03 - .02 * (y < -.08)), key=lambda p: abs(p.x - x))[:2]
                return min(p.z for p in near)
        return -.06

    # The front edge overlaps to one side, with a line of buttons.
    edge = [V(.018 + .010 * math.sin(y * 5), y, front(.018, y) - .0035) for y in [-.30 - .07 * i for i in range(11)]]
    k.sweep("Prop_CoatWool", edge, [(-.018, -.006), (-.018, .001), (.004, .0045), (.010, .003), (.011, -.006)], V(0, 0, -1))
    for y in (-.345, -.475, -.605):
        button(k, (-.010, y, front(-.010, y) - .0025), V(0, 0, -1), .0125)
    # Collar turned down over the lapels.
    for s in (-1, 1):
        outline = [(s * .004, -.028), (s * .050, -.034), (s * .078, -.072), (s * .085, -.120), (s * .104, -.130), (s * .098, -.168), (s * .064, -.215), (s * .026, -.290), (s * .008, -.300), (s * .012, -.200), (s * .010, -.100)]
        m = len(outline)
        top = [V(x, y, front(x, y) - .0125) for x, y in outline]
        low = [p + V(0, 0, .018) for p in top]
        # A fan from the middle follows the curve of the cloth.
        c = sum(outline[i][0] for i in range(m)) / m, sum(outline[i][1] for i in range(m)) / m
        mid = V(c[0], c[1], front(*c) - .0165)
        verts = top + low + [mid, mid + V(0, 0, .021)]
        faces = [(i, (i + 1) % m, 2 * m) for i in range(m)] + [(m + (i + 1) % m, m + i, 2 * m + 1) for i in range(m)] + [((i + 1) % m, i, m + i, m + (i + 1) % m) for i in range(m)]
        uvs = [[(verts[i].y / 2.3, verts[i].x / 1.16) for i in f] for f in faces]
        k._solid(k.detail, "Prop_CoatWool", verts, faces, uvs, True)
        # Sleeve: it hangs from the shoulder, forward of the side.
        arm = smooth([(s * .112, -.098, -.062), (s * .166, -.180, -.086), (s * .196, -.320, -.104), (s * .204, -.460, -.116), (s * .198, -.590, -.132), (s * .190, -.690, -.142)], 5)
        rows = []
        for i, p in enumerate(arm):
            t = i / (len(arm) - 1)
            rad = .050 + .014 * math.sin(math.pi * min(1, t * 1.5)) - .006 * t
            rad *= .45 + .55 * min(1, t / .16)
            crease = .004 * math.exp(-((t - .58) / .16) ** 2)
            rows.append([p + V(math.cos(a) * rad * .92, 0, math.sin(a) * rad * .72) * (1 + .07 * math.sin(3 * a + 9 * t) + crease * 14 * math.sin(t * 95 + 2 * a))
                         + V(0, s * math.cos(a) * rad * .5 * (1 - t), 0) for a in [j * math.tau / 20 for j in range(20)]])
        last = rows[-1]
        c = sum(last, V(0, 0, 0)) / 20
        rows += [[c + (p - c) * .84 for p in last], [c + (p - c) * .78 + V(0, .05, 0) for p in last]]
        k._loft("Prop_CoatWool", rows, True, False, soft=True)
        cuff = [c + (p - c) * 1.05 for p in rows[-6]]
        k._loft("Prop_CoatWool", [cuff, [q + V(0, -.008, 0) + (q - c) * .02 for q in cuff], [c + (p - c) * 1.055 + V(0, .003, 0) for p in last], [c + (p - c) * .98 + V(0, .001, 0) for p in last]], True, False, soft=True)
        for i in range(2):
            button(k, c + V(s * .022, .030 + .022 * i, -.0405), V(0, 0, -1), .0075)
        # Pocket flap
        x, y = s * .105, -.545
        z = front(x, y) - .006
        with At(k, turned(x, y, z, 0, 0, -s * 5)):
            rbox(k, "Prop_CoatWool", (0, 0, 0), (.120, .046, .010), .004, 2)
    k.tube("Prop_CoatVelvet", smooth([(-.018, -.020, -.044), (-.009, .001, -.050), (0, .005, -.045), (.009, .001, -.050), (.018, -.020, -.044)], 3), .0026, 6)


@prop("coat_folded", "Coat, folded over", "Seats and berths in any room, deck chairs. Dyed: set wash", "seat or floor", 25)
def coat_folded(k):
    top = folded(k, "Prop_CoatWool", .46, .32, 3, .030, wave=.010, sag=.014, n=14)
    arm = smooth([(-.20, top - .002, .060), (-.10, top + .010, .035), (.02, top + .012, .005), (.12, top + .010, -.030), (.205, top - .006, -.075)], 5)
    rows = []
    for i, p in enumerate(arm):
        t = i / (len(arm) - 1)
        rows.append([p + V(.25 * math.sin(a), 0, math.sin(a)) * (.062 - .008 * t) + V(0, max(math.cos(a), -.4) * .017 * (1 + .25 * math.sin(t * 24 + a)), 0) for a in [j * math.tau / 18 for j in range(18)]])
    c = sum(rows[-1], V(0, 0, 0)) / 18
    rows += [[c + (p - c) * .8 for p in rows[-1]], [c + (p - c) * .7 + V(-.03, 0, .006) for p in rows[-1]]]
    k._loft("Prop_CoatWool", rows, True, False, soft=True)
    for i in range(3):
        button(k, V(.168 - .020 * i, top + .0205 - .0005 * i, -.088 + .008 * i), UP, .0070)


@prop("bowler_hat", "Bowler hat", "Tables, seats and berths, all classes", "table or seat", 20)
def bowler(k):
    curl = lambda a, r, h: .020 * (abs(math.cos(a)) ** 2.4) * max(0, (r - .098) / .040) if r > .098 else 0
    oval(k, "Prop_Felt", (0, 0, 0), [(.088, .014), (.090, .003), (.110, .0004), (.130, .003), (.1385, .0085), (.1405, .0125), (.1385, .0145), (.1290, .0095), (.110, .0055), (.0945, .0075), (.0925, .014), (.0930, .045),
                                     (.0915, .072), (.0855, .096), (.0720, .116), (.0500, .129), (.0250, .1345), (.0001, .1355)], .92, 1.10, 48, curl)
    oval(k, "Prop_Ribbon", (0, .0085, 0), [(.0900, 0), (.0945, .0005), (.0948, .030), (.0930, .0315), (.0900, .031)], .92, 1.10, 48)
    with At(k, turned(-.0885, .024, .004)):
        rbox(k, "Prop_Ribbon", (0, 0, 0), (.007, .031, .034), .0028, 2)


@prop("flat_cap", "Tweed cap", "General Room, third-class cabin, Boiler Room, decks. Dyed: set wash", "table or seat", 20)
def flat_cap(k):
    rings = []
    for r, y, fwd in ((.078, .010, 0), (.084, .002, 0), (.088, .006, 0), (.089, .022, 0), (.096, .034, -.002), (.107, .043, -.005), (.113, .051, -.008), (.110, .058, -.012), (.094, .066, -.016), (.066, .071, -.017), (.030, .0735, -.017), (.0002, .074, -.017)):
        rings.append([V(math.cos(a) * r * .97, y - .010 * max(0, -math.sin(a)) * min(1, (y - .02) / .03) * (y > .02) + .0022 * math.sin(8 * a) * (.09 < r < .112) + .0014 * math.sin(3 * a + r * 60), math.sin(a) * r * 1.08 + fwd) for a in [i * math.tau / 40 for i in range(40)]])
    k._loft("Prop_Tweed", rings, True, False, soft=True)
    k.lathe("Prop_Tweed", (0, .0725, -.017), [(.0085, 0), (.0080, .0035), (.0045, .0055), (.0001, .006)], 14)
    # Peak: a crescent out over the brow, meeting the crown.
    rows = []
    for i in range(17):
        t = i / 16
        a = math.pi * (1.08 + .84 * t)
        reach = .070 * math.sin(math.pi * t) ** .7
        inner = V(math.cos(a) * .082, .011, math.sin(a) * .091)
        d = V(math.cos(a) * .55, 0, math.sin(a)).normalized()
        out = inner + d * (reach + .006)
        drop = -.008 * math.sin(math.pi * t)
        rows.append([inner + V(0, .004, 0), inner.lerp(out, .6) + V(0, .003 + drop * .4, 0), out + V(0, drop + .001, 0), out + V(0, drop - .002, 0), inner.lerp(out, .6) + V(0, -.002 + drop * .4, 0), inner + V(0, -.002, 0)])
    k._loft("Prop_Tweed", rows, True, False, soft=True)


def rose(k, mat, c, way, r):
    """Cupped rings of petals round a bud, opening along `way`."""
    x = way.cross(UP).normalized()
    z = way.cross(x)
    at = lambda a, q, h: c + (x * math.cos(a) + z * math.sin(a)) * q * r + way * h * r
    for n, turn, foot, wide, high, curl in ((5, .0, .25, .98, .30, .10), (5, .63, .22, .76, .48, .05), (4, .2, .18, .53, .60, .0), (3, .9, .12, .32, .68, -.06)):
        rings = []
        for t, side in ((0, 0), (.6, 0), (1, 0), (1, 1), (.5, 1)):
            row = []
            for j in range(20):
                a = j * math.tau / 20
                lobe = abs(math.cos(n * (a + turn) / 2)) ** .45           # Notched between petals
                q = foot + (wide - foot) * math.sin(t * math.pi / 2) * (.80 + .20 * lobe) - .045 * side
                row.append(at(a, q, high * t ** 1.3 * (.72 + .28 * lobe) - curl * max(0, t - .7) * 3 + .03 * side))
            rings.append(row)
        k._loft(mat, rings, True, False, soft=True)


@prop("ladys_hat", "Lady's wide hat with roses", "Staterooms, library, first-class seats", "table or seat", 25)
def ladys_hat(k):
    wave = lambda a, r, h: (.020 * math.sin(a * 2 + .6) + .008 * math.sin(3 * a)) * max(0, (r - .10) / .12) ** 1.6 + (.028 * max(0, (r - .10) / .12) ** 2)
    oval(k, "Prop_Straw", (0, 0, 0), [(.084, .016), (.086, .003), (.10, .0005), (.14, .001), (.18, .004), (.208, .009), (.2115, .0115), (.208, .0130), (.18, .0078), (.14, .0050), (.10, .0055), (.0905, .010), (.0900, .030),
                                      (.0895, .062), (.0830, .082), (.0640, .095), (.0350, .100), (.0001, .101)], 1.0, .96, 52, wave)
    oval(k, "Prop_RibbonRose", (0, .008, 0), [(.087, 0), (.0930, .001), (.0950, .010), (.0930, .019), (.0942, .028), (.0925, .037), (.087, .038)], 1.0, .96, 48)
    rng = k.rng
    for i, (a, y, r) in enumerate(((200, .034, .030), (228, .038, .034), (256, .032, .029), (216, .064, .025), (243, .066, .024))):
        t = math.radians(a)
        c = V(math.cos(t) * .100, y, math.sin(t) * .098)
        way = V(math.cos(t), .55, math.sin(t)).normalized()
        rose(k, "Prop_Rose" if i % 2 else "Prop_RosePale", c, way, r)
    for a, y in ((188, .022), (272, .020), (236, .012), (206, .012), (258, .056)):
        t = math.radians(a)
        c, d = V(math.cos(t) * .108, y, math.sin(t) * .106), V(math.cos(t), -.1, math.sin(t))
        side = V(-d.z, .35, d.x).normalized()
        k._loft("Prop_Leaf", [[c + d * (.045 * q) + side * w * s + UP * h for s, h in ((-1, 0), (0, .003), (1, 0), (0, -.0008))] for q, w in ((0, .002), (.3, .012), (.6, .013), (.85, .007), (1, .0005))], True, False, soft=True)


def shoe(k, s, leather, length, shaft, laces=5, heel=.024, width=1.0, toe=1.0):
    """One boot or shoe, toe towards -z. s is -1 for the left. shaft: height of the top."""
    L = length
    inner = lambda t: s * .010 * math.sin(math.pi * min(1, t * 1.05))           # The last curves inwards
    # (along from the heel, half width, height of the upper)
    table = [(.0, .020, .055), (.03, .027, .066), (.10, .0315, .074), (.22, .031, .078), (.36, .0305, .076), (.50, .035, .064), (.64, .041, .053), (.78, .040, .045), (.90, .031 * toe, .037), (.97, .019 * toe, .028), (1.0, .006 * toe, .018)]
    z = lambda t: L * (.5 - t)
    lift = lambda t: .009 + (heel - .009) * max(0, min(1, (.46 - t) / .20)) + .006 * max(0, (t - .74) / .26) ** 2
    rows = []
    for t, w, h in table:
        y0 = lift(t)
        rows.append([V(-inner(t) + w * width * math.copysign(abs(math.cos(a)) ** .8, math.cos(a)), y0 + (h - .006) * (max(0, math.sin(a)) ** .72), z(t)) for a in [math.pi * i / 14 for i in range(15)]]
                    + [V(-inner(t) - w * width * .9, y0 - .002, z(t)), V(-inner(t) + w * width * .9, y0 - .002, z(t))])
    k._loft(leather, rows, True, False, soft=True)
    # Shaft: rises round the ankle and is open at the top.
    zc, y0 = z(.17), lift(.1)
    legs = []
    low = shaft < .12
    steps = [(.040, .044, .062, -.010), (.066, .034, .054, -.004), (.085, .0315, .046, .002)] if low else \
            [(.040, .043, .062, -.012), (.070, .036, .056, -.006), (.095, .0335, .046, .002), (.120, .035, .045, .006), (shaft * .80 + .02, .040, .049, .006), (shaft, .0425, .051, .005)]
    if low:
        steps[-1] = (shaft, .0315, .047, .002)
    for h, w, d, dz in steps:
        legs.append([V(-inner(.2) + w * width * math.cos(a), y0 + h - .010 + (.010 * math.sin(a) if low and h == shaft else 0), zc + dz + d * math.sin(a)) for a in [i * math.tau / 24 for i in range(24)]])
    c = sum(legs[-1], V(0, 0, 0)) / 24
    # Rolled edge, then down into the dark.
    legs += [[c + (p - c) * .955 + V(0, .0025, 0) for p in legs[-1]], [c + (p - c) * .90 + V(0, -.001, 0) for p in legs[-1]]]
    k._loft(leather, legs, True, False, soft=True, caps=True)
    deep = legs[-1]
    k._loft("Prop_Lining", [[p + V(0, .0008, 0) for p in deep], [c + (p - c) * .82 + V(0, -.003 if low else -.012, 0) for p in deep], [c + (p - c) * .01 + V(0, -.0035 if low else -.016, 0) for p in deep]], True, False, soft=True)
    # Welted sole and stacked heel.
    out = [(t, w * 1.07 * width + .0022) for t, w, h in table[:-1]] + [(1.012, .010 * toe)]
    out = [(p.x, max(p.y, .003)) for p in smooth([(t, w, 0) for t, w in out], 3)]
    line = [(-inner(t) + w, t) for t, w in out] + [(-inner(t) - w, t) for t, w in reversed(out)]
    m = len(line)
    top = [V(x, lift(t) + .0005, z(t)) for x, t in line]
    low_ = [V(x, max(0, lift(t) - .0060) if t < .5 or t > .8 else max(0, lift(t) - .0085), z(t)) for x, t in line]
    faces, half = [], len(out)
    for i in range(half - 1):
        q = (i, i + 1, m - 2 - i, m - 1 - i)
        faces += [q, tuple(m + a for a in reversed(q))]
    faces += [((i + 1) % m, i, m + i, m + (i + 1) % m) for i in range(m)]
    verts = top + low_
    k._solid(k.detail, "Prop_Sole", verts, faces, [[(verts[i].z / 2.3, verts[i].x / 1.16) for i in f] for f in faces])
    heels = [(t, w) for t, w in out if t < .27]
    line = [(-inner(t) + w * .97, t) for t, w in heels] + [(-inner(t) - w * .97, t) for t, w in reversed(heels)]
    k._loft("Prop_Sole", [[V(x * .985, 0, z(t)) for x, t in line], [V(x, max(.004, lift(t) - .004), z(t)) for x, t in line]], True, False)
    # Laces climb the instep.
    for i in range(laces):
        q = i / max(1, laces - 1)
        if low:
            p = V(-inner(.4), y0 + .060 + .010 * q, z(.50) + .036 * q)
            w = .012
        else:
            up = min(1, q * 2.2)
            rest = max(0, (q - .45) / .55)
            p = V(-inner(.4), y0 + .050 + .036 * up + (shaft - .100) * rest, z(.50) + .038 * up - .006 * rest)
            w = .012
        for a in (-1, 1):
            k.tube("Prop_Lace", [p + V(-w * a, -.003, -.003), p + V(0, .0025, -.0015), p + V(w * a, .002, .005)], .0015, 5)
            k.lathe("Prop_Brass", p + V(w * a, -.001, 0), [(.0026, 0), (.0024, .0018), (.0008, .0020)], 8, V(0, .7, -.7))


def pair(k, gap, yaw, **options):
    for s in (-1, 1):
        with At(k, turned(s * gap, 0, .006 * s, -s * yaw + 2)):
            shoe(k, s, **options)


@prop("shoes_mens", "Man's shoes", "Staterooms, beside a berth", "floor", 18)
def shoes_mens(k):
    pair(k, .056, 5, leather="Prop_ShoeBlack", length=.290, shaft=.094, laces=4)


@prop("boots_ladys", "Lady's laced boots", "Staterooms, beside a berth", "floor", 18)
def boots_ladys(k):
    pair(k, .046, 4, leather="Prop_ShoeBrown", length=.238, shaft=.200, laces=9, heel=.042, width=.80, toe=.85)


@prop("boots_work", "Work boots", "Third-class cabin, Boiler Room, crew spaces", "floor", 18)
def boots_work(k):
    pair(k, .062, 9, leather="Prop_WorkLeather", length=.295, shaft=.152, laces=7, heel=.027, width=1.08, toe=1.12)


@prop("umbrella", "Umbrella, leaning", "Entrances, staterooms, library. It needs a wall or seat behind", "floor", 25, wall=.20)
def umbrella(k):
    foot, top = V(0, .002, 0), V(0, .80, .172)
    way = (top - foot).normalized()
    k.lathe("Prop_Steel", foot, [(.0030, 0), (.0042, .004), (.0046, .070), (.0060, .074)], 10, way)
    k.lathe("Prop_UmbrellaSilk", foot, [(.0060, .070), (.0085, .10, 1), (.0140, .22, 1), (.0195, .40, 1), (.0205, .54, 1), (.0180, .585, 1), (.0120, .592)], 32, way, flute=(16, .16))
    k.lathe("Prop_UmbrellaSilk", foot, [(.0190, .455), (.0212, .457), (.0212, .467), (.0190, .469)], 20, way)
    k.lathe("Prop_Cane", foot, [(.0062, .58), (.0068, .60), (.0068, .70)], 12, way)
    k.lathe("Prop_Silver", foot, [(.0070, .695), (.0084, .697), (.0084, .713), (.0070, .715)], 14, way)
    side = V(-1, 0, 0)
    crook = [foot + way * .705] + [foot + way * (.765 + .036 * math.sin(a)) + side * (.036 - .036 * math.cos(a)) for a in [math.pi * i / 12 for i in range(13)]] + [foot + way * .745 + side * .072]
    k.tube("Prop_Cane", crook, .0080, 10)


@prop("spectacles", "Spectacles", "Beside a book or paper, any table", "table", 7)
def spectacles(k):
    for s in (-1, 1):
        lens = ring((s * .031, .019, -.004), .0185, (0, .12, 1), 26, 1.14)
        k.tube("Prop_Gilt", lens, .0009, 6, True)
        k.lathe("Prop_Glass", (s * .031, .019, -.004), [(.0185, -.0004), (.0185, .0004)], 24, V(0, .12, 1))
        k.tube("Prop_Gilt", smooth([(s * .0525, .022, -.0045), (s * .058, .022, .003), (s * .060, .021, .040), (s * .055, .018, .088), (s * .050, .007, .108), (s * .047, .001, .112)], 3), .0008, 5)
    k.tube("Prop_Gilt", smooth([(-.0105, .022, -.004), (-.005, .027, -.007), (.005, .027, -.007), (.0105, .022, -.004)], 3), .0011, 6)


# --- Pastimes and toys ----------------------------------------------------------------

@prop("pipe_tobacco", "Pipe and tobacco tin", "General Room, library, crew tables", "table", 9)
def pipe_tobacco(k):
    k.lathe("Prop_Gilt", (.045, 0, 0), [(.036, .001), (.0385, 0), (.0395, .003), (.0395, .017), (.0385, .018)], 32)
    k.lathe("Prop_ToyGreen", (.045, .0165, 0), [(.0400, 0), (.0410, .001), (.0410, .010), (.0395, .012), (.036, .0124)], 32)
    with At(k, turned(.045, .0286, 0, 25)):
        plate(k, "tobacco", .072, .072, .0004, .0355, seg=10)
    with At(k, turned(-.045, .0165, .008, 28, 0, 14)):
        k.lathe("Prop_Briar", (-.030, 0, 0), [(.006, -.0165), (.0130, -.0140), (.0170, -.004), (.0178, .010), (.0165, .026), (.0145, .0275), (.0115, .0270), (.0108, .018), (.0001, .016)], 24)
        k.lathe("Prop_Ash", (-.030, .0215, 0), [(.0110, 0), (.0001, .0012)], 14)
        k.tube("Prop_Briar", smooth([(-.022, -.006, 0), (0, -.003, 0), (.022, .002, 0)], 4), [.0085, .008, .0075, .007, .0068, .0066, .0065, .0065, .0064], 12)
        k.lathe("Prop_Silver", (.020, .0014, 0), [(.0068, 0), (.0072, .001), (.0072, .006), (.0066, .007)], 14, V(1, .2, 0))
        k.tube("Prop_Ink", smooth([(.026, .0026, 0), (.050, .0055, 0), (.074, .0035, 0), (.084, .0025, 0)], 4), [.0062, .006, .0056, .0052, .005, .0048, .0046, .0044, .0042, .004, .004, .0044, .0048], 10)


@prop("knitting", "Knitting with a ball of wool", "Library, General Room, deck chairs. Dyed: set wash", "table or seat", 12)
def knitting(k):
    c, r, rng = V(-.085, .040, .010), .036, k.rng
    k.ball("Prop_Wool", c, r, 18)
    for i in range(22):
        axis = V(rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)).normalized()
        rr = r * rng.uniform(.93, 1.0)
        off = math.sqrt(max(0, (r + .0012) ** 2 - rr ** 2)) * rng.choice((-1, 1))
        rope(k, ring(c + axis * off, rr, axis, 20), .0024, 5, True, "Prop_Yarn")
    # The work: ribbed cloth, bunched towards the needles.
    n, rows = 44, []
    for j in range(9):
        b = j / 8
        y = lambda a: .006 + .0022 * abs(math.sin(a * 60)) + (.010 * math.sin(a * 16 + 1) ** 2 + .006) * (1 - b) + .003 * math.sin(a * 9 + b * 6)
        rows.append([V(.055 + (a - .5) * (.12 + .035 * b), y(a), -.040 + .110 * b + .006 * math.sin(a * 7)) for a in [i / n for i in range(n + 1)]])
    verts = [p for row in rows for p in row] + [V(p.x, max(0, p.y - .006), p.z) for row in rows for p in row]
    m, w = len(verts) // 2, n + 1
    faces = []
    for j in range(8):
        for i in range(n):
            q = (j * w + i, (j + 1) * w + i, (j + 1) * w + i + 1, j * w + i + 1)
            faces += [q, tuple(m + a for a in reversed(q))]
    rim = list(range(n)) + [j * w + n for j in range(8)] + [8 * w + i for i in range(n, 0, -1)] + [j * w for j in range(8, 0, -1)]
    faces += [(a, b, m + b, m + a) for a, b in zip(rim, rim[1:] + rim[:1])]
    k._solid(k.detail, "Prop_Wool", verts, faces, [[(verts[i].z / 2.3, verts[i].x / 1.16) for i in f] for f in faces], True)
    for a, b in ((V(-.020, .018, -.050), V(.180, .024, -.028)), (V(.150, .030, -.066), V(-.055, .0125, -.018))):
        d = b - a
        k.lathe("Prop_Bone", a, [(.0008, 0), (.0024, .010), (.0024, d.length - .004), (.0055, d.length - .003), (.0055, d.length + .002), (.002, d.length + .004)], 8, d)
    rope(k, smooth([(-.055, .030, .014), (-.040, .006, .030), (-.020, .0024, .050), (.000, .0024, .040), (.010, .008, -.010), (.018, .020, -.040)], 4), .0022, 5, mat="Prop_Yarn")


@prop("teddy_bear", "Teddy bear, sitting", "Staterooms, third-class cabin, General Room", "table or seat", 20)
def teddy(k):
    parts = [((0, .100, .010), (.056, .070, .050)), ((0, .205, -.002), (.050, .046, .046)), ((0, .192, -.044), (.021, .018, .024)),
             ((-.041, .246, .004), (.019, .019, .010)), ((.041, .246, .004), (.019, .019, .010))]
    limbs = [((s * .064, .144 - .011 * i, -.012 - .0105 * i), (.0185, .0205, .0185)) for s in (-1, 1) for i in range(7)]
    limbs += [((s * (.040 + .0042 * i), .029, -.028 - .0135 * i), (.0235, .0235, .0235)) for s in (-1, 1) for i in range(6)]
    limbs += [((s * .063, .036, -.112), (.024, .031, .017)) for s in (-1, 1)]
    k.figure("Prop_Mohair", parts + limbs, Matrix.Identity(4), .010)
    for s in (-1, 1):
        k.ball("Prop_Ink", (s * .0195, .2135, -.0475), .0050, 8)
        with At(k, turned(s * .063, .036, -.1325, 0, -90)):
            oval(k, "Prop_Pad", (0, 0, 0), [(.0165, -.004), (.0170, 0), (.012, .0018), (.0001, .0024)], .95, 1.25, 18)
    k.ball("Prop_Ink", (0, .2010, -.0715), .0062, 8, (1.25, .8, .7))
    k.tube("Prop_Ink", smooth([(-.011, .1810, -.0660), (0, .1865, -.0705), (.011, .1810, -.0660)], 3), .0010, 5)
    k.tube("Prop_Ink", [V(0, .1965, -.0715), V(0, .1865, -.0705)], .0010, 5)
    k.tube("Prop_RibbonRose", ring((0, .162, 0), .040, (0, 1, -.15), 24, 1.05), .0050, 6, True)
    for s in (-1, 1):
        k.tube("Prop_RibbonRose", smooth([(0, .157, -.046), (s * .018, .167, -.050), (s * .032, .160, -.046), (s * .018, .152, -.049), (0, .157, -.046)], 4), .0036, 6)
        k.tube("Prop_RibbonRose", smooth([(0, .156, -.047), (s * .010, .142, -.054), (s * .015, .124, -.054)], 3), .0034, 6)


@prop("toy_horse", "Wooden horse on wheels", "General Room, third-class cabin, staterooms, decks", "floor or table", 20)
def toy_horse(k):
    # Cut from boards, as a carpenter would make it. It faces -x.
    body = [(-.058, .090), (-.066, .112), (-.094, .150), (-.118, .144), (-.128, .152), (-.122, .172), (-.098, .192), (-.088, .206), (-.080, .194), (-.056, .184), (-.034, .160), (-.006, .150), (.040, .152), (.068, .148), (.078, .128), (.074, .098), (.044, .088), (0, .084), (-.030, .084)]
    curve = lambda pts: [(p.x, p.y) for p in smooth([(x, y, 0) for x, y in pts + pts[:1]], 3)[:-1]]
    extrude(k, "Prop_ToyWhite", curve(body), .034, True, .006)
    for x, lean in ((-.050, -.008), (.056, .008)):
        for s in (-1, 1):
            with At(k, turned(0, 0, s * .017)):
                extrude(k, "Prop_ToyWhite", curve([(x - .018, .118), (x + .018, .118), (x + .012 + lean * .5, .074), (x + .009 + lean, .040), (x + .012 + lean, .026), (x - .014 + lean, .026), (x - .010 + lean, .044), (x - .012 + lean * .5, .076)]), .014, True, .003)
                extrude(k, "Prop_Ink", [(x - .0145 + lean, .025), (x + .0125 + lean, .025), (x + .0105 + lean, .036), (x - .0125 + lean, .036)], .0155)
    for s in (-1, 1):
        for x, y, r in ((.010, .132, .009), (.036, .118, .011), (.054, .134, .007), (-.012, .112, .008), (-.036, .140, .007), (.024, .100, .006), (-.060, .160, .005)):
            k.lathe("Prop_ToyGrey", (x, y, s * .0166), [(r, 0), (r * .96, .0008), (.0001, .0009)], 14, V(0, 0, s))
        k.lathe("Prop_Ink", (-.100, .174, s * .0166), [(.0032, 0), (.0028, .0009), (.0001, .0011)], 10, V(0, 0, s))
        extrude_at = [(-.004, .1555), (.030, .1555), (.036, .130), (.012, .118), (-.010, .130)]
        with At(k, turned(0, 0, s * .0172)):
            extrude(k, "Prop_ToyRed", extrude_at, .0024, False, .0006)
        k.tube("Prop_Hide", smooth([(-.121, .158, s * .0178), (-.090, .160, s * .0182), (-.060, .170, s * .0178), (-.020, .160, s * .0176)], 3), .0015, 5)
    k.sweep("Prop_ToyRed", [V(-.012, .1535, 0), V(.012, .1525, 0), V(.034, .1535, 0)], [(-.0185, 0), (-.0185, .003), (.0185, .003), (.0185, 0)], UP)
    for i in range(9):       # Mane and tail of cord
        t = i / 8
        p = V(-.086 + .052 * t, .203 - .040 * t, 0)
        k.tube("Prop_ToyMane", smooth([p, p + V(.010, .003, .010), p + V(.014, -.020, .021)], 3), [.0035, .004, .004, .0038, .0035, .003, .0015], 5)
    for i in range(5):
        k.tube("Prop_ToyMane", smooth([(.074, .140, 0), (.092, .134, .003 * (i - 2)), (.098, .100, .005 * (i - 2)), (.094, .068, .006 * (i - 2))], 3), [.004, .0045, .0045, .0045, .0045, .004, .004, .0035, .003, .0015], 5)
    rbox(k, "Prop_ToyGreen", (0, .0200, 0), (.215, .013, .085), .003, 2)
    for x in (-.075, .075):
        k.tube("Prop_Iron", [V(x, .0150, -.052), V(x, .0150, .052)], .0022, 6)
        for s in (-1, 1):
            k.lathe("Prop_ToyRed", (x, .0150, s * .0455), [(.0060, -.003), (.0140, -.003), (.0150, -.0018), (.0150, .0018), (.0140, .003), (.0060, .003), (.0040, .0042)], 20, V(0, 0, s))
    rope(k, smooth([(-.108, .020, 0), (-.128, .006, .010), (-.150, .0018, .034), (-.140, .0018, .066), (-.105, .0018, .075), (-.080, .0018, .098)], 4), .0017, 5, mat="Prop_CottonCord")


@prop("spinning_top", "Spinning top, at rest", "General Room, third-class cabin, decks", "floor or table", 10)
def spinning_top(k):
    r, y, tip = .034, .032, .0
    lean = math.degrees(math.atan2(y, r))
    with At(k, turned(0, 0, 0, 20, 0, -lean)):
        k.lathe("Prop_Steel", (0, 0, 0), [(.0008, 0), (.0022, .002), (.0024, .007)], 10)
        for mat, prof in (("Prop_ToyWood", [(.004, .006), (.012, .013), (.021, .021)]), ("Prop_ToyRed", [(.021, .021), (.029, .028), (.0335, .0335)]), ("Prop_ToyYellow", [(.0335, .0335), (.034, .037), (.0320, .041)]),
                          ("Prop_ToyBlue", [(.0320, .041), (.023, .046), (.012, .049)]), ("Prop_ToyWood", [(.012, .049), (.0050, .052), (.0040, .066), (.0052, .072), (.0040, .076), (.0001, .077)])):
            k.lathe(mat, (0, 0, 0), prof, 32)


@prop("toy_blocks", "Alphabet blocks", "General Room, third-class cabin, staterooms", "floor or table", 14)
def toy_blocks(k):
    e = .042
    rows = (("A", 0, 0, 0, 8), ("B", .049, 0, .010, -16), ("C", .021, e, .004, 31), ("E", -.060, 0, .035, 48), ("D", .030, 0, .066, 12))
    for i, (c, x, y, z, yaw) in enumerate(rows):
        with At(k, turned(x, y, z, yaw)):
            rbox(k, "Prop_ToyWood", (0, e / 2, 0), (e, e, e), .0022, 2)
            faces = [turned(0, e / 2 - .0002, 0), *(turned(yaw=a) @ turned(0, 0, -e / 2 + .0002, 0, -90) @ turned(yaw=180) for a in (0, 90, 180, 270))]
            for j, m in enumerate(faces):
                with At(k, turned(0, e / 2, 0) @ m):
                    plate(k, "block" + "ABCDEF"[("ABCDEF".index(c) + j) % 6], e * .93, e * .93, .0004, .002, seg=2)


# --- Tools ----------------------------------------------------------------------------

@prop("spanner", "Large open spanner", "Boiler Room", "floor or table", 12)
def spanner(k):
    def jaw(cx, r, gap, face):
        """Outline of one end, from the lower side of the shank round to the upper."""
        out = []
        tilt = math.radians(face)
        for a in range(-150, -30, 15):
            out.append((r * math.cos(math.radians(a)), r * math.sin(math.radians(a))))
        out += [(r * 1.02, -gap - r * .30), (r * 1.02, -gap), (-r * .05, -gap), (-r * .28, 0), (-r * .05, gap), (r * 1.02, gap), (r * 1.02, gap + r * .30)]
        for a in range(40, 156, 15):
            out.append((r * math.cos(math.radians(a)), r * math.sin(math.radians(a))))
        c, s = math.cos(tilt), math.sin(tilt)
        return [(cx + x * c - y * s, x * s + y * c) for x, y in out]
    big, small = jaw(.150, .034, .0170, 15), [(-x, -y) for x, y in jaw(.150, .027, .0130, 15)]
    with At(k, turned(0, .0055, 0, 0, -90)):
        extrude(k, "Prop_WornSteel", big + small, .011, False, .0018)


@prop("hammer", "Hammer", "Boiler Room, decks", "floor or table", 12)
def hammer(k):
    with At(k, turned(0, .0165, 0)):
        k._loft("Prop_ToolWood", [[V(x, math.sin(a) * h, math.cos(a) * w) for a in [i * math.tau / 12 for i in range(12)]] for x, w, h in
                                  ((-.150, .008, .006), (-.146, .0150, .0110), (-.090, .0165, .0120), (-.02, .0140, .0105), (.08, .0110, .0090), (.130, .0125, .0095), (.166, .0125, .0095))], True, False, soft=True)
        with At(k, turned(.148, 0, 0)):
            k.lathe("Prop_WornSteel", (0, 0, 0), [(.0125, -.058), (.0160, -.055), (.0165, -.040), (.0130, -.034), (.0150, -.016), (.0165, 0), (.0150, .016), (.0125, .028), (.0145, .040), (.0120, .052), (.0050, .058)], 20, V(0, 0, 1))


@prop("oil_can", "Oil can with a long spout", "Boiler Room, decks", "floor or table", 14)
def oil_can(k):
    k.lathe("Prop_OilyCopper", (0, 0, 0), [(.050, .002), (.054, 0), (.057, .003), (.057, .010), (.054, .013), (.053, .055), (.047, .076), (.030, .098), (.017, .108), (.015, .118), (.018, .121), (.018, .130), (.013, .133), (.0001, .134)], 36)
    k.tube("Prop_OilyCopper", smooth([(-.036, .062, 0), (-.075, .105, 0), (-.125, .165, 0), (-.168, .205, 0), (-.186, .206, 0)], 4), [.0105 - .0007 * i for i in range(9)] + [.0044, .004, .0037, .0034, .0032, .003, .0028, .0028], 10)
    k.sweep("Prop_OilyCopper", smooth([(.016, .118, 0), (.050, .128, 0), (.086, .108, 0), (.088, .070, 0), (.052, .038, 0)], 5), [(-.0016, -.008), (.0016, -.008), (.0024, 0), (.0016, .008), (-.0016, .008)], V(0, 0, 1))
    k.tube("Prop_OilyCopper", [V(-.022, .104, 0), V(-.092, .1285, 0)], .0026, 6)


@prop("cotton_waste", "Handful of cotton waste", "Boiler Room, crew spaces", "floor or table", 10)
def cotton_waste(k):
    # Soft lumps, hidden under loose threads that lie every way.
    rng = k.rng
    lumps = ((-.030, .004, .036, .030), (.026, -.012, .038, .034), (.008, .026, .032, .024), (-.006, -.022, .030, .027), (.052, .016, .022, .016), (-.058, -.010, .020, .014))
    for x, z, r, h in lumps:
        oval(k, "Prop_CottonDirty", (x, 0, z), [(r * .8, .0005), (r, h * .25), (r * .86, h * .62), (r * .5, h * .9), (.0001, h)], 1.1, .9, 12)
    top = lambda x, z: max([h * math.sqrt(max(0, 1 - ((x - a) ** 2 + (z - b) ** 2) / (r * 1.05) ** 2)) for a, b, r, h in lumps])
    for i in range(110):
        x, z, _, _ = lumps[rng.choice((0, 0, 1, 1, 2, 3, 4, 5))]
        x, z, a, pts = x + rng.gauss(0, .020), z + rng.gauss(0, .015), rng.uniform(0, math.tau), []
        for j in range(5):
            pts.append(V(x, max(.0016, top(x, z) + rng.uniform(.0004, .0045)), z))
            a += rng.uniform(-1.3, 1.3)
            x, z = x + .013 * math.cos(a), z + .013 * math.sin(a)
        k.tube("Prop_CottonDirty", smooth(pts, 2), .0011, 3)
