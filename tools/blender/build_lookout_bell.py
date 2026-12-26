"""Crow's Nest lookout bell, telephone and glasses box, with their moving parts separate.

Writes assets/models/props/lookout_bell.glb in ship coordinates. The fixed part of the
nest (duckboard and hatch) stays in build_ship_detail.py, and its shell in the exterior.

Nodes that scripts/interactions/mini_interactions/lookout_bell.gd moves:
  BellClapper       swings about its own Z axis, inside LookoutBell
  BellRope          child of the clapper, with its origin at the clapper's tail
  TelephoneHandset  hangs on the case. +Z points into the nest, +Y up
  TelephoneCord     runs from its origin to (0, 0, 1) and sags towards -Y, to be stretched

Evidence (British Inquiry unless noted):
  Documented      A bell in the nest (question 43), a loud speaking telephone of navy pattern
                  (report, electrical installation) on the starboard side (2435 and 17293), and
                  a box for glasses in the port after corner (11325), empty at sea (226).
  Estimate        Every size and shape, the bell's bracket and rope, and the bell's place at the
                  port side of the rim. The bell is 32 cm across. Mauretania's bell for the same
                  use, in the National Maritime Museum, is 51 cm, which would fill this nest.
  No maker's name or lettering is shown, because no source opened for this gives one.

Usage:
  blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_lookout_bell.py
"""
from math import atan2, cos, pi, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fittings import xyz

OUT = Path(__file__).resolve().parents[2] / "assets/models/props/lookout_bell.glb"
AXIS = Vector((0.0, 0.0, -89.9))    # centre of the nest
BELL_AT = Vector((-0.42, 29.72, -90.604))   # centre of the bell's mouth
PHONE_BEARING = (0.940, -0.342)     # starboard, a little forward of the beam
BOX_BEARING = (-0.707, 0.707)       # port after corner
WALL = 0.955                        # inner face of the parapet

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, roughness, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return mat


bronze = material("LookoutBell_Bronze", (0.62, 0.36, 0.12), 0.3, 0.9)
brass = material("Brass", (0.72, 0.43, 0.12), 0.28, 0.84)
iron = material("Graphite", (0.021, 0.028, 0.036), 0.46, 0.3)
enamel = material("Telephone_Enamel", (0.030, 0.034, 0.038), 0.3, 0.1)
rope = material("Hemp", (0.42, 0.33, 0.21), 0.85)
teak = material("Teak rail", (0.16, 0.059, 0.024), 0.5)


class Part:
    """One node. Points are given in metres in Godot axes, relative to the node's origin."""

    def __init__(self):
        self.verts, self.faces, self.slots, self.mats = [], [], [], []

    def add(self, mat, verts, faces, place=Matrix.Identity(4)):
        if mat not in self.mats:
            self.mats.append(mat)
        base = len(self.verts)
        self.verts += [place @ Vector(v) for v in verts]
        self.faces += [[base + i for i in f] for f in faces]
        self.slots += [self.mats.index(mat)] * len(faces)

    def lathe(self, mat, profile, n=32, place=Matrix.Identity(4)):
        """Profile of (radius, y), from the top down on the outside, about the Y axis."""
        verts, rings = [], []
        for r, y in profile:
            if r < 1e-6:
                rings.append([len(verts)] * n)
                verts.append((0, y, 0))
            else:
                rings.append(list(range(len(verts), len(verts) + n)))
                verts += [(r * cos(i * tau / n), y, r * sin(i * tau / n)) for i in range(n)]
        faces = []
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                k = (i + 1) % n
                face = list(dict.fromkeys((a[i], a[k], b[k], b[i])))
                if len(face) > 2:
                    faces.append(face)
        self.add(mat, verts, faces, place)

    def tube(self, mat, points, radius, n=12):
        """A round bar through the points, closed at both ends."""
        pts = [Vector(p) for p in points]
        side = None
        verts, faces = [], []
        for i, p in enumerate(pts):
            along = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = along.orthogonal() if side is None else side - along * side.dot(along)
            side.normalize()
            other = along.cross(side)
            verts += [p + (side * cos(k * tau / n) + other * sin(k * tau / n)) * radius for k in range(n)]
        for i in range(len(pts) - 1):
            for k in range(n):
                m = (k + 1) % n
                faces.append((i * n + k, i * n + m, i * n + n + m, i * n + n + k))
        faces += [tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))]
        self.add(mat, verts, faces)

    def disc(self, mat, a, b, radius, n=20):
        self.tube(mat, (a, b), radius, n)

    def box(self, mat, centre, size, edge=0.004):
        """A block with chamfered edges, so that it catches the light."""
        half = [s / 2 for s in size]
        verts, index = [], {}
        for axis in range(3):
            for sx in (-1, 1):
                for sy in (-1, 1):
                    for sz in (-1, 1):
                        s = (sx, sy, sz)
                        index[(axis, *s)] = len(verts)
                        verts.append([centre[i] + s[i] * (half[i] - (0 if i == axis else edge)) for i in range(3)])
        faces = []
        for axis in range(3):
            u, v = (axis + 1) % 3, (axis + 2) % 3
            for s in (-1, 1):
                ring = []
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    key = [0, 0, 0]
                    key[axis], key[u], key[v] = s, a, b
                    ring.append(index[(axis, *key)])
                faces.append(ring if s > 0 else ring[::-1])
            for a in (-1, 1):
                for b in (-1, 1):
                    ends = []
                    for w in (-1, 1):
                        key = [0, 0, 0]
                        key[axis], key[u], key[v] = w, a, b
                        ends.append((index[(u, *key)], index[(v, *key)]))
                    ring = [ends[0][0], ends[1][0], ends[1][1], ends[0][1]]
                    faces.append(ring)
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    faces.append([index[(i, sx, sy, sz)] for i in range(3)])
        self.add(mat, verts, faces)

    def node(self, name, parent, at=(0, 0, 0)):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([xyz(v) for v in self.verts], [], self.faces)
        for mat in self.mats:
            mesh.materials.append(mat)
        mesh.polygons.foreach_set("material_index", self.slots)
        mesh.polygons.foreach_set("use_smooth", [True] * len(self.faces))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = parent
        obj.location = xyz(at)
        # Every part is a set of closed solids, so its normals can be made to point outwards.
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.select_set(False)
        mesh.set_sharp_from_angle(angle=0.6)
        return obj


def mount(name, at, inward):
    """An empty whose +Z points into the nest."""
    empty = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(empty)
    empty.location = xyz(at)
    empty.rotation_euler.z = atan2(inward[0], inward[1])
    return empty


def on_wall(bearing, y):
    return Vector((AXIS.x + bearing[0] * WALL, y, AXIS.z + bearing[1] * WALL)), (-bearing[0], -bearing[1])


def bell():
    inward = (AXIS - BELL_AT)
    root = mount("BellMount", BELL_AT, (inward.x, inward.z))
    body = Part()
    body.lathe(bronze, [
        (0, .256), (.040, .254), (.070, .244), (.088, .226), (.097, .206), (.1015, .200), (.1015, .192), (.099, .186),
        (.104, .150), (.112, .112), (.125, .074), (.131, .062), (.1355, .058), (.1355, .050), (.137, .046), (.150, .022),
        (.160, .008), (.160, .002), (.156, 0), (.148, .003), (.138, .024), (.122, .060), (.106, .104), (.097, .148),
        (.090, .194), (.078, .220), (.050, .236), (0, .240)], 56)
    # Crown staple
    body.tube(bronze, [(.030 * cos(a), .250 + .046 * sin(a), 0) for a in [i * pi / 14 for i in range(15)]], .0085, 12)
    body.node("LookoutBell", root)

    bracket = Part()
    out = .235     # just outside the parapet, beyond the bell
    arc = [(0, .352 - .075 * (1 - sin(a)), -out + .075 * (1 - cos(a))) for a in [i * pi / 16 for i in range(9)]]
    bracket.tube(iron, [(0, -.30, -out), (0, .10, -out)] + arc + [(0, .352, 0), (0, .352, .012)], .0125, 14)
    bracket.tube(iron, [(0, .350, 0), (0, .322, 0), (.016, .306, 0), (.016, .290, 0), (0, .280, 0), (-.012, .286, 0)], .006, 10)
    for y in (-.27, -.17):
        bracket.box(iron, (0, y, -out + .022), (.085, .032, .040))
        for x in (-.03, .03):
            bracket.disc(iron, (x, y, -out - .004), (x, y, -out + .004), .008, 6)
    bracket.node("BellBracket", root)

    clapper = Part()
    clapper.tube(iron, [(0, 0, 0), (0, -.185, 0)], .0065, 10)
    clapper.lathe(iron, [(0, -.166)] + [(.026 * sin(a), -.196 + .030 * cos(a)) for a in [i * pi / 10 for i in range(1, 10)]] + [(0, -.226)], 18)
    clapper.tube(iron, [(0, -.220, 0), (0, -.244, 0)], .006, 10)
    moving = clapper.node("BellClapper", root, (0, .236, 0))

    line = Part()
    shape = [(0, .006), (.012, .004), (.012, -.012)]
    y = -.012
    for k in range(3):      # a lanyard with three knots and a tassel
        shape += [(.0075, y - .012), (.0075, y - .070), (.0150, y - .080), (.0190, y - .092), (.0150, y - .104)]
        y -= .104
    shape += [(.0085, y - .010), (.0120, y - .030), (.0205, y - .085), (.0170, y - .088), (0, y - .080)]
    line.lathe(rope, shape, 14)
    line.node("BellRope", moving, (0, -.238, 0))


def telephone():
    at, inward = on_wall(PHONE_BEARING, 29.33)
    # A flat board 25 cm wide touches the round wall with its two edges.
    at += Vector((inward[0], 0, inward[1])) * (WALL - (WALL**2 - .127**2) ** .5 + .014)
    root = mount("TelephoneMount", at, inward)
    case = Part()
    case.box(teak, (0, 0, .002), (.250, .350, .036), .006)
    case.box(enamel, (0, 0, .062), (.190, .270, .092), .010)
    case.box(enamel, (0, .146, .070), (.214, .022, .124), .008)     # weather hood
    for x in (-.108, .108):
        for y in (-.150, .150):
            case.disc(brass, (x, y, .018), (x, y, .026), .010, 6)
    # Cradle for the handset, and a call button
    for y in (.072, -.052):
        case.box(brass, (0, y, .113), (.062, .016, .014), .003)
        for x in (-.028, .028):
            case.tube(brass, [(x, y, .108), (x, y, .150), (x, y + .012, .158)], .0055, 10)
    case.disc(brass, (.066, -.100, .106), (.066, -.100, .116), .019)
    case.disc(iron, (.066, -.100, .114), (.066, -.100, .122), .011)
    case.disc(brass, (-.060, -.128, .062), (-.060, -.150, .062), .013)  # cord gland
    case.node("TelephoneCase", root)

    hand = Part()
    hand.tube(brass, [(0, -.085, 0), (0, .085, 0)], .0115, 16)
    hand.tube(enamel, [(0, -.040, 0), (0, .050, 0)], .0165, 16)
    # Earpiece above and mouthpiece below, both facing the user's head (+Z)
    forward = Matrix.Rotation(pi / 2, 4, "X")
    hand.lathe(brass, [(0, -.016), (.030, -.014), (.036, -.004), (.036, .010), (.030, .016), (.012, .013), (0, .012)][::-1], 28,
        Matrix.Translation((0, .098, .006)) @ forward)
    hand.lathe(brass, [(0, .062), (.018, .060), (.034, .074), (.039, .074), (.036, .062), (.020, .040), (.014, .012), (.016, -.010), (0, -.014)], 28,
        Matrix.Translation((0, -.098, .000)) @ forward)
    hand.node("TelephoneHandset", root, (0, .005, .146))

    cord = Part()
    cord.tube(rope, [(0, -.5 * sin(i * pi / 20) * .16, i / 20) for i in range(21)], .0055, 8)
    cord.node("TelephoneCord", root, (-.060, -.150, .062))


def glasses_box():
    at, inward = on_wall(BOX_BEARING, 29.30)
    root = mount("GlassesBoxMount", at, inward)
    box = Part()
    w, h, d, t = .27, .17, .125, .014
    back = .012
    box.box(teak, (0, 0, back), (w, h, t))
    box.box(teak, (0, 0, back + d), (w, h, t))
    for s in (-1, 1):
        box.box(teak, (s * (w - t) / 2, 0, back + d / 2), (t, h, d - t), .002)
    box.box(teak, (0, -(h - t) / 2, back + d / 2), (w - 2 * t, t, d - t), .002)
    # The lid stands open against the parapet.
    box.box(teak, (0, h / 2 + .066, back - .004), (w + .012, .125, .013))
    for x in (-.08, .08):
        box.tube(brass, [(x - .020, h / 2 + .002, back + .004), (x + .020, h / 2 + .002, back + .004)], .0055, 10)
        box.box(brass, (x, h / 2 + .028, back + .005), (.030, .044, .004), .001)
    box.box(brass, (0, .040, back + d + .009), (.034, .040, .006), .002)    # hasp plate
    box.tube(brass, [(0, .040, back + d + .010), (0, .040, back + d + .020)], .006, 10)
    box.node("GlassesBox", root)


bell()
telephone()
glasses_box()
total = 0
for obj in bpy.context.scene.objects:
    if obj.type == "MESH":
        count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        total += count
        print(f"[lookout_bell] {obj.name}: {count} triangles")
print(f"[lookout_bell] {total} triangles")
assert "FINISHED" in bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_apply=True)
