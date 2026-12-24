"""Life preservers, benches and steamer chairs for the open decks. Dimensions in metres.

Each function returns one mesh. Builders place it many times with place(), so the copies share
that mesh in the GLB and in Godot. A model is built in its own axes: +X is the way it faces,
+Y is up and +Z is along it, with the origin on the deck (or, for a life preserver, on the wall
or on the inboard side of the rail).

Evidence for the chair: surviving Titanic chairs are of beech, cane and brass, made by
R. Holman & Co. of Boston (https://titanicrelics.com/items/show/38). That page gives no sizes.
The folding frame, the curve of the back and arms, the shape of the bench's iron ends and
the lacing of the life preserver are estimates. Overall sizes follow the models replaced.
"""
import math
from zlib import crc32

import bpy
from mathutils import Matrix, Vector


def flat(w, t, c=.003):
    """A flat bar's section: w across, t thick, with the edges taken off."""
    w, t = w / 2, t / 2
    return [(w, -t + c), (w, t - c), (w - c, t), (-w + c, t), (-w, t - c), (-w, -t + c), (-w + c, -t), (w - c, -t)]


def oval(w, t, c=.005):
    """A flat bar with rounded edges, in six faces."""
    w, t = w / 2, t / 2
    return [(w, 0), (w - c, t), (-w + c, t), (-w, 0), (-w + c, -t), (w - c, -t)]


def round_bar(r, n):
    return [(r * math.cos(math.tau * (i + .5) / n), r * math.sin(math.tau * (i + .5) / n)) for i in range(n)]


def curve(points, steps):
    """A smooth line through the points, with this many steps to each stretch."""
    p = [Vector((*q, 0)) if len(q) == 2 else Vector(q) for q in points]
    p = [p[0] * 2 - p[1], *p, p[-1] * 2 - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        n = steps[i - 1] if isinstance(steps, (list, tuple)) else steps
        for k in range(n):
            t = k / n
            out.append(.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t
                             + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return out + [p[-2]]


def scroll(middle, r0, r1, start, turn, n):
    """Points on a spiral in the X-Y plane, angles in degrees."""
    out = []
    for i in range(n + 1):
        t = i / n
        a, r = math.radians(start + turn * t), r0 + (r1 - r0) * t
        out.append(Vector((middle[0] + r * math.cos(a), middle[1] + r * math.sin(a), 0)))
    return out


class Model:
    def __init__(self, name):
        self.name, self.verts, self.faces, self.slots, self.uvs, self.mats = name, [], [], [], [], []

    def add(self, mat, verts, faces, uvs):
        if mat not in self.mats:
            self.mats.append(mat)
        n = len(self.verts)
        self.verts += [(x, -z, y) for x, y, z in verts]
        self.faces += [tuple(i + n for i in f) for f in faces]
        self.uvs += uvs
        self.slots += [self.mats.index(mat)] * len(faces)

    def sweep(self, mat, path, section, side=(0, 0, 1), closed=False, scale=(1 / 2.3, 1 / 1.16), caps=True):
        """Carry a section along a line. Its first number is across, towards `side`. The grain
        (U) follows the line. A section may also be a function of the step number."""
        path = [Vector(p) for p in path]
        count, size = len(path), len(section(0) if callable(section) else section)
        verts, run, along = [], [0.0], 0.0
        for i, p in enumerate(path):
            before = path[i - 1] if i or closed else p
            after = path[(i + 1) % count] if i < count - 1 or closed else p
            ahead = (after - before).normalized()
            across = (Vector(side) - ahead * Vector(side).dot(ahead)).normalized()
            up = ahead.cross(across)
            verts += [p + across * a + up * b for a, b in (section(i) if callable(section) else section)]
            along += (path[(i + 1) % count] - p).length
            run.append(along)
        shape = section(0) if callable(section) else section
        girth = [0.0]
        for k in range(size):
            girth.append(girth[-1] + math.dist(shape[k], shape[(k + 1) % size]))
        skew = crc32(f"{self.name}{len(self.verts)}".encode()) / 2 ** 32
        faces, uvs = [], []
        for i in range(count if closed else count - 1):
            j = (i + 1) % count
            for k in range(size):
                m = (k + 1) % size
                faces.append((i * size + k, j * size + k, j * size + m, i * size + m))
                uvs.append([(run[a] * scale[0] + skew, girth[b] * scale[1] + skew * 3) for a, b in ((i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1))])
        if caps and not closed:
            for ring in (range(size), range((count - 1) * size, count * size)):
                faces.append(tuple(ring))
                uvs.append([(a * scale[0] + skew, b * scale[1]) for a, b in shape])
        self.add(mat, verts, faces, uvs)

    def dome(self, mat, at, axis, r, h, n=8):
        """A bolt head or a turned button standing on `at`."""
        axis = Vector(axis).normalized()
        u = axis.orthogonal().normalized()
        v = axis.cross(u)
        ring = lambda q, d: [Vector(at) + axis * d + (u * math.cos(math.tau * i / n) + v * math.sin(math.tau * i / n)) * q for i in range(n)]
        verts = ring(r, -.002) + ring(r * .72, h)
        faces = [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)] + [tuple(range(n, 2 * n))]
        self.add(mat, verts, faces, [[(0, 0)] * len(f) for f in faces])

    def turned(self, mat, at, profile, n):
        """Rings of (radius, height); a radius of 0 closes the end."""
        verts = [Vector(at) + Vector((r * math.cos(math.tau * i / n), h, r * math.sin(math.tau * i / n))) for r, h in profile for i in range(n)]
        faces, uvs = [], []
        for k in range(len(profile) - 1):
            for i in range(n):
                j = (i + 1) % n
                ids = [k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i]
                if profile[k][0] == 0:
                    ids = ids[1:]
                elif profile[k + 1][0] == 0:
                    ids = ids[:3]
                faces.append(tuple(ids))
                uvs.append([(verts[a].x * 6, verts[a].z * 6 + verts[a].y * 6) for a in ids])
        self.add(mat, verts, faces, uvs)

    def cushion(self, mat, frame, size, plump, corner=.05, n=5):
        """A stuffed cushion with a welt. frame(a, h, b) turns its own places into the model's:
        a and b lie across it, h is its height."""
        w, d = size
        plan = []
        for cx, cz, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
            for i in range(n):
                a = math.radians(start + 90 * i / (n - 1))
                plan.append((cx * (w / 2 - corner), cz * (d / 2 - corner), math.cos(a), math.sin(a)))
        rings = [(-.012, .0), (-.001, plump * .25), (.004, plump * .68), (-.012, plump * .90), (-.07, plump)]
        verts, flats = [], []
        for out, h in rings:
            for x, z, c, s in plan:
                keep = max(corner + out, .004)
                shrink = min(0, corner + out - .004)
                x2, z2 = x + math.copysign(min(-shrink, abs(x)), -x) if shrink else x, z + math.copysign(min(-shrink, abs(z)), -z) if shrink else z
                a, b = x2 + c * keep, z2 + s * keep
                verts.append(frame(a, h, b))
                flats.append((a * 5, (b + h) * 5))
        m = len(plan)
        faces = [(k * m + i, k * m + (i + 1) % m, (k + 1) * m + (i + 1) % m, (k + 1) * m + i) for k in range(len(rings) - 1) for i in range(m)]
        faces += [tuple(range(m)), tuple(range((len(rings) - 1) * m, len(rings) * m))]
        self.add(mat, verts, faces, [[flats[i] for i in f] for f in faces])

    def cloth(self, mat, grid, thick, scale):
        """A sheet through a grid of points, closed underneath."""
        rows, cols = len(grid), len(grid[0])
        top = [Vector(p) for row in grid for p in row]
        normals = []
        for r in range(rows):
            for c in range(cols):
                a = Vector(grid[min(r + 1, rows - 1)][c]) - Vector(grid[max(r - 1, 0)][c])
                b = Vector(grid[r][min(c + 1, cols - 1)]) - Vector(grid[r][max(c - 1, 0)])
                normals.append(b.cross(a).normalized())
        verts = top + [p - n * thick for p, n in zip(top, normals)]
        m = rows * cols
        at = lambda r, c: r * cols + c
        faces = [(at(r, c), at(r, c + 1), at(r + 1, c + 1), at(r + 1, c)) for r in range(rows - 1) for c in range(cols - 1)]
        faces += [tuple(i + m for i in reversed(f)) for f in faces]
        rim = [at(0, c) for c in range(cols)] + [at(r, cols - 1) for r in range(1, rows)] \
            + [at(rows - 1, c) for c in range(cols - 2, -1, -1)] + [at(r, 0) for r in range(rows - 2, 0, -1)]
        faces += [(rim[i], rim[i - 1], rim[i - 1] + m, rim[i] + m) for i in range(len(rim))]
        length = [0.0]
        for c in range(1, cols):
            length.append(length[-1] + (Vector(grid[-1][c]) - Vector(grid[-1][c - 1])).length)
        down = [0.0]
        for r in range(1, rows):
            down.append(down[-1] + (Vector(grid[r][cols // 2]) - Vector(grid[r - 1][cols // 2])).length)
        uv = [(length[i % m % cols] * scale, down[i % m // cols] * scale) for i in range(2 * m)]
        self.add(mat, verts, faces, [[uv[i] for i in f] for f in faces])

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        for mat in self.mats:
            mesh.materials.append(mat)
        mesh.polygons.foreach_set("material_index", self.slots)
        layer = mesh.uv_layers.new(name="UVMap")
        layer.data.foreach_set("uv", [c for face in self.uvs for uv in face for c in uv])
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(62))
        # Flat faces stay flat and only the taken-off edges turn the light.
        mod = obj.modifiers.new("Edges", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.data.objects.remove(obj)
        return mesh


def place(name, mesh, at, facing=(1, 0, 0), slope=0.0):
    """One more copy of a mesh. slope is the rise of the deck for each metre aft."""
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    turn = Matrix.Rotation(math.atan2(-facing[2], facing[0]), 4, "Z")
    obj.matrix_world = Matrix.Translation((at[0], -at[2], at[1])) @ Matrix.Rotation(-math.atan(slope), 4, "X") @ turn
    return obj


def triangles(mesh):
    return sum(len(p.vertices) - 2 for p in mesh.polygons)


# ---- Life preserver --------------------------------------------------------------------------
RING, CORK, OFF = .34, .068, .080       # Middle of the cork, its thickness, distance from the wall


def life_ring(canvas, red, rope, iron, rail_drop=None):
    """A cork ring in sewn canvas on two iron hooks. On a rail, rail_drop is the height of the
    top bar above the middle of the ring, and the hooks hang from it on straps."""
    m = Model("LifeRingWall" if rail_drop is None else "LifeRingRail")
    # Steps round the ring, in degrees: the four red bands are laps of canvas, sewn down.
    half, steps = 11.25, []
    for q in range(4):
        steps += [(90 * q - half - .7, 0), (90 * q - half, .0035)]
        steps += [(90 * q + a, .0025) for a in (-half + 1.1, 0, half - 1.1)]
        steps += [(90 * q + half, .0035), (90 * q + half + .7, 0)]
        steps += [(90 * q + half + .7 + (90 - 2 * half - 1.4) * i / 10, 0) for i in range(1, 10)]
    n = 16

    def section(extra):
        out = []
        for i in range(n):
            a = math.tau * i / n
            r = CORK + extra
            out.append((r * math.cos(a), r * math.sin(a)))
        # The canvas is sewn up along the inner edge.
        out[0] = (CORK + .002 + extra, 0)
        return out

    verts = []
    for deg, extra in steps:
        a = math.radians(deg)
        away = Vector((0, math.cos(a), math.sin(a)))
        verts += [Vector((OFF, 0, 0)) + away * (RING - s) + Vector((1, 0, 0)) * t for s, t in section(extra)]
    size = len(steps)
    for mat, inside in ((canvas, False), (red, True)):
        faces, uvs = [], []
        for i in range(size):
            j = (i + 1) % size
            band = steps[i][1] > 0 or steps[j][1] > 0
            if band != inside:
                continue
            for k in range(n):
                faces.append((i * n + k, j * n + k, j * n + (k + 1) % n, i * n + (k + 1) % n))
                uvs.append([(steps[i][0] / 34, k / 5), (steps[i][0] / 34 + .1, k / 5), (steps[i][0] / 34 + .1, k / 5 + .2), (steps[i][0] / 34, k / 5 + .2)])
        used = sorted({v for f in faces for v in f})
        new = {v: i for i, v in enumerate(used)}
        m.add(mat, [verts[v] for v in used], [tuple(new[v] for v in f) for f in faces], uvs)
    # The grab line: rove round the outside, lashed at each band and slack between.
    line = []
    for q in range(4):
        for i in range(10):
            t = i / 10
            a = math.radians(90 * (q + t))
            slack = math.sin(math.pi * t)
            r = RING + .056 + .030 * slack ** 1.5
            line.append((OFF + .056 - .020 * slack, r * math.cos(a), r * math.sin(a)))
    m.sweep(rope, line, round_bar(.0075, 6), side=(1, 0, 0), closed=True)
    for q in range(4):
        away = Vector((0, math.cos(math.pi / 2 * q), math.sin(math.pi / 2 * q)))
        along = Vector((0, -away.z, away.y))
        for d in (-.009, .009):
            turn = [Vector((OFF, 0, 0)) + along * d + (away * math.cos(math.tau * i / 16) + Vector((1, 0, 0)) * math.sin(math.tau * i / 16)) * .0745
                    + away * RING for i in range(16)]
            m.sweep(rope, turn, [(.0065, 0), (0, .0055), (-.0065, 0), (0, -.0055)], side=along, closed=True)
    for z in (-.20, .20):
        low = -(RING ** 2 - z * z) ** .5 - .083
        top = -.16 if rail_drop is None else rail_drop
        # One bent iron flat: down the wall, out under the cork, and up in front.
        path = [(.0045, top), (.0045, low + .014), (.0085, low + .003), (.018, low)]
        path += [(.142, low), (.1515, low + .003), (.1555, low + .014), (.1555, low + .072)]
        if rail_drop is not None:
            path = [(-.0905, top - .07), (-.0905, top - .012), (-.087, top - .001), (-.077, top + .002), (-.009, top + .002), (.001, top - .001), (.0045, top - .011)] + path[1:]
        m.sweep(iron, [(x, y, z) for x, y in path], flat(.034, .007, .002))
        if rail_drop is None:
            for y in (top - .03, top - .10):
                m.dome(iron, (.008, y, z), (1, 0, 0), .008, .005)
    return m.build()


# ---- Bench -----------------------------------------------------------------------------------
def bench(name, wood, iron, bolt, length, ends, seat=.455, depth=.44, back=.895, lean=.055, foot=.02):
    """Cast-iron frames at each place in `ends`, with a teak seat and back bolted to them. seat is the
    height of the top of the slats, back that of the top edge. Feet go `foot` below the origin."""
    m = Model(name)
    front, rear = depth / 2, -depth / 2
    # The upper side of the iron that the slats lie on, front to back.
    top = seat - .0238
    bed = curve([(front - .004, top - .026), (front - .035, top - .004), (front - .12, top - .001), (0, top - .007), (rear + .09, top - .009), (rear + .02, top - .004)], [1, 1, 1, 1, 1])
    stay = curve([(rear - .002, top + .035), (rear - .020, top + .14), (rear - .020 - lean * .45, seat + (back - seat) * .62), (rear - .020 - lean, back - .012)], [2, 2, 3])

    def slats(side_name, line, places, width, side):
        """Boards laid across the line, rounded, their hollow following its curve."""
        run = [0.0]
        for p, q in zip(line, line[1:]):
            run.append(run[-1] + (q - p).length)
        for where in places:
            # The front board fits between the end frames, whose posts rise there.
            half = max(ends) - .017 if side_name == "seat" and where == places[0] else length / 2
            s = where * run[-1]
            i = next(i for i in range(len(run) - 1) if run[i + 1] >= s - 1e-9)
            p = line[i].lerp(line[i + 1], (s - run[i]) / (run[i + 1] - run[i]))
            ahead = (line[i + 1] - line[i]).normalized()
            up = Vector((-ahead.y, ahead.x, 0)) * side
            middle = p + up * .0112        # Let 1 mm into the iron
            m.sweep(wood, [middle + Vector((0, 0, k * half)) for k in (-1, 1)], flat(width, .024, .006), side=ahead)
            for z in ends if half == length / 2 else ends[1:-1]:
                m.dome(bolt, middle + up * .0115 + Vector((0, 0, z)), up, .0085, .0035, 5)

    slats("seat", bed, (.075, .285, .485, .685, .885), (depth - .035) / 5 - .010, -1)
    slats("back", stay, (.20, .43, .67, .91), .078, -1)
    bar = oval(.038, .018, .007)
    for z in ends:
        at = lambda line, dy=0.0: [Vector((p[0], p[1] + dy, z)) for p in line]
        outer = z in (min(ends), max(ends))
        # Back leg and stay in one casting, with a scrolled foot and head.
        leg = curve([(rear + .020, -foot + .009), (rear - .016, -foot + .012), (rear + .012, .10), (rear + .055, .24), (rear + .018, top - .05)], [1, 3, 3, 2])
        m.sweep(iron, at(leg + [p + Vector((-.0085, 0, 0)) for p in stay[0:]]), bar)
        head = stay[-1] + Vector((-.0085, 0, 0))
        m.sweep(iron, at(scroll((head.x - .020, head.y), .020, .010, 0, 250, 6)), bar)
        m.sweep(iron, at([p + Vector((0, -.0085, 0)) for p in bed[1:]] + [Vector((rear - .004, top - .012, 0))]), bar)
        legf = [(front - .040, -foot + .009), (front - .004, -foot + .012), (front - .030, .10), (front - .075, .24), (front - .045, top - .045)]
        if outer:
            # The front leg runs up past the seat and rolls over into the arm.
            arm = seat + .215
            line = curve(legf + [(front + .004, top + .03), (front - .010, arm - .058)], [1, 3, 3, 2, 2, 2])
            m.sweep(iron, at(line), bar)
            m.sweep(iron, at(scroll((front - .030, arm - .040), .014, .040, -130, 220, 9)
                             + curve([(front - .075, arm + .001), (0, arm - .012), (rear + .06, arm - .004), (rear - .010 - lean * .35, arm - .02)], [2, 2, 2])), oval(.046, .016, .008))
        else:
            m.sweep(iron, at(curve(legf + [(front - .02, top - .018)], [1, 3, 3, 2, 1])), bar)
        # A cast scroll braces the legs under the seat.
        m.sweep(iron, at(scroll((-.010, .185), depth / 2 - .052, depth / 2 - .052, 8, 164, 8)), oval(.026, .014, .006))
        for x in (rear - .010, front - .012):
            m.sweep(iron, [(x - .034, .004 - foot, z), (x + .034, .004 - foot, z)], oval(.050, .009, .004))
    # A tie rod through the tops of the braces keeps the frames upright.
    m.sweep(iron, [(-.010, .185 + depth / 2 - .052, min(ends)), (-.010, .185 + depth / 2 - .052, max(ends))], round_bar(.008, 8), side=(1, 0, 0))
    return m.build()


# ---- Steamer chair ---------------------------------------------------------------------------
def steamer_chair(name, wood, brass, cane, cushion, rug=None, paper=None, hat=None, cup=None):
    """A folding chair 1.76 m long. The passenger's feet point to +X. The arm that carries the
    cup is at -Z, which is the forward side on the starboard deck."""
    m = Model(name)
    rail = .287
    inner = .260
    # The back and the front leg are one bent-wood piece each side; it crosses the back leg.
    back = curve([(-.862, .985), (-.735, .720), (-.625, .520), (-.520, .372), (-.335, .185), (-.160, .012)], [2, 2, 1, 1, 1])
    rest = curve([(.196, .372), (.42, .352), (.66, .322), (.866, .290)], [1, 1, 1])
    # Bent wood: a level arm that rolls over in front and runs down to the seat.
    arm = [Vector(p + (0,)) for p in ((-.715, .634), (-.36, .639), (-.070, .638), (-.043, .635), (-.019, .627), (.001, .613), (.014, .592), (.021, .566), (.024, .53), (.024, .385))]
    for s in (-1, 1):
        at = lambda line, z: [Vector((p[0], p[1], s * z)) for p in line]
        m.sweep(wood, at(back, inner), flat(.024, .036, .006))
        m.sweep(wood, at([(-.545, .375), (.178, .375)], rail), oval(.024, .036))
        m.sweep(wood, at([(.120, .356), (-.480, .012)], rail), oval(.022, .034))
        m.sweep(wood, at(rest, rail), oval(.024, .032))
        m.sweep(wood, at(arm, rail + .001), lambda i: flat(.048 if i < 5 else .044 - .002 * min(i - 5, 5), .021, .006))
        m.sweep(wood, at([(.690, .302), (.755, .008)], inner), oval(.022, .030))
        # Brass: pivots where the frames cross, and the plates of the leg rest's hinge.
        for x, y in ((-.236, .143), (-.52, .375), (.70, .306), (.024, .40), (-.690, .636)):
            m.dome(brass, (x, y, s * (rail + (.0245 if y > .6 else .0118))), (0, 0, s), .0105, .004, 6)
        m.sweep(brass, at([(.128, .374), (.246, .370)], rail + .0135), flat(.003, .022, .001))
        m.dome(brass, (.187, .372, s * (rail + .015)), (0, 0, s), .008, .004, 6)
    # Slats across the back follow its curve; the top one is a deeper headboard.
    line = [Vector(p) for p in back[:6]]
    run = [0.0]
    for p, q in zip(line, line[1:]):
        run.append(run[-1] + (q - p).length)
    for k in range(9):
        s = .036 + k * (run[-1] - .062) / 8
        i = next(i for i in range(len(run) - 1) if run[i + 1] >= s)
        ahead = (line[i + 1] - line[i]).normalized()
        middle = line[i].lerp(line[i + 1], (s - run[i]) / (run[i + 1] - run[i]))
        m.sweep(wood, [middle + Vector((0, 0, z)) for z in (-.252, .252)], oval(.066 if k == 0 else .040, .013), side=ahead)
    for k in range(6):
        x = .285 + k * .107
        i = max(i for i in range(len(rest) - 1) if rest[i].x <= x)
        p = rest[i].lerp(rest[i + 1], (x - rest[i].x) / (rest[i + 1].x - rest[i].x))
        ahead = (rest[i + 1] - rest[i]).normalized()
        m.sweep(wood, [p + Vector((0, .0225 - .002, z)) for z in (-.290, .290)], oval(.066, .014), side=ahead)
    # The caned seat in its frame, and the stretchers that hold the sides apart.
    for x, y, z, w, t in ((-.500, .382, .249, .040, .022), (.160, .382, .276, .040, .022), (-.415, .043, .276, .030, .016), (.744, .055, .250, .026, .014)):
        m.sweep(wood, [(x, y, -z), (x, y, z)], oval(w, t), side=(1, 0, 0))
    m.sweep(cane, [(-.485, .388, 0), (.145, .388, 0)], [(.274, -.003), (.274, .003), (-.274, .003), (-.274, -.003)], scale=(6, 6))
    m.cushion(cushion, lambda a, h, b: Vector((-.158 + a, .3925 + h - .010 * (1 - min(1, (a / .3) ** 2)) * (h > .03), b)), (.655, .505), .072)
    # The small pillow lies on the slope of the back.
    up = (line[3] - line[5]).normalized()
    out = Vector((up.y, -up.x, 0))
    middle = line[4].lerp(line[5], .6) + out * .0085
    m.cushion(cushion, lambda a, h, b: middle + up * (a + .035) + out * h + Vector((0, 0, b)), (.165, .475), .070, .035, 3)
    seat = .4645
    if rug:
        grid = []
        rows = [(-.235, seat + .002), (-.10, seat + .004), (.05, seat + .004), (.085, seat + .003), (.135, seat + .002), (.185, seat - .016), (.235, .405), (.32, .3935), (.46, .380), (.60, .363), (.765, .340)]
        for r, (x, y) in enumerate(rows):
            wide = r >= 4
            row = []
            for c, z in enumerate((-1, -.985, -.90, -.5, 0, .5, .90, .985, 1)):
                ripple = .0025 * math.sin(r * 2.1 + c * 1.7)
                if wide:
                    hang = (.150 + .012 * math.sin(r * 1.9 + (c > 4) * 2), .040, 0, 0, 0, 0, 0, .040, .150 + .012 * math.sin(r * 1.7 + 1))[c]
                    row.append((x, y + abs(ripple) - hang, z * .322 + ripple * (abs(z) > .95)))
                else:
                    row.append((x, y + abs(ripple) - (.006 if abs(z) > .95 else 0), z * .247))
            grid.append(row)
        m.cloth(rug, grid, .005, 3.5)
        seat += .010
    if paper:
        # A folded newspaper, its leaves a little open at the fore edge.
        x0, tilt = (.13, .1) if hat else (-.10, .25)
        turn = Matrix.Rotation(tilt, 3, "Y")
        height = seat + .0015
        for layer, (w, d) in enumerate(((.205, .290), (.200, .286), (.194, .282))):
            grid = [[Vector((x0, 0, 0)) + turn @ Vector((w * (a / 3 - .5), 0, d * (b - .5))) + Vector((0, height + .0045 + layer * .0050 + (.0035 * layer * (a / 3) ** 2), 0)) for b in (0, 1)] for a in range(4)]
            m.cloth(paper, grid, .0036, 5)
    if cup:
        spot = (-.235, .6505, -rail)
        m.turned(cup, spot, [(.0, .0), (.022, .0), (.036, .007), (.037, .009), (.022, .004), (.016, .004), (.016, .008), (.025, .024), (.030, .046), (.0285, .046), (.023, .024), (.0, .014)], 14)
    if hat:
        m.turned(hat, (-.135, seat + .001, 0), [(.0, .0), (.140, .0), (.1425, .004), (.140, .008), (.0885, .009), (.086, .066), (.078, .073), (.0, .0745)], 24)
        m.turned(paper, (-.135, seat + .001, 0), [(.0905, .010), (.0905, .034)], 24)
    return m.build()
