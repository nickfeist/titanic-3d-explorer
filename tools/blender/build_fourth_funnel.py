"""Build the cutaway of Funnel 4 and the working funnel shown beside it.

  assets/models/props/fourth_funnel_cutaway.glb

It reads the ship's own Funnel4 from titanic_exterior.glb and never changes that file. The
half that is left standing (Funnel4Shell) and the half that is lifted away (Funnel4Cover) are
cut from that mesh, so the closed cutaway and the real funnel match exactly.

What the parts rest on, all from The Shipbuilder, special number, June 1911:
  - Galley chimney built into the fourth funnel: page 44. Nothing found gives its size or place.
    Plate VII draws an unlabelled pipe about 1.4 m wide rising near the middle of the turbine
    casing, so it stands there here.
  - Two skins with a gap between: Fig. 47, "Last Funnel of the Olympic leaving the Shops". The
    same picture shows a round pipe held by two bars.
  - Oval, 24 ft 6 in by 19 ft: page 47. The ship's model already has this size.
  - Smoke from two boiler rooms joining in one uptake: page 47 and Plate VI.
Everything else inside is a reconstruction. The cut edges are drawn thicker than the plating.

blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_fourth_funnel.py
"""
import math
import os

import bmesh
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SOURCE = os.path.join(ROOT, "assets", "models", "exterior", "titanic_exterior.glb")
OUT = os.path.join(ROOT, "assets", "models", "props", "fourth_funnel_cutaway.glb")

# Godot ship axes, metres. The funnel leans aft, so its centre moves with height.
CUT = .36                       # The starboard side of this plane is removed
RX, RZ = 2.92, 3.74             # Measured on Funnel4
BASE, TOP = 19.78, 41.9
SOOT = 39.35                    # The model's own lining starts here
WORKING = -13.6                 # How far forward the working funnel stands
SKIN, GAP, CASING = .16, .42, .12


def centre(y):
    return 46.36 + .0345 * (y - 20)


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
bpy.ops.import_scene.gltf(filepath=SOURCE)
real = bpy.data.objects["Funnel4"]
real.data = real.data.copy()
real.data.transform(real.matrix_world)
for obj in list(bpy.data.objects):
    if obj != real:
        bpy.data.objects.remove(obj)
real.parent = None
real.matrix_world.identity()


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def half(name, keep_port, forward=0.0):
    mesh = real.data.copy()
    b = bmesh.new()
    b.from_mesh(mesh)
    bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(CUT, 0, 0), plane_no=(1, 0, 0),
                           clear_outer=keep_port, clear_inner=not keep_port)
    for v in b.verts:
        v.co.y -= forward
    b.to_mesh(mesh)
    b.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)


class Part:
    """One mesh, given in Godot axes. Faces are seen from both sides (the materials say so)."""

    def __init__(self, name):
        self.name, self.verts, self.faces, self.mats, self.names, self.smooth = name, [], [], [], [], []

    def grid(self, rows, mat, smooth=True, closed=False):
        start, n = len(self.verts), len(rows[0])
        for row in rows:
            self.verts += [(x, -z, y) for x, y, z in row]
        if mat not in self.names:
            self.names.append(mat)
        for j in range(len(rows) - 1):
            for i in range(n if closed else n - 1):
                k = (i + 1) % n
                self.faces.append((start + j * n + i, start + j * n + k, start + (j + 1) * n + k, start + (j + 1) * n + i))
                self.mats.append(self.names.index(mat))
                self.smooth.append(smooth)

    def oval(self, inset, y0, y1, mat, steps=22, forward=0.0):
        """The port wall of an oval casing, from cut edge to cut edge."""
        rx, rz = RX - inset, RZ - inset
        a = math.asin(CUT / rx)
        angles = [a - (math.pi + 2 * a) * i / 48 for i in range(49)]
        self.grid([[(rx * math.sin(t), y, centre(y) + forward + rz * math.cos(t)) for t in angles]
                   for y in (y0 + (y1 - y0) * j / steps for j in range(steps + 1))], mat)

    def edges(self, inset, thick, y0, y1, forward=0.0):
        """The two cut edges of an oval casing, facing starboard."""
        for side in (-1, 1):
            rows = []
            for y in (y0, y1):
                outer = (RZ - inset) * math.sqrt(1 - (CUT / (RX - inset)) ** 2)
                rows.append([(CUT + .012, y, centre(y) + forward + side * (outer - d)) for d in (0, thick)])
            self.grid(rows, "In_Cut", False)

    def box(self, lo, hi, mat):
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        ring = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
        self.grid([[(x, y, z) for x, z in ring] for y in (y0, y1)], mat, False, True)
        self.grid([[(x0, y1, z0), (x1, y1, z0)], [(x0, y1, z1), (x1, y1, z1)]], mat, False)

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        for name in self.names:
            mesh.materials.append(material(name))
        mesh.polygons.foreach_set("material_index", self.mats)
        mesh.polygons.foreach_set("use_smooth", self.smooth)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)


def casing(part, lining, forward=0.0):
    """Two skins, the gap between them, the floor and the cut edges."""
    inner = SKIN + GAP
    part.oval(SKIN, BASE, SOOT, "In_Skin", forward=forward)
    part.edges(0, SKIN, BASE, 42.2, forward)
    part.oval(inner, BASE, TOP, "In_Skin", forward=forward)
    part.oval(inner + CASING, BASE, TOP, lining, forward=forward)
    part.edges(inner, CASING, BASE, TOP, forward)
    rim = []
    for d in (inner, inner + CASING):
        rx, rz = RX - d, RZ - d
        a = math.asin(CUT / rx)
        rim.append([(rx * math.sin(t), TOP, centre(TOP) + forward + rz * math.cos(t)) for t in (a - (math.pi + 2 * a) * i / 48 for i in range(49))])
    part.grid(rim, "In_Cut", False)
    floor = [[(0, BASE, centre(BASE) + forward)] * 49, [(p[0] * 1.15, BASE, centre(BASE) + (p[2] - centre(TOP) - forward) * 1.12 + forward) for p in rim[0]]]
    part.grid(floor, "In_Floor", False)


# --- Funnel 4 ---

half("Funnel4Shell", True)
half("Funnel4Cover", False)

four = Part("Funnel4Inside")
casing(four, "In_Casing")

PIPE_X, PIPE_R = -.95, .70      # Its place across the ship is a guess
PIPE_TOP = 41.6


def pipe_ring(y, r, a0, a1, n=24):
    return [(PIPE_X + r * math.cos(t), y, centre(y) + r * math.sin(t)) for t in (a0 + (a1 - a0) * i / n for i in range(n + 1))]


# The starboard half of the pipe is cut away too. Angles run from aft, round by port, to forward.
OPEN = math.radians(82)
heights = [BASE + (PIPE_TOP - BASE) * j / 12 for j in range(13)]
four.grid([pipe_ring(y, PIPE_R, OPEN, math.tau - OPEN) for y in heights], "In_Pipe")
four.grid([pipe_ring(y, PIPE_R - .09, OPEN, math.tau - OPEN) for y in heights], "In_Soot")
for a in (OPEN, math.tau - OPEN):
    four.grid([[(PIPE_X + r * math.cos(a) + .012, y, centre(y) + r * math.sin(a)) for r in (PIPE_R + .02, PIPE_R - .10)] for y in (BASE, PIPE_TOP)], "In_Cut", False)
four.grid([pipe_ring(PIPE_TOP, r, OPEN, math.tau - OPEN) for r in (PIPE_R, PIPE_R - .09)], "In_Cut", False)
# Held by two bars at each level, as in Fig. 47.
for y in (24.4, 30.0, 35.6, 40.6):
    four.grid([pipe_ring(y + h, PIPE_R + .05, OPEN, math.tau - OPEN) for h in (-.10, .10)], "In_Stay", False)
    for side in (-1, 1):
        reach = (RZ - SKIN - GAP - CASING) * math.sqrt(1 - (PIPE_X / (RX - SKIN - GAP - CASING)) ** 2)
        a, b = sorted((centre(y) + side * PIPE_R, centre(y) + side * reach))
        four.box((PIPE_X - .05, y - .07, a), (PIPE_X + .05, y + .07, b), "In_Stay")
four.build()

# The starboard wires are made fast to this band, so it stays when the side is lifted away.
band = Part("Funnel4Band")
for inset in (-.03, .10):
    rx, rz = RX - inset, RZ - inset
    a = math.asin(CUT / rx)
    arc = [a + (math.pi - 2 * a) * i / 40 for i in range(41)]
    band.grid([[(rx * math.sin(t), y, centre(y) + rz * math.cos(t)) for t in arc] for y in (36.02, 36.52)], "In_Band")
for y in (36.02, 36.52):
    band.grid([[((RX - d) * math.sin(t), y, centre(y) + (RZ - d) * math.cos(t)) for t in arc] for d in (-.03, .10)], "In_Band")
band.build()

# --- The working funnel, on a stand ---

half("WorkingShell", True, WORKING)
work = Part("WorkingInside")
casing(work, "In_Soot", WORKING)
# Below, a wedge parts the uptake in two: one branch from each boiler room.
apex, spread, port = 25.2, 1.25, -1.9
mid = centre(BASE) + WORKING
tip = centre(apex) + WORKING
for side in (-1, 1):
    work.grid([[(x, BASE, mid + side * spread) for x in (port, CUT - .02)], [(x, apex, tip) for x in (port, CUT - .02)]], "In_Skin", False)
    work.grid([[(CUT, BASE, mid + side * (spread - d)) for d in (0, .14)], [(CUT, apex + .06, tip), (CUT, apex - .5, tip)]], "In_Cut", False)
work.grid([[(CUT - .03, BASE, mid - spread), (CUT - .03, BASE, mid + spread)], [(CUT - .03, apex, tip), (CUT - .03, apex, tip)]], "In_Floor", False)
work.box((-3.35, 17.6, mid - 4.25), (3.35, 19.62, mid + 4.25), "In_Stand")
work.box((-3.45, 19.58, mid - 4.35), (3.45, 19.76, mid + 4.35), "In_Trim")
work.build()

bpy.data.objects.remove(real)
bpy.ops.object.select_all(action="DESELECT")
result = bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_texcoords=False, export_image_format="NONE")
assert "FINISHED" in result
for obj in bpy.data.objects:
    if obj.type == "MESH":
        obj.data.calc_loop_triangles()
        print(obj.name, len(obj.data.loop_triangles), "triangles", [m.name for m in obj.data.materials])
