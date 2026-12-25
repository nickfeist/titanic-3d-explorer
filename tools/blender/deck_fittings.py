"""Vents, bollards, coiled hawsers, fairleads, telegraphs and lamps for the open decks.
Dimensions in metres.

Each function returns one mesh, which builders place many times with deck_seats.place(), as in
deck_seats.py. A model is built in its own axes: +X is the way it faces, +Y is up and +Z is
along it, with the origin on the deck (or, for a ceiling lamp, on the ceiling).

No drawing of these parts was used. Overall sizes follow the models replaced, and the cowl
vents are fitted to their colliders. The flare of the mouths, the handles, collars, bolts,
handwheels, mouldings and the plain lines on the telegraph dials are estimates. The dials carry
no orders, because we have no source for the wording on these ones.
"""
import math

import bpy
from mathutils import Matrix, Vector

from deck_seats import Model, flat, oval, place, round_bar

TAU = math.tau


class Part(Model):
    def lathe(self, mat, at, axis, profile, n):
        """Rings of (radius, distance along the axis). A radius of 0 closes the end."""
        axis = Vector(axis).normalized()
        u = Vector((1, 0, 0)) if abs(axis.x) < .5 else Vector((0, 1, 0))
        v = axis.cross(u)
        verts, rings, faces = [], [], []
        for r, h in profile:
            middle = Vector(at) + axis * h
            rings.append(range(len(verts), len(verts) + (n if r else 1)))
            verts += [middle + (u * math.cos(TAU * i / n) + v * math.sin(TAU * i / n)) * r for i in range(n if r else 1)]
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                if len(a) == len(b) == 1:
                    continue
                faces.append((a[0], b[j], b[i]) if len(a) == 1 else (a[i], a[j], b[0]) if len(b) == 1 else (a[i], a[j], b[j], b[i]))
        self.add(mat, verts, faces, [[(verts[i].x * 6, verts[i].z * 6 + verts[i].y * 6) for i in f] for f in faces])

    def shell(self, rings, bands, tops):
        """Joined rings of points, with a finish for each band between them. tops gives the V of
        each ring. The last ring is closed."""
        n, base = len(rings[0]), len(self.verts)
        self.verts += [(p.x, -p.z, p.y) for ring in rings for p in ring]
        for mat in bands:
            if mat not in self.mats:
                self.mats.append(mat)
        for k, mat in enumerate(bands):
            for i in range(n):
                j = (i + 1) % n
                self.faces.append(tuple(base + q for q in (k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i)))
                self.uvs.append([(i / n, tops[k]), ((i + 1) / n, tops[k]), ((i + 1) / n, tops[k + 1]), (i / n, tops[k + 1])])
                self.slots.append(self.mats.index(mat))
        self.faces.append(tuple(base + (len(rings) - 1) * n + i for i in range(n)))
        self.uvs.append([(.5, tops[-1])] * n)
        self.slots.append(self.mats.index(bands[-1]))

    def plate(self, mat, w, d, corner, profile, n=5):
        """A casting with rounded corners, w across and d along: rings of (inset, height)."""
        verts, m = [], 4 * n
        for inset, h in profile:
            c = max(corner - inset, .004)
            for sx, sz, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
                for i in range(n):
                    a = math.radians(start + 90 * i / (n - 1))
                    verts.append(Vector((sx * (w / 2 - inset - c) + c * math.cos(a), h, sz * (d / 2 - inset - c) + c * math.sin(a))))
        faces = [(k * m + i, k * m + (i + 1) % m, (k + 1) * m + (i + 1) % m, (k + 1) * m + i) for k in range(len(profile) - 1) for i in range(m)]
        faces += [tuple(range(m)), tuple(range(len(verts) - m, len(verts)))]
        self.add(mat, verts, faces, [[(verts[i].x * 2, verts[i].z * 2) for i in f] for f in faces])

    def bolts(self, mat, r, y, count, size, n=6, turn=.5):
        for i in range(count):
            a = TAU * (i + turn) / count
            self.dome(mat, (r * math.cos(a), y, r * math.sin(a)), (0, 1, 0), size, size * .7, n)


# ---- Cowl vents ------------------------------------------------------------------------------
def throat_red():
    """The red of the source's throats, falling to near black down inside the trunk."""
    size = 64
    image = bpy.data.images.new("cowl_throat", 4, size)
    pixels = []
    for y in range(size):
        t = (y / (size - 1)) ** 1.5
        pixels += [.045 + .51 * t, .020 + .145 * t, .018 + .115 * t, 1] * 4
    image.pixels = pixels
    image.pack()
    mat = bpy.data.materials.new("cowl_red")
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = .6
    texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
    texture.image = image
    mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    return mat


def cowl_vent(name, white, red, r, mouth, height, bend, collar, n=48):
    """A trunk bolted to the deck, and a cowl that turns on it. height is that of the middle of
    the mouth, r and mouth are the radii of the trunk and the mouth."""
    m = Part(name)
    rim, ahead = .019, .23
    top = height - bend
    # Middle, direction and radius down the length of the cowl.
    line = [(Vector((0, y, 0)), Vector((0, 1, 0)), r) for y in (-.03, top * .5, top)]
    flare = lambda t: r + (mouth - r) * t ** 2.1
    whole = bend * math.pi / 2 + ahead
    for k in range(1, 10):
        a = math.pi / 2 * k / 9
        line.append((Vector((bend - bend * math.cos(a), top + bend * math.sin(a), 0)), Vector((math.sin(a), math.cos(a), 0)), flare(bend * a / whole)))
    for k in range(1, 3):
        line.append((Vector((bend + ahead * k / 2, height, 0)), Vector((1, 0, 0)), flare((bend * math.pi / 2 + ahead * k / 2) / whole)))

    def ring(middle, ahead, radius):
        up = Vector((-ahead.y, ahead.x, 0))
        return [middle + (up * math.cos(TAU * i / n) + Vector((0, 0, 1)) * math.sin(TAU * i / n)) * radius for i in range(n)]

    rings = [ring(*p) for p in line]
    end, forward, _ = line[-1]
    # The rolled edge: right round a rod, from the back of the lip to the inside of the mouth.
    for deg in (-60, -15, 30, 75, 120, 170):
        a = math.radians(deg)
        rings.append(ring(end + forward * rim * math.sin(a), forward, mouth + .004 + rim * math.cos(a)))
    bands = [white] * (len(rings) - 1)
    tops = [.98] * len(rings)
    inside = [p for i, p in enumerate(line[2:-1]) if i % 2 == 0] + [(Vector((0, top * .55, 0)), Vector((0, 1, 0)), r)]
    inside.sort(key=lambda p: -(p[0].x + p[0].y * .01))
    deep = 0.0
    before = end
    lengths = []
    for middle, _, _ in inside:
        deep += (middle - before).length
        before = middle
        lengths.append(deep)
    for (middle, way, radius), run in zip(inside, lengths):
        rings.append(ring(middle, way, radius - .012))
        bands.append(red)
        tops.append(max(.02, .98 - .96 * run / lengths[-1]))
    m.shell(rings, bands, tops)
    # The deck collar, its bolts and the band where the cowl turns on the trunk.
    m.lathe(white, (0, 0, 0), (0, 1, 0), [(collar, -.03), (collar, .014), (collar - .005, .020), (r + .018, .022), (r + .005, .036), (r - .01, .080)], n)
    m.bolts(white, (collar + r) / 2 + .008, .0205, 12, .0105)
    seat = top * .62
    m.lathe(white, (0, seat, 0), (0, 1, 0), [(r - .01, -.036), (r + .013, -.030), (r + .013, -.004), (r + .004, 0), (r + .013, .004), (r + .013, .030), (r - .01, .036)], n)
    # A bar on each side to turn it by, on two feet.
    half, away = .15, r + .062
    foot = (r * r - half * half) ** .5
    y = seat + .16
    for s in (-1, 1):
        path = [(-half, y, s * (foot - .006)), (-half, y, s * (away - .022)), (-half + .006, y, s * (away - .008)), (-half + .022, y, s * away)]
        path += [(-x, y2, z) for x, y2, z in reversed(path)]
        m.sweep(white, path, round_bar(.0115, 8), side=(0, 1, 0), caps=False)
        for x in (-half, half):
            m.lathe(white, (x, y, s * foot), (x, 0, s * foot), [(.032, -.012), (.032, .004), (.028, .008), (0, .010)], 12)
    return m.build()


# ---- Mushroom vent ---------------------------------------------------------------------------
def mushroom_vent(paint, brass):
    """0.94 m high and 0.48 m wide. The cap screws down on its spindle with the wheel on top."""
    m = Part("MushroomVent")
    n = 32
    m.lathe(paint, (0, 0, 0), (0, 1, 0), [(.186, -.03), (.186, .016), (.181, .022), (.150, .024), (.136, .038), (.132, .07), (.132, .79), (.150, .838), (.152, .849), (.140, .848),
                                          (.121, .80), (.120, .45), (0, .45)], n)
    m.bolts(paint, .167, .0225, 8, .0105)
    # A thin dome with its edge rolled under, open below.
    cap = [(0, .985), (.12, .961), (.215, .880)]
    cap += [(.228 + .012 * math.cos(math.radians(a)), .879 + .012 * math.sin(math.radians(a))) for a in (215, 275, 335, 35)]
    cap += [(.218, .918), (.180, .956), (.115, .989), (.045, 1.003), (.036, 1.016), (0, 1.018)]
    m.lathe(paint, (0, 0, 0), (0, 1, 0), cap, n)
    # The spindle runs in a bar across the neck.
    m.sweep(paint, [(-.128, .80, 0), (.128, .80, 0)], flat(.040, .012), side=(0, 0, 1))
    m.lathe(brass, (0, 0, 0), (0, 1, 0), [(.013, .74), (.013, 1.040), (.021, 1.042), (.021, 1.066), (.014, 1.074), (0, 1.076)], 12)
    ring = [(.078 * math.cos(TAU * i / 22), 1.054, .078 * math.sin(TAU * i / 22)) for i in range(22)]
    m.sweep(brass, ring, round_bar(.0085, 6), side=(0, 1, 0), closed=True)
    for i in range(4):
        a = TAU * (i + .5) / 4
        m.sweep(brass, [(d * math.cos(a), 1.054, d * math.sin(a)) for d in (.016, .074)], oval(.013, .009, .003), side=(0, 1, 0), caps=False)
    return m.build()


# ---- Mooring gear ----------------------------------------------------------------------------
def bollards(name, iron, width, length, apart, r, height):
    """Two posts, `apart` metres each side of the middle, cast in one with their bed."""
    m = Part(name)
    head = r + .034
    m.plate(iron, width, length, .07, [(0, -.03), (0, .046), (.004, .056), (.014, .060), (.030, .060)])
    for s in (-1, 1):
        h = height
        m.lathe(iron, (0, 0, s * apart), (0, 1, 0), [(r + .048, .055), (r + .044, .070), (r + .012, .094), (r, .145), (r, h - .175), (r + .012, h - .135),
                                                     (head - .003, h - .104), (head, h - .066), (head - .012, h - .036), (head - .045, h - .014), (0, h)], 26)
    x, z = width / 2 - .055, length / 2 - .055
    for px, pz in [(sx * x, sz * z) for sx in (-1, 1) for sz in (-1, 1)] + [(sx * x, 0) for sx in (-1, 1)]:
        m.dome(iron, (px, .060, pz), (0, 1, 0), .018, .013, 6)
    return m.build()


def hawser(rope):
    """A flemish coil 0.96 m across: three-strand rope laid flat from the middle outwards, with
    its loose end run off to one side."""
    m = Part("Hawser")
    d = .072
    outer = .48 - d / 2
    line, a, r = [], 0.0, .055
    while r < outer:
        line.append(Vector((r * math.cos(a), .5 * d * .93, r * math.sin(a))))
        a += min(.040 / r, .36)
        r = .055 + a / TAU * d * .985
    # Off the coil in an easy bend, and round again the other way.
    ahead = (line[-1] - line[-2]).normalized()
    way = math.atan2(ahead.z, ahead.x)
    for i in range(19):
        way += .045 if i < 6 else -.070
        line.append(line[-1] + Vector((math.cos(way), 0, math.sin(way))) * .033)
    lay = .28                        # One turn of a strand
    run = [0.0]
    for p, q in zip(line, line[1:]):
        run.append(run[-1] + (q - p).length)

    def section(i):
        out = []
        for k in range(3):
            turn = TAU * (k / 3 + run[i] / lay)
            for b in (-84, -28, 28, 84):
                b = turn + math.radians(b)
                out.append((d * (.262 * math.cos(turn) + .245 * math.cos(b)), d * (.262 * math.sin(turn) + .245 * math.sin(b))))
        return out
    m.sweep(rope, line, section, side=(0, 1, 0))
    # Whipping on the loose end
    tip, back = line[-2], line[-5]
    m.lathe(rope, back, tip - back, [(.030, -.004), (.0385, .002), (.0385, .040), (.030, .046)], 14)
    return m.build()


def fairlead(iron):
    """A closed chock 0.88 m long that leads a rope out through its eye."""
    m = Part("Fairlead")
    m.plate(iron, .32, .88, .06, [(0, -.03), (0, .022), (.004, .030), (.012, .033)])
    ring = []
    for i in range(34):
        a = TAU * i / 34
        c, s = math.cos(a), math.sin(a)
        ring.append((0, .185 + .100 * math.copysign(abs(s) ** .85, s), .345 * math.copysign(abs(c) ** .7, c)))
    lip = [(.072 * math.copysign(abs(math.cos(TAU * i / 10)) ** .8, math.cos(TAU * i / 10)), .058 * math.sin(TAU * i / 10)) for i in range(10)]
    m.sweep(iron, ring, lip, side=(1, 0, 0), closed=True)
    for x in (-.118, .118):
        for z in (-.36, 0, .36):
            m.dome(iron, (x, .032, z), (0, 1, 0), .017, .012, 6)
    return m.build()


# ---- Telegraph -------------------------------------------------------------------------------
def telegraph(brass, face, ink, glass):
    """1.57 m high, with a dial on each side at 1.15 m. The dials face +X and -X."""
    m = Part("DeckTelegraph")
    middle = Vector((0, 1.15, 0))
    m.lathe(brass, (0, 0, 0), (0, 1, 0), [(.198, -.012), (.198, .018), (.192, .026), (.160, .033), (.145, .048), (.108, .080), (.082, .135), (.078, .160), (.090, .171), (.090, .183), (.076, .194), (.064, .27),
                                          (.056, .66), (.057, .748), (.073, .758), (.073, .772), (.060, .784), (.066, .826), (.104, .904), (.104, .940)], 26)
    m.bolts(brass, .176, .028, 6, .012)
    half = [(.196, .094), (.202, .113), (.216, .119), (.230, .112), (.234, .096), (.224, .080), (.220, .060), (.221, .010)]
    m.lathe(brass, middle, (1, 0, 0), half + [(r, -x) for r, x in reversed(half)], 42)
    for s in (-1, 1):
        m.lathe(face, middle, (s, 0, 0), [(.201, .092), (.201, .098), (0, .098)], 36)
        m.lathe(glass, middle, (s, 0, 0), [(.2015, .1105), (.2015, .1125), (0, .1125)], 36)
        for r in (.074,):
            m.lathe(ink, middle, (s, 0, 0), [(r, .0975), (r + .0002, .0988), (r + .0024, .0988), (r + .0026, .0975)], 36)
        for i in range(9):
            a = math.radians(-120 + 30 * i)
            away = Vector((0, math.cos(a), math.sin(a)))
            m.sweep(ink, [middle + Vector((s * .0982, 0, 0)) + away * r for r in (.076, .1865)], [(-.0013, -.0007), (.0013, -.0007), (.0013, .0007), (-.0013, .0007)], side=away.cross(Vector((1, 0, 0))))
        # The pointer stands straight up, as before.
        points = [(-.009, -.045), (.009, -.045), (.0045, .105), (.017, .105), (0, .160), (-.017, .105), (-.0045, .105)]
        verts = [middle + Vector((s * x, y, z)) for x in (.1015, .1045) for z, y in points]
        k = len(points)
        faces = [(i, (i + 1) % k, (i + 1) % k + k, i + k) for i in range(k)] + [tuple(range(k)), tuple(range(k, 2 * k))]
        m.add(ink, verts, faces, [[(0, 0)] * len(f) for f in faces])
        m.lathe(brass, middle, (s, 0, 0), [(.016, .097), (.016, .107), (.010, .1095), (0, .1098)], 12)
    for i in range(6):
        a = TAU * (i + .5) / 6
        for s in (-1, 1):
            m.dome(brass, middle + Vector((s * .1175, .217 * math.cos(a), .217 * math.sin(a))), (s, 0, 0), .0062, .003, 6)
    # The lever, out of a boss on top of the drum
    m.lathe(brass, middle, (0, 1, 0), [(.040, .212), (.040, .232), (.033, .243), (.0125, .254), (.0105, .345), (.014, .355), (.012, .364), (.022, .377), (.026, .394),
                                       (.021, .416), (0, .426)], 16)
    return m.build()


# ---- Lamps -----------------------------------------------------------------------------------
def lamp_post(name, paint, brass, height):
    """A post to the bottom of its lantern at `height`, with the lantern's gallery and cap."""
    m = Part(name)
    m.lathe(paint, (0, 0, 0), (0, 1, 0), [(.085, -.03), (.085, .012), (.080, .017), (.052, .020), (.038, .05), (.034, .09), (.032, height - .15), (.038, height - .143),
                                          (.032, height - .135), (.034, height - .09), (.048, height - .03)], 16)
    m.bolts(paint, .067, .0165, 4, .009)
    m.lathe(brass, (0, height, 0), (0, 1, 0), [(0, -.045), (.052, -.045), (.108, -.022), (.119, -.006), (.112, .008), (.102, .013), (0, .014)], 24)
    top = height + .232
    for i in range(4):                 # Guard rods hold the cap over the glass
        a = TAU * (i + .5) / 4
        x, z = .110 * math.cos(a), .110 * math.sin(a)
        m.sweep(brass, [(x, height - .004, z), (x, top + .008, z)], round_bar(.0042, 4), side=(1, 0, 0), caps=False)
    m.lathe(paint, (0, top, 0), (0, 1, 0), [(0, -.002), (.132, -.002), (.137, .006), (.110, .026), (.046, .056), (.046, .074), (.034, .085), (0, .089)], 24)
    return m.build()


def ceiling_lamp(brass):
    """The rose that holds a glass bowl under a deck. It hangs down from the origin."""
    m = Part("CeilingLamp")
    m.lathe(brass, (0, 0, 0), (0, 1, 0), [(.112, .01), (.112, -.010), (.105, -.018), (.105, -.048), (.111, -.056), (.104, -.070), (0, -.070)], 24)
    return m.build()


def lamp_glasses(name, glow, posts, bowls):
    """All the glowing parts in one node, since each node with a lamp gets a finish of its own."""
    m = Part(name)
    for x, y, z in posts:
        m.lathe(glow, (x, y, z), (0, 1, 0), [(.084, .012), (.100, .070), (.100, .155), (.080, .233)], 22)
    for x, y, z in bowls:
        m.lathe(glow, (x, y, z), (0, 1, 0), [(.095, -.066), (.094, -.105), (.078, -.143), (.045, -.170), (0, -.180)], 22)
    return m.build()


def place_scaled(name, mesh, at, size, facing=(1, 0, 0), slope=0.0):
    """place() for a model whose copies differ a little in size."""
    obj = place(name, mesh, at, facing, slope)
    obj.matrix_world = obj.matrix_world @ Matrix.Scale(size, 4)
    return obj
