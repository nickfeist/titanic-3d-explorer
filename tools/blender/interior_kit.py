"""Mesh kit for the large period rooms, in Godot room axes (metres, +Y up, -Z bow).

Geometry is gathered into two meshes per room:
  Shell   flat architecture, lit from a baked map on the second UV set
  Detail  mouldings, ironwork and furniture, lit from baked vertex colours
Material "Room_X" on the shell becomes "RoomV_X" on detail parts, so
MaterialEnhancer can choose the matching light source.
"""
from contextlib import contextmanager
import math
import random

import bpy
from mathutils import Matrix, Vector

UP = Vector((0, 1, 0))


def V(*p):
    return Vector(p[0]) if len(p) == 1 else Vector(p)


def blender(p):
    return (p[0], -p[2], p[1])


class Frame:
    """A drawing plane: u along the wall, v up, d out towards the viewer."""

    def __init__(self, origin, u, n, v=UP):
        self.o, self.u, self.v, self.n = V(origin), V(u).normalized(), V(v), V(n).normalized()

    def at(self, u, v, d=0.0):
        return self.o + self.u * u + self.v * v + self.n * d


class Kit:
    def __init__(self, seed=1912):
        self.shell, self.detail, self.plain = {}, {}, {}
        self.bake_only = {}         # shapes the light, but is not exported
        self.moving_parts = {}      # name: (pivot, [(material, first vertex, end)])
        self._mover = self._place = None
        self.rng = random.Random(seed)

    @contextmanager
    def moving(self, name, pivot):
        """Record everything built inside as one moving part, hinged at pivot.
        It bakes with the room. Call interior_parts.split_moving after finish()."""
        assert name not in self.moving_parts and self._mover is None, name
        self._mover = self.moving_parts[name] = (V(pivot), [])
        try:
            yield
        finally:
            self._mover = None

    @contextmanager
    def placed(self, pos, yaw=0):
        """Build inside at the origin, then turn yaw degrees about Y and move to pos.
        Points that a part returns, such as lamp positions, are not converted."""
        assert self._place is None, "placed() does not nest"
        self._place = Matrix.Translation(V(pos)) @ Matrix.Rotation(math.radians(yaw), 4, "Y")
        try:
            yield
        finally:
            self._place = None

    # --- Shell: explicit facing, one lightmap island each ---

    def poly(self, mat, pts, n, grain=None, scale=(2.3, 1.16), layer=None, jitter=True):
        """jitter=False lines the pattern up between neighbouring polygons."""
        pts = [V(p) for p in pts]
        n = V(n).normalized()
        area = sum(((pts[i] - pts[0]).cross(pts[i + 1] - pts[0]) for i in range(1, len(pts) - 1)), Vector())
        if area.dot(n) < 0:
            pts.reverse()
        if grain is None:
            grain = UP if abs(n.y) < .7 else V(1, 0, 0)
        g = (V(grain) - n * V(grain).dot(n)).normalized()
        side = n.cross(g)
        shift = (0, 0) if scale[0] == scale[1] or not jitter else (self.rng.random(), self.rng.random())
        uv = [(p.dot(g) / scale[0] + shift[0], p.dot(side) / scale[1] + shift[1]) for p in pts]
        self._store(self.shell if layer is None else layer, mat, pts, [tuple(range(len(pts)))], [uv])

    def rect(self, mat, frame, u0, u1, v0, v1, d=0.0, **kw):
        if u1 - u0 > 1e-4 and v1 - v0 > 1e-4:
            self.poly(mat, [frame.at(u0, v0, d), frame.at(u1, v0, d), frame.at(u1, v1, d), frame.at(u0, v1, d)],
                      frame.n, **kw)

    def slab(self, mat, lo, hi, faces="xXyYzZ", **kw):
        """Axis-aligned shell box. Lower case is the negative face."""
        lo, hi = V(lo), V(hi)
        for f in faces:
            ax = "xyz".index(f.lower())
            val = hi[ax] if f.isupper() else lo[ax]
            a, b = [i for i in range(3) if i != ax]
            pts = []
            for s, t in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = V(0, 0, 0)
                p[ax], p[a], p[b] = val, (lo, hi)[s][a], (lo, hi)[t][b]
                pts.append(p)
            n = V(0, 0, 0)
            n[ax] = 1 if f.isupper() else -1
            self.poly(mat, pts, n, **kw)

    # --- Detail: closed solids, normals resolved when the mesh is made ---

    def _solid(self, layer, mat, verts, faces, uvs, soft=False):
        """Store a closed part, turned so that its faces point outwards."""
        c, vol = verts[0], 0.0
        for f in faces:
            for i in range(1, len(f) - 1):
                vol += (verts[f[0]] - c).dot((verts[f[i]] - c).cross(verts[f[i + 1]] - c))
        if vol < 0:
            faces, uvs = [tuple(reversed(f)) for f in faces], [list(reversed(u)) for u in uvs]
        self._store(layer, mat, verts, faces, uvs, soft)

    def _store(self, layer, mat, verts, faces, uvs, soft=False):
        if self._place:
            verts = [self._place @ p for p in verts]
        if self._mover and layer is self.shell:
            # The shell is one static mesh, so moving panels join the detail.
            layer, mat = self.detail, mat.replace("Room_", "RoomV_")
        part = layer.setdefault(mat, ([], [], [], []))
        base = len(part[0])
        if self._mover:
            assert layer is self.detail, "Moving parts cannot hold glass or lamps"
            self._mover[1].append((mat, base, base + len(verts)))
        part[0].extend(verts)
        part[1].extend(tuple(base + i for i in f) for f in faces)
        part[2].extend(uvs)
        part[3].extend([soft] * len(faces))

    def box(self, mat, center, size, bevel=.006, rot=None, step=.5, layer=None):
        """Chamfered block. Long sides are cut every `step` metres to carry baked light."""
        c, s = V(center), V(size) * .5
        long = max(range(3), key=lambda i: s[i])
        a, b = [i for i in range(3) if i != long]
        e = min(bevel, s[a] * .45, s[b] * .45, s[long] * .45)
        ring = [(s[a], -s[b] + e), (s[a], s[b] - e), (s[a] - e, s[b]), (-s[a] + e, s[b]),
                (-s[a], s[b] - e), (-s[a], -s[b] + e), (-s[a] + e, -s[b]), (s[a] - e, -s[b])]
        n = max(1, math.ceil((2 * s[long] - 2 * e) / step))
        cuts = [(-s[long], (s[a] - e) / s[a], (s[b] - e) / s[b])]
        cuts += [(-s[long] + e + (2 * s[long] - 2 * e) * i / n, 1, 1) for i in range(n + 1)]
        cuts += [(s[long], (s[a] - e) / s[a], (s[b] - e) / s[b])]
        rings = []
        for along, ka, kb in cuts:
            row = []
            for pa, pb in ring:
                p = V(0, 0, 0)
                p[long], p[a], p[b] = along, pa * ka, pb * kb
                row.append((rot @ p if rot else p) + c)
            rings.append(row)
        self._loft(mat, rings, True, False, layer)

    def _loft(self, mat, rings, closed_ring, closed_path, layer=None, caps=True, soft=False):
        """Join matching rings into a tube with metre-scale UVs along its length."""
        n, m = len(rings), len(rings[0])
        ju, jv = self.rng.random(), self.rng.random()
        lens = [0.0]
        for i in range(1, n + (1 if closed_path else 0)):
            lens.append(lens[-1] + (rings[i % n][0] - rings[i - 1][0]).length)
        widest = max(rings, key=lambda r: (r[0] - r[m // 2]).length)
        girth = [0.0]
        for j in range(1, m + 1):
            girth.append(girth[-1] + (widest[j % m] - widest[j - 1]).length)
        verts = [p for r in rings for p in r]
        faces, uvs = [], []
        for i in range(n if closed_path else n - 1):
            k = (i + 1) % n
            for j in range(m if closed_ring else m - 1):
                q = (j + 1) % m
                faces.append((i * m + j, i * m + q, k * m + q, k * m + j))
                uvs.append([(lens[x] / 2.3 + ju, girth[y] / 1.16 + jv)
                            for x, y in ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))])
        if caps and closed_ring and not closed_path:
            # The two ends face opposite ways.
            for i, order in ((0, range(m - 1, -1, -1)), (n - 1, range(m))):
                faces.append(tuple(i * m + j for j in order))
                uvs.append([(girth[j] / 2.3 + ju, (rings[i][j] - rings[i][0]).length / 1.16 + jv) for j in order])
        self._solid(self.detail if layer is None else layer, mat, verts, faces, uvs, soft)

    def sweep(self, mat, path, profile, n, closed=False, step=None, layer=None):
        """Run a closed (a, b) profile along a planar path. b follows n, a follows t x n."""
        path, n = [V(p) for p in path], V(n).normalized()
        if step:
            fine = []
            for i in range(len(path) if closed else len(path) - 1):
                p, q = path[i], path[(i + 1) % len(path)]
                k = max(1, math.ceil((q - p).length / step))
                fine += [p.lerp(q, j / k) for j in range(k)]
            path = fine if closed else fine + [path[-1]]
        rings, count = [], len(path)
        for i, p in enumerate(path):
            before = path[i - 1] if closed or i else None
            after = path[(i + 1) % count] if closed or i < count - 1 else None
            t0 = (p - before).normalized() if before is not None else None
            t1 = (after - p).normalized() if after is not None else None
            t = ((t0 or t1) + (t1 or t0)).normalized()
            side = t.cross(n).normalized()
            stretch = 1 / max(.35, side.dot((t0 or t1).cross(n).normalized()))
            rings.append([p + side * a * stretch + n * b for a, b in profile])
        self._loft(mat, rings, True, closed, layer)

    def tube(self, mat, path, r, sides=6, closed=False, layer=None):
        """Round section along any 3D path, with a parallel-transported frame."""
        path = [V(p) for p in path]
        count, rings, normal = len(path), [], None
        for i, p in enumerate(path):
            t = (path[(i + 1) % count] if closed or i < count - 1 else p) - (path[i - 1] if closed or i else p)
            t.normalize()
            if normal is None:
                normal = t.cross(UP if abs(t.y) < .9 else V(1, 0, 0)).normalized()
            normal = (normal - t * normal.dot(t)).normalized()
            b = t.cross(normal)
            rad = r[i] if isinstance(r, (list, tuple)) else r
            rings.append([p + (normal * math.cos(k * math.tau / sides) + b * math.sin(k * math.tau / sides)) * rad
                          for k in range(sides)])
        self._loft(mat, rings, True, closed, layer)

    def lathe(self, mat, base, profile, segs=24, axis=UP, flute=None, layer=None):
        """Turn (radius, height) pairs about an axis. flute=(count, depth) cuts the shaft."""
        base, axis = V(base), V(axis).normalized()
        x = axis.cross(V(0, 0, 1) if abs(axis.z) < .9 else V(1, 0, 0)).normalized()
        y = axis.cross(x)
        rings = []
        for item in profile:
            r, h = item[:2]
            cut = flute if flute and len(item) > 2 else None
            row = []
            for k in range(segs):
                a = k * math.tau / segs
                rr = max(r, 1e-4) * (1 - cut[1] * abs(math.cos(a * cut[0] / 2)) ** 3 if cut else 1)
                row.append(base + axis * h + (x * math.cos(a) + y * math.sin(a)) * rr)
            rings.append(row)
        self._loft(mat, rings, True, False, layer)

    def ball(self, mat, c, r, segs=10, scale=(1, 1, 1), layer=None):
        c = V(c)
        rows = max(4, segs // 2 + 1)
        rings = [[c + V(math.sin(math.pi * i / rows) * math.cos(j * math.tau / segs) * r * scale[0],
                        math.cos(math.pi * i / rows) * r * scale[1],
                        math.sin(math.pi * i / rows) * math.sin(j * math.tau / segs) * r * scale[2])
                  for j in range(segs)] for i in range(1, rows)]
        self._loft(mat, rings, True, False, layer, soft=True)

    # --- Joinery ---

    OVOLO = [(-.018, 0), (-.018, .012), (-.011, .022), (0, .026), (.010, .022), (.013, .012), (.022, .006), (.022, 0)]

    def panel(self, frame, u0, u1, v0, v1, wood="Room_Oak", d=0.0, field=True, top=None):
        """Raised-and-fielded panel. `top` adds an arched head of that rise."""
        vwood = wood.replace("Room_", "RoomV_")

        def outline(inset):
            a, b, lo, hi = u0 + inset, u1 - inset, v0 + inset, v1 - inset
            if not top:
                return [(a, lo), (b, lo), (b, hi), (a, hi)]
            spring, mid, half = v1 - top, (a + b) / 2, (b - a) / 2
            return [(a, lo), (b, lo)] + [(mid + half * math.cos(k * math.pi / 14), spring + (top - inset) * math.sin(k * math.pi / 14))
                                         for k in range(15)]

        self.sweep(vwood, [frame.at(u, v, d) for u, v in outline(.018)], self.OVOLO, frame.n, True,
                   step=.45 if not top else None)
        if field:
            low, high = outline(.075), outline(.115)
            for i in range(len(low)):
                k = (i + 1) % len(low)
                self.poly(wood, [frame.at(*low[i], d + .002), frame.at(*low[k], d + .002),
                                 frame.at(*high[k], d + .017), frame.at(*high[i], d + .017)], frame.n)
            self.poly(wood, [frame.at(u, v, d + .017) for u, v in high], frame.n)

    CORNICE = [(0, 0), (0, .02), (.02, .035), (.04, .04), (.06, .06), (.085, .10), (.10, .105), (.10, .125), (.13, .13), (.13, 0)]
    SKIRTING = [(0, 0), (0, .035), (.13, .035), (.15, .028), (.165, .012), (.17, 0)]

    def run(self, mat, frame, u0, u1, v, profile, d=0.0, up=True):
        """Horizontal moulding. The profile rises (or hangs) from height v."""
        prof = [(a if up else -a, b) for a, b in profile]
        flip = frame.u.cross(frame.n).dot(UP) < 0
        prof = [(-a if flip else a, b) for a, b in prof]
        self.sweep(mat, [frame.at(u0, v, d), frame.at(u1, v, d)], prof, frame.n, step=.5)

    def adopt(self, obj, mat, matrix=None, layer=None, soft=False):
        """Take a finished Blender mesh, given in Godot axes, into the kit."""
        verts = [V(matrix @ v.co) if matrix else V(v.co) for v in obj.data.vertices]
        faces = [tuple(p.vertices) for p in obj.data.polygons]
        uvs = [[(verts[i][1] / 2.3, (verts[i][0] + verts[i][2] * .6) / 1.16) for i in f] for f in faces]
        self._solid(self.detail if layer is None else layer, mat, verts, faces, uvs, soft)
        bpy.data.objects.remove(obj, do_unlink=True)

    def figure(self, mat, elements, matrix, resolution=.014):
        """Sculpt from metaball ellipsoids: (centre, radii[, euler degrees])."""
        ball = bpy.data.metaballs.new("Figure")
        ball.resolution = ball.render_resolution = resolution
        ball.threshold = .35
        for item in elements:
            el = ball.elements.new(type="ELLIPSOID")
            el.co = item[0]
            r = max(item[1])
            el.radius = r * 1.62
            el.size_x, el.size_y, el.size_z = (k / r for k in item[1])
            if len(item) > 2:
                from mathutils import Euler
                el.rotation = Euler([math.radians(k) for k in item[2]]).to_quaternion()
        obj = bpy.data.objects.new("Figure", ball)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.update()
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(obj, do_unlink=True)
        out = bpy.data.objects.new("FigureMesh", mesh)
        bpy.context.collection.objects.link(out)
        self.adopt(out, mat, matrix)

    def letters(self, mat, text, pos, right, up, size, depth=.002, layer=None):
        curve = bpy.data.curves.new("Text", "FONT")
        curve.body, curve.align_x, curve.align_y, curve.size, curve.extrude = text, "CENTER", "CENTER", size, depth
        curve.resolution_u = 3
        obj = bpy.data.objects.new("Text", curve)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.update()
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(obj, do_unlink=True)
        out = bpy.data.objects.new("TextMesh", mesh)
        bpy.context.collection.objects.link(out)
        r, u = V(right).normalized(), V(up).normalized()
        m = Matrix((r, u, r.cross(u))).transposed().to_4x4()
        self.adopt(out, mat, Matrix.Translation(V(pos)) @ m, layer)

    # --- Output ---

    def make_object(self, name, layer, solid):
        verts, faces, uvs, slots, mats, soft = [], [], [], [], [], []
        for i, (mat, (vs, fs, us, ss)) in enumerate(sorted(layer.items())):
            base = len(verts)
            verts += [blender(p) for p in vs]
            faces += [tuple(base + k for k in f) for f in fs]
            uvs += us
            soft += ss
            slots += [i] * len(fs)
            mats.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat))
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts, [], faces)
        uv = mesh.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", [c for f in uvs for p in f for c in p])
        for m in mats:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", slots)
        mesh.polygons.foreach_set("use_smooth", [solid] * len(faces))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        if solid:
            mesh.set_sharp_from_angle(angle=math.radians(38))
            # Small beads have steep facets but should still shade as round.
            smooth = {e for f, keep in zip(mesh.polygons, soft) if keep for e in f.edge_keys}
            for e in mesh.edges:
                if e.use_edge_sharp and e.key in smooth:
                    e.use_edge_sharp = False
        mesh.validate()
        mesh.update()
        return obj
