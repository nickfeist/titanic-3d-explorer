"""Build and light the third-class General Room, C-Deck aft, starboard side.

Local origin: ship (5.8, 10.2, 112), on the floor. -Z is the bow and +X the ship's
side. The deck door is in the forward wall, the cabin stairs in the aft wall.

Documented (The Shipbuilder, 1911, text and Fig. 119): 36 x 38 ft (11.0 x 11.6 m);
  pine panelling and framing in white enamel; teak settees, chairs and tables;
  dark boarded dado; close-set beams over two lengthwise girders; slim posts that
  pass through the settee backs; double settees with shaped ends, scrolled arms
  and turned legs; settees along the walls; small tables with armchairs; round
  ports in square recesses with a bracket at each beam; dark frames, arched inside.
Scaled: the taper of the ship's side (1911 plan and the hull model).
Secondary source only: upright piano on the forward wall, music on its desk,
  patterned floor tiles, posters.
Reconstruction: what the frames hold, the wording of the notices, floor pattern
  and colours, dado colour, the boards inside the wall panels, the clock.
Estimate: 2.5 m height, spacing of beams, ports and posts, number and exact
  sizes of furniture, lamps, piano details, table games.

  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_third_class_general_room.py [-- --quick]

Prints the collider lists for the scene file. With "-- --papers" it only
redraws general_room_papers.png, the notices, posters and sheet music.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(__file__))
from interior_kit import UP, Frame, Kit, V
from interior_light import ROOT, finish
from interior_parts import (BRASS, GLOBE, PANE, REFLECT, beam, block, board, column, door, globe_lamp, hand, lit,
                            port_blocker, port_hole, port_plate, porthole, sheet, split_moving, spot)

NAME = "third_class_general_room"
IN, FWD, AFT, CEIL = -5.8, -5.5, 5.5, 2.5
A, M, B = (5.55, FWD), (4.66, 0.0), (3.53, AFT)     # the ship's side, in plan
GIRDERS = (-1.9, 1.6)
PITCH = 11.0 / 16                                   # deck beams, and the wall bays under them
BEAM, GIRDER = .145, .255
DADO = .98                                          # top of the boards; the cap adds 0.04
PORT_V, PORT_R, RECESS = 1.62, .165, .13
DOOR_X, PIANO_X, CLOCK_V = -4.3, .48, 1.79

PAINT, D_PAINT, DARK, D_DARK = "Room_PinePaint", "RoomV_PinePaint", "Room_Dado", "RoomV_Dado"
TEAK, CASE, PAPER, INK, CARD = "RoomV_Teak", "RoomV_PianoCase", "Room_Paper", "RoomV_Ink", "RoomV_Linen"

k = Kit(1912)
rng = k.rng
# Panel moulding with a sloping outer edge. The kit's upright 6 mm edge, seen almost
# end-on at a distance, drew thin white lines on the doors.
k.OVOLO = [(-.018, 0), (-.018, .012), (-.011, .022), (0, .026), (.010, .022), (.013, .012), (.019, .006), (.029, 0)]
boxes, hulls = [], []


# --- Printed papers -------------------------------------------------------------------

# Areas of the sheet, as (u0, v0, u1, v1). Everything on it is original work.
SHEET = {"room": (0, .5, .25, 1), "smoke": (.25, .5, .5, 1), "ship": (.5, .5, .75, 1), "coast": (.75, .5, 1, 1),
         "fields": (0, 0, .25, .5), "music": (.25, .125, .75, .5), "news": (.75, 0, 1, .5)}
NOTICES = {
    "room": ("GENERAL ROOM", [
        ("English", "For the use of", "third-class passengers"),
        ("Svenska", "Sällskapsrum för", "tredje klassens passagerare"),
        ("Norsk", "Selskapsværelse for", "tredje klasses passagerer"),
        ("Suomi", "Oleskeluhuone kolmannen", "luokan matkustajille"),
        ("Deutsch", "Gesellschaftsraum für", "Passagiere dritter Klasse"),
        ("Italiano", "Sala comune per i", "passeggeri di terza classe")]),
    "smoke": ("NO SMOKING", [
        ("English", "Smoking is not allowed", "in this room"),
        ("Svenska", "Rökning är ej tillåten", "i detta rum"),
        ("Norsk", "Røgning er ikke tilladt", "i dette værelse"),
        ("Suomi", "Tupakoiminen on kielletty", "tässä huoneessa"),
        ("Deutsch", "Rauchen ist in diesem", "Raum nicht gestattet"),
        ("Italiano", "È vietato fumare", "in questa sala")])}


def papers():
    """Draw the sheet as flat shapes and render it straight down."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    mats, level = {}, [0.0]

    def ink(code):
        if code not in mats:
            m = mats[code] = bpy.data.materials.new(code)
            m.use_nodes = True
            nodes = m.node_tree.nodes
            nodes.clear()
            e, out = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeOutputMaterial")
            srgb = [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]
            e.inputs[0].default_value = (*[c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in srgb], 1)
            m.node_tree.links.new(e.outputs[0], out.inputs[0])
        return mats[code]

    def show(data, code):
        level[0] += .0004
        obj = bpy.data.objects.new("Ink", data)
        data.materials.append(ink(code))
        sc.collection.objects.link(obj)
        obj.location.z = level[0]
        return obj

    class Page:
        """Draws in a page of width 1, from its lower left. Most pages are 2 high."""

        def __init__(self, key, paper):
            u0, v0, u1, v1 = SHEET[key]
            self.x, self.y, self.w = u0 * 2, v0 * 2, (u1 - u0) * 2
            self.h = (v1 - v0) / (u1 - u0)
            self.bar(paper, 0, 0, 1, self.h)

        def shape(self, code, pts):
            mesh = bpy.data.meshes.new("Shape")
            mesh.from_pydata([(self.x + a * self.w, self.y + b * self.w, 0) for a, b in pts], [], [tuple(range(len(pts)))])
            show(mesh, code)

        def bar(self, code, a, b, c, d):
            self.shape(code, [(a, b), (c, b), (c, d), (a, d)])

        def disc(self, code, a, b, r, sx=1.0, tilt=0.0, n=40):
            c, s = math.cos(tilt), math.sin(tilt)
            self.shape(code, [(a + r * (sx * math.cos(i) * c - math.sin(i) * s), b + r * (sx * math.cos(i) * s + math.sin(i) * c))
                              for i in [j * math.tau / n for j in range(n)]])

        def text(self, code, body, a, b, size, weight=0.0):
            c = bpy.data.curves.new("Text", "FONT")
            c.body, c.align_x, c.align_y, c.size, c.offset = body, "CENTER", "CENTER", size * self.w, weight * self.w
            obj = show(c, code)
            obj.location.x, obj.location.y = self.x + a * self.w, self.y + b * self.w

        def rim(self, code, inset, w):
            t = self.h - inset
            for q in ((inset, inset, 1 - inset, inset + w), (inset, t - w, 1 - inset, t), (inset, inset, inset + w, t), (1 - inset - w, inset, 1 - inset, t)):
                self.bar(code, *q)

    black, red, cream = "26221e", "8a2f22", "ecdcb4"
    for key, (title, lines) in NOTICES.items():
        p = Page(key, "e6dec8")
        p.rim(black, .05, .006)
        p.text(black, title, .5, 1.86, .092, .0022)
        p.bar(black, .3, 1.782, .7, 1.786)
        for i, (language, one, two) in enumerate(lines):
            y = 1.70 - i * .262
            p.text(red, language, .5, y, .042)
            p.text(black, one, .5, y - .066, .060)
            p.text(black, two, .5, y - .132, .060)
        p.text("7d7566", "Reconstruction", .5, .085, .030)

    # A steamer of no particular line, a harbour at evening, and farmland by rail.
    p = Page("ship", "d9b777")
    p.bar("e4cd98", 0, .95, 1, 1.35)
    p.bar(cream, 0, .72, 1, .95)
    p.disc("f1e6c6", .74, 1.18, .13)
    for i in range(3):
        p.disc("c39a63", .36 - .1 * i, 1.33 + .05 * i, .06 + .012 * i, 1.6)
    p.bar("2f5560", 0, .30, 1, .72)
    p.shape(black, [(.12, .60), (.90, .60), (.95, .80), (.06, .77)])
    p.bar(red, .125, .60, .895, .625)
    p.shape("e6dec8", [(.22, .775), (.80, .79), (.78, .855), (.25, .855)])
    p.bar("e6dec8", .32, .855, .70, .90)
    for a in (.38, .52):
        p.shape("8a4a2a", [(a, .90), (a + .07, .90), (a + .058, 1.10), (a - .012, 1.10)])
        p.shape(black, [(a - .010, 1.07), (a + .060, 1.07), (a + .058, 1.10), (a - .012, 1.10)])
    for a in (.19, .82):
        p.bar(black, a, .78, a + .007, 1.22)
    for i in range(14):
        p.disc(black, .28 + .035 * i, .82, .007)
    for i in range(5):
        y = .56 - .055 * i
        p.shape("dfe3d2" if i % 2 else "4d7780", [(.05 + .03 * i, y), (.42 + .1 * (i % 2), y + .010), (.95, y - .006), (.50, y - .012)])
    p.bar(black, 0, 0, 1, .30)
    p.text(cream, "ACROSS", .5, .205, .105, .002)
    p.text(cream, "THE ATLANTIC", .5, .095, .105, .002)

    p = Page("coast", "c8743f")
    p.bar("d99552", 0, 1.35, 1, 1.65)
    p.bar("e5bb74", 0, 1.10, 1, 1.35)
    p.disc("f3dfae", .5, 1.14, .19)
    p.shape("6f5a63", [(0, .90), (1, .90), (1, 1.04), (.82, 1.20), (.66, 1.08), (.47, 1.30), (.30, 1.10), (.16, 1.22), (0, 1.00)])
    p.shape("4a4652", [(0, .86), (1, .86), (1, .99), (.78, .93), (.60, .98), (.36, .95), (.22, 1.06), (0, 1.02)])
    p.bar("38505c", 0, .30, 1, .90)
    for i in range(9):
        p.bar("e5bb74", .37 + .008 * i, .84 - .055 * i, .63 - .010 * i, .853 - .055 * i)
    for a, s in ((.20, 1.0), (.76, .7)):
        p.shape(black, [(a - .11 * s, .60), (a + .11 * s, .60), (a + .14 * s, .65), (a - .13 * s, .65)])
        p.shape(cream, [(a + .005, .66), (a + .13 * s, .67), (a + .005, .66 + .30 * s)])
        p.shape("d9c08c", [(a - .010, .66), (a - .010, .66 + .25 * s), (a - .11 * s, .67)])
    p.bar(black, 0, 0, 1, .30)
    p.text(cream, "HARBOURS", .5, .205, .100, .002)
    p.text(cream, "OF THE WEST", .5, .095, .100, .002)

    p = Page("fields", "a9c0bd")
    p.bar("d8dcc4", 0, 1.10, 1, 1.45)
    for a, b, r in ((.25, 1.62, .07), (.34, 1.65, .09), (.45, 1.62, .06), (.75, 1.75, .06), (.83, 1.76, .075)):
        p.disc("eceadb", a, b, r, 1.6)
    p.shape("7f9476", [(0, .8), (1, .8), (1, 1.12), (.7, 1.22), (.45, 1.10), (.2, 1.18), (0, 1.05)])
    p.shape("c9a248", [(0, .30), (1, .30), (1, .94), (0, 1.02)])
    for i in range(-1, 2):
        p.shape("a97f34", [(.5 + i * .30 - .02, .30), (.5 + i * .30 + .02, .30), (.56 + i * .055 + .003, .96), (.56 + i * .055 - .003, .96)])
    p.shape("6d8055", [(0, .98), (1, .905), (1, .955), (0, 1.03)])
    p.bar(red, .16, .99, .30, 1.10)
    p.shape("3a2f2a", [(.14, 1.10), (.32, 1.10), (.23, 1.18)])
    for i in range(4):
        p.bar(black, .52 + .10 * i, .97, .61 + .10 * i, 1.015)
    p.bar(black, .92, .96, .97, 1.04)
    p.bar("3d4a34", 0, 0, 1, .30)
    p.text(cream, "NEW COUNTRY", .5, .205, .096, .002)
    p.text(cream, "BY RAIL", .5, .095, .096, .002)

    # Two pages of music: staves and scattered notes, with no real tune or title.
    p = Page("music", "ddd4ba")
    p.bar("a89f88", .498, 0, .502, p.h)
    for side in (0, .5):
        for row in range(6):
            y = p.h - .06 - row * .110
            for j in range(5):
                p.bar("55504a", side + .05, y - j * .0095, side + .45, y - j * .0095 + .0014)
            for j in range(13):
                a, b = side + .075 + j * .029, y - .0095 * rng.choice((0, .5, 1, 1.5, 2, 2.5, 3, 3.5, 4))
                p.disc(black, a, b, .0052, 1.35, .35, 14)
                p.bar(black, a + .0052, b, a + .0068, b + .032)
                if j % 4 == 3:
                    p.bar("55504a", a + .0165, y - .038, a + .0178, y + .0014)
    p = Page("news", "d5cdb6")
    p.text(black, "THE NEWS", .5, 1.85, .13, .002)
    p.bar(black, .06, 1.76, .94, 1.764)
    for col in range(3):
        for row in range(62):
            w = .27 if row % 9 != 8 else .27 * rng.uniform(.3, .8)
            if row % 17:
                p.bar("6b655a", .07 + col * .30, 1.70 - row * .026, .07 + col * .30 + w, 1.710 - row * .026)

    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 2.0
    cam.location = (1, 1, 5)
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.engine = "CYCLES"
    sc.cycles.device, sc.cycles.samples, sc.cycles.use_denoising = "CPU", 24, False
    sc.render.resolution_x = sc.render.resolution_y = 2048
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGB"
    sc.render.filepath = os.path.join(ROOT, "textures", "general_room_papers.png")
    bpy.ops.render.render(write_still=True)
    print("[general_room] Saved", sc.render.filepath)


def paper(f, key, u0, u1, v0, v1, d):
    """Part of the printed sheet on a flat card."""
    a, b, c, e = SHEET[key]
    m = .003
    pts, uv = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], [(a + m, b + m), (c - m, b + m), (c - m, e - m), (a + m, e - m)]
    if hand(f) < 0:
        pts, uv = pts[::-1], uv[::-1]
    k._store(k.shell, PAPER, [f.at(*p, d) for p in pts], [(0, 1, 2, 3)], [uv])


def picture_hole(u, v=1.64, h=.80):
    """The boards stop behind a frame, so that no joint runs dark under it."""
    return (u - h / 4 - .025, u + h / 4 + .025, v - h / 2 - .025, v + h / 2 + .025)


def picture(f, key, u, v=1.64, h=.80, arched=True):
    """Dark frame. The posters have the arched opening of the 1911 plate."""
    w, s = h * .5, hand(f)
    paper(f, key, u - w / 2, u + w / 2, v - h / 2, v + h / 2, .010)
    k.sweep(D_DARK, [f.at(u + a * w / 2, v + b * h / 2) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
            [(a * s, b) for a, b in [(-.006, 0), (-.006, .018), (.004, .026), (.022, .030), (.040, .026), (.050, .014), (.050, 0)]], f.n, True, .3)
    if arched:
        r = w / 2
        for e in (-1, 1):
            arc = [(u + e * r * math.cos(t), v + h / 2 - r * .62 + r * .62 * math.sin(t)) for t in [i * math.pi / 20 for i in range(11)]]
            board(k, D_DARK, f, [(u + e * r, v + h / 2)] + arc, .011, .016)


# --- Shell ----------------------------------------------------------------------------

def side_frames():
    """The two straight lengths of the ship's side. u runs aft, n into the room."""
    out = []
    for p, q in ((A, M), (M, B)):
        length = math.dist(p, q)
        ux, uz = (q[0] - p[0]) / length, (q[1] - p[1]) / length
        out.append((Frame((p[0], 0, p[1]), (ux, 0, uz), (-uz, 0, ux)), length))
    return out


def side_x(z):
    p, q = (A, M) if z < 0 else (M, B)
    return p[0] + (q[0] - p[0]) * (z - p[1]) / (q[1] - p[1])


def boards(f, u0, u1, v0, v1, mat, width=.105, holes=(), ends=(.06, .06)):
    """Vertical boards with V joints, like interior_parts.boarding. Here the
    lightmapped wall stops at each joint and the joint tucks in behind it. Joint
    faces narrower than a texel of the light map showed as white sparkles."""
    n = max(1, round((u1 - u0) / width))
    half, depth = .0045, .0056
    seams = [u0 + (u1 - u0) * i / n for i in range(1, n)]
    sheet(k, mat, f, u0, u1, v0, v1, [*holes, *((s - half, s + half, v0, v1) for s in seams)])
    for s in seams:
        runs = [(v0, v1)]
        for a, b, lo, hi in holes:
            if a < s < b:
                runs = [q for x, y in runs for q in ((x, min(y, lo)), (max(x, hi), y)) if q[1] - q[0] > .02]
        for lo, hi in runs:
            # A moulding covers each end. Cuts just clear of it keep its dark from spreading.
            a, b = lo + ends[0], hi - ends[1]
            m = max(1, math.ceil((b - a) / .3))
            cuts = [lo] + [a + (b - a) * j / m for j in range(m + 1)] + [hi]
            row = [(-half - .002, .0008), (-half + .0008, .0018), (0, depth), (half - .0008, .0018), (half + .002, .0008)]
            verts = [f.at(s + a, v, -d) for v in cuts for a, d in row]
            faces = [q if hand(f) > 0 else q[::-1] for j in range(len(cuts) - 1) for c in range(4)
                     for q in [(j * 5 + c, j * 5 + c + 1, j * 5 + c + 6, j * 5 + c + 5)]]
            k._store(k.detail, lit(mat), verts, faces, [[(0, 0)] * 4] * len(faces))


def lining(f, u0, u1, edges, holes=()):
    """Dark boarded dado, then white boards framed by stiles and rails. edges are the
    stiles. The boards are set out bay by bay, so every outer joint is under a stile."""
    boards(f, u0, u1, 0, DADO, DARK, ends=(.185, .055))
    k.run(D_DARK, f, u0 + .002, u1 - .002, .002, Kit.SKIRTING)
    k.run(D_DARK, f, u0 + .002, u1 - .002, DADO - .035, [(0, 0), (0, .020), (.012, .026), (.034, .030), (.046, .046), (.068, .046), (.076, .034), (.078, 0)])
    k.rect(PAINT, f, u0, u1, DADO, DADO + .085)
    for a, b in zip(edges, edges[1:]):
        inside = [h for h in holes if a < (h[0] + h[1]) / 2 < b]
        boards(f, a, b, DADO + .085, 2.245, PAINT, .115, inside)
        boards(f, a, b, 2.245, CEIL, PAINT, .115)
    for lo, hi in ((DADO + .043, DADO + .125), (2.205, 2.285)):
        block(k, D_PAINT, f, (u0 + .002, u1 - .002), (lo, hi), (-.002, .018), .006, .35)
    for e in edges:
        block(k, D_PAINT, f, (max(u0 + .002, e - .038), min(u1 - .002, e + .038)), (DADO + .122, CEIL - .004), (-.002, .021), .006, .3)


def bead(f, u0, u1, v0, v1):
    """Moulding round the inside of a framed bay."""
    s = hand(f)
    k.sweep(D_PAINT, [f.at(a, b) for a, b in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))],
            [(a * s, b) for a, b in [(-.020, -.002), (-.020, .005), (-.012, .013), (-.004, .017), (0, .014), (0, -.002)]], f.n, True, .35)


def bays(f, edges, skip=()):
    for i, (a, b) in enumerate(zip(edges, edges[1:])):
        if i not in skip:
            # A hair off the stiles. Corners that touch them would bake black.
            bead(f, a + .040, b - .040, DADO + .127, 2.203)


def end_wall(f, s, x1, n, pictures, holes=()):
    """Forward or aft wall. u is s times the room's X, so both are set out in X."""
    span = lambda a, b: tuple(sorted((s * a, s * b)))
    gap = .505
    left, right = (IN, DOOR_X - gap), (DOOR_X + gap, x1)
    edges = [right[0] + (right[1] - right[0]) * i / n for i in range(n + 1)]
    hung = [(s * (sum(left) / 2 if i < 0 else (edges[i] + edges[i + 1]) / 2), key, arched) for i, key, arched in pictures]
    for lo, hi, xs in ((*left, left), (*right, edges)):
        us = sorted(s * x for x in xs)
        lining(f, *span(lo, hi), us, [picture_hole(u) for u, *_ in hung] + list(holes))
        bays(f, us)
    # Plain wall behind and above the door.
    u0, u1 = span(DOOR_X - gap, DOOR_X + gap)
    k.rect(PAINT, f, u0, u1, 0, CEIL)
    block(k, D_PAINT, f, (u0 + .002, u1 - .002), (2.205, 2.285), (-.002, .018), .006, .35)
    door(k, f, s * DOOR_X, 0, .80, 2.0, PAINT, rows=((.06, .36), (.42, .60), (.66, .92)), hinge=-s)
    for u, key, arched in hung:
        picture(f, key, u, arched=arched)


def shell():
    k.poly("Room_PatternTile", [V(IN, 0, FWD), V(A[0], 0, FWD), V(M[0], 0, 0), V(B[0], 0, AFT), V(IN, 0, AFT)], UP, grain=(1, 0, 0), jitter=False)
    end_wall(Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1)), 1, A[0], 12,
             [(-1, "smoke", False), (1, "ship", True), (3, "room", False), (7, "coast", True), (9, "fields", True)],
             [(PIANO_X - .12, PIANO_X + .12, CLOCK_V - .12, CLOCK_V + .12)])
    end_wall(Frame((0, 0, AFT), (-1, 0, 0), (0, 0, -1)), -1, B[0], 10, [(-1, "room", False), (2, "fields", True), (6, "ship", True)])

    # Centreline wall. Its bays line up with the beams.
    f = Frame((IN, 0, 0), (0, 0, -1), (1, 0, 0))
    edges = [FWD + PITCH * i for i in range(17)]
    hung = [((edges[i] + edges[i + 1]) / 2, key, arched) for i, key, arched in ((4, "coast", True), (7, "smoke", False), (11, "ship", True))]
    lining(f, FWD, AFT, edges, [picture_hole(u) for u, *_ in hung])
    bays(f, edges)
    for u, key, arched in hung:
        picture(f, key, u, arched=arched)

    for part, (f, length) in enumerate(side_frames()):
        ship_side(f, length, part)


def ship_side(f, length, part):
    """A recessed port in every second bay, and a bracket at every beam."""
    step, s = length / 8, hand(f)
    edges = [step * i for i in range(9)]
    ports = [(step * (i + .5), PORT_V) for i in range(0, 8, 2)]
    half, lo, hi, fall = .262, PORT_V - .335, PORT_V + .285, .03
    lining(f, 0, length, edges, [(u - half, u + half, lo, hi) for u, _ in ports])
    bays(f, edges, range(0, 8, 2))
    g = Frame(f.at(0, 0, -RECESS), f.u, f.n)
    for u, v in ports:
        # The round plate laps over the sheet, so no light shows at the join.
        sheet(k, PAINT, g, u - half - .01, u + half + .01, lo - fall - .01, hi + .01, [port_hole(u, v, .245)], -.0006)
        port_plate(k, PAINT, g, u, v, PORT_R + .01, .255)
        porthole(k, g, u, v, PORT_R, .05, None, PAINT, BRASS, deadlight=None)
        # Reveals. The sill slopes down to the glass.
        front = [(u - half, lo), (u + half, lo), (u + half, hi), (u - half, hi)]
        back = [(u - half, lo - fall), (u + half, lo - fall), (u + half, hi), (u - half, hi)]
        for i in range(4):
            j = (i + 1) % 4
            q = [f.at(*front[i]), f.at(*front[j]), f.at(*back[j], -RECESS - .003), f.at(*back[i], -RECESS - .003)]
            n = (q[1] - q[0]).cross(q[3] - q[0])
            k.poly(PAINT, q, n if n.dot(f.at(u, v) - q[0]) > 0 else -n, grain=f.n)
        # A small bead over the corners at the back, which otherwise show as dark slits.
        k.sweep(D_PAINT, [g.at(*p) for p in back], [(a * s, b) for a, b in [(-.002, .003), (-.002, .012), (-.008, .012), (-.012, .008), (-.012, .003)]], f.n, True, .3)
        k.sweep(D_PAINT, [f.at(*p) for p in front], [(a * s, b) for a, b in [(-.007, -.012), (-.007, .012), (.004, .022), (.024, .018), (.030, -.002)]], f.n, True, .3)
        block(k, D_PAINT, f, (u - half - .035, u + half + .035), (lo - .040, lo - .014), (-.002, .042), .008, .3)
        bead(f, u - step / 2 + .040, u + step / 2 - .040, DADO + .127, lo - .044)
    port_blocker(k, g, -.35, length + .35, -.2, 2.9, ports, PORT_R + .015)
    for u in edges[1:] if part == 0 else edges[1:-1]:
        knee(f, u)
    if part == 0:
        # Cover strips over the open joint where the ship's side bends.
        for mat, v, d in ((D_DARK, (.004, .18), .038), (D_DARK, (.181, DADO - .036), .012), (D_DARK, (DADO - .035, DADO + .043), .049), (D_PAINT, (DADO + .044, CEIL - .004), .025)):
            block(k, mat, f, (length - .016, length + .016), v, (-.002, d), .005, .3)


def knee(f, u):
    """Curved bracket between a side frame and its beam."""
    e = Frame(f.at(u, 0, .020), f.n, f.u)      # u runs out from the wall
    top, w, h = CEIL - BEAM - .003, .30, .36
    arc = [(w - w * math.sin(t), top - .03 - (h - .03) * (1 - math.cos(t))) for t in [i * math.pi / 24 for i in range(13)]]
    board(k, D_PAINT, e, [(0, top), (w, top)] + arc + [(0, top - h)], -.008, .008)
    k.sweep(D_PAINT, [e.at(a, b) for a, b in arc], [(-.004, -.026), (.004, -.026), (.004, .026), (-.004, .026)], e.n)


def ceiling():
    half, side = .055, .083
    spans = lambda z: ((IN, GIRDERS[0] - .07), (GIRDERS[0] + .07, GIRDERS[1] - .07), (GIRDERS[1] + .07, side_x(z)))
    for i in range(16):
        z0 = FWD + PITCH * i + (half - .003 if i else 0)
        z1 = FWD + PITCH * (i + 1) - (half - .003 if i < 15 else 0)
        for (a0, a1), (_, b1) in zip(spans(z0), spans(z1)):
            k.poly(PAINT, [V(a0, CEIL, z0), V(a1, CEIL, z0), V(b1, CEIL, z1), V(a0, CEIL, z1)], (0, -1, 0))
    # Behind the beams and girders, seen only through the small gaps at their ends.
    for i in range(1, 16):
        z = FWD + PITCH * i
        k.poly(PAINT, [V(IN, CEIL + .002, z - .08), V(side_x(z - .08), CEIL + .002, z - .08), V(side_x(z + .08), CEIL + .002, z + .08), V(IN, CEIL + .002, z + .08)], (0, -1, 0))
    for x in GIRDERS:
        k.poly(PAINT, [V(x - .1, CEIL + .003, FWD), V(x + .1, CEIL + .003, FWD), V(x + .1, CEIL + .003, AFT), V(x - .1, CEIL + .003, AFT)], (0, -1, 0))
    # Beams stop just short of what they meet, or their buried ends would bake black.
    for i in range(1, 16):
        z = FWD + PITCH * i
        for x0, x1 in ((IN + .024, GIRDERS[0] - side), (GIRDERS[0] + side, GIRDERS[1] - side), (GIRDERS[1] + side, side_x(z) - .026)):
            beam(k, (x0, CEIL, z), (x1, CEIL, z), BEAM, half * 2, PAINT, "boxed")
    w, d = .080, GIRDER
    prof = [(w, -.004), (w, d - .055), (w + .012, d - .045), (w + .016, d - .020), (w + .008, d)]
    prof += [(-a, b) for a, b in prof[::-1]]
    for x in GIRDERS:
        k.sweep(D_PAINT, [V(x, CEIL, FWD + .024), V(x, CEIL, AFT - .024)], prof, (0, -1, 0), step=.34)


# --- Furniture ------------------------------------------------------------------------

def smooth(pts, n=5):
    """Catmull-Rom curve through 2D points."""
    p, out = [pts[0], *pts, pts[-1]], []
    for i in range(1, len(p) - 2):
        for t in [j / n for j in range(n)]:
            out.append(tuple(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                             for a, b, c, d in zip(p[i - 1], p[i], p[i + 1], p[i + 2])))
    return out + [pts[-1]]


LEG = [(.013, 0), (.020, .008), (.020, .030), (.013, .046), (.022, .066), (.031, .110), (.033, .145), (.027, .190), (.018, .222), (.028, .238), (.028, .250), (.018, .262), (.024, .285), (.031, .300), (.031, .345)]
STUMP = [(.024, 0), (.024, .018), (.014, .030), (.023, .060), (.026, .095), (.019, .135), (.013, .165), (.021, .178), (.021, .190), (.014, .200), (.017, .225), (.017, .245)]


def bench_side(g, length, seats, top):
    """One seat of slats facing d, with its sloping back, scrolled arms and turned legs."""
    h, lean = length / 2, .15
    b = Frame(g.at(0, .44, .165), g.u, g.n * math.cos(lean) + UP * math.sin(lean), UP * math.cos(lean) - g.n * math.sin(lean))
    tall = (top - .45) / math.cos(lean)
    n = round(tall / .070)
    for i in range(n):
        v = .012 + tall * i / n
        block(k, TEAK, b, (-h + .02, h - .02), (v, v + tall / n - .009), (-.010, .010), .005, .32)
    for i in range(7):
        d, v = .185 + i * .0505, .428 + .010 * ((i - 2.2) / 4) ** 2
        block(k, TEAK, g, (-h + .02, h - .02), (v - .022, v), (d, d + .041), .006, .32)
    block(k, TEAK, g, (-h + .02, h - .02), (.345, .404), (.486, .512), .006, .32)
    arm = smooth([(.125, .800), (.165, .742), (.250, .706), (.350, .700), (.440, .706), (.505, .700)], 4)
    for i in range(1, 17):
        a, r = i / 16 * 1.35 * math.tau, .032 * (1 - .72 * i / 16)
        arm.append((.505 + r * math.sin(a), .668 + r * math.cos(a)))
    for i in range(seats + 1):
        u = -h + .055 + (length - .11) * i / seats
        block(k, TEAK, g, (u - .022, u + .022), (.345, .404), (.09, .485), .005, .3)
        block(k, TEAK, b, (u - .024, u + .024), (-.02, tall - .015), (-.034, -.011), .005, .3)
        k.lathe(TEAK, g.at(u, .001, .470), LEG, 16)
        k.lathe(TEAK, g.at(u, .437, .470), STUMP, 14)
        k.sweep(TEAK, [g.at(u, v, d) for d, v in arm], [(-.010, -.021), (-.006, -.026), (.006, -.026), (.010, -.021), (.010, .021), (.006, .026), (-.006, .026), (-.010, .021)], g.u)


def bench_end(e, top, double):
    """Shaped end board, after the 1911 plate. u is the depth of the seat."""
    side = smooth([(.440, .315), (.530, .335), (.556, .400), (.535, .475), (.440, .545), (.330, .610), (.250, .710), (.205, .840), (.178, .960 - (1.09 - top) * .4), (.160, top - .02), (.118, top + .038), (.060, top + .058)], 4)
    outline = side + [(-d, v) for d, v in side[::-1]] if double else [(.03, .315)] + side + [(.03, top + .058)]
    k.tube(TEAK, [e.at(a, b) for a, b in outline], .0195, 8, True)
    # The faces start clear of the rim. Corners inside it would bake black.
    m, inset = len(outline), []
    for i, (a, b) in enumerate(outline):
        (x0, y0), (x1, y1) = outline[i - 1], outline[(i + 1) % m]
        q = math.hypot(x1 - x0, y1 - y0)
        inset.append((a - (y1 - y0) / q * .024, b + (x1 - x0) / q * .024))
    ju, jv = rng.random(), rng.random()
    uv = lambda p: (p[1] / 2.3 + ju, p[0] / 1.16 + jv)
    rings = [(outline, -.004), (inset, -.015), (inset, .015), (outline, .004)]
    verts = [e.at(*p, d) for ring, d in rings for p in ring]
    faces = [tuple(range(2 * m - 1, m - 1, -1)), tuple(range(2 * m, 3 * m))]
    uvs = [[uv(p) for p in inset[::-1]], [uv(p) for p in inset]]
    for r in (0, 2, 3):
        for i in range(m):
            j, r1 = (i + 1) % m, (r + 1) % 4
            faces.append((r * m + i, r * m + j, r1 * m + j, r1 * m + i))
            uvs.append([uv(rings[r][0][i]), uv(rings[r][0][j]), uv(rings[r1][0][j]), uv(rings[r1][0][i])])
    k._solid(k.detail, TEAK, verts, faces, uvs)


def settee(x, z, length=2.6):
    """Double settee, back to back under a girder."""
    top = 1.09
    for yaw in (90, -90):
        bench_side(spot(x, 0, z, yaw), length, 4, top)
    k.box(TEAK, (x, top + .018, z), (.215, .036, length - .03), .014, step=.32)
    for s in (-1, 1):
        bench_end(Frame((x, 0, z + s * (length / 2 + .002)), (1, 0, 0), (0, 0, s)), top, True)
    boxes.append(((x, .575, z), (1.10, 1.15, length + .04)))


def wall_settee(f, u, length, seats):
    """Single settee against a wall frame."""
    top = .90
    g = Frame(f.at(u, 0, .035), f.u, f.n)
    bench_side(g, length, seats, top)
    block(k, TEAK, g, (-length / 2 + .02, length / 2 - .02), (top, top + .034), (.030, .118), .012, .32)
    for s in (-1, 1):
        bench_end(Frame(g.at(s * (length / 2 + .002), 0), g.n, g.u * s), top, False)
    corners = [f.at(u + a * (length / 2 + .03), v, d) for a in (-1, 1) for v in (0, 1.0) for d in (0, .59)]
    if max(abs(f.n.x), abs(f.n.z)) > .999:
        lo, hi = [V([fn(c[i] for c in corners) for i in range(3)]) for fn in (min, max)]
        boxes.append(((lo + hi) / 2, hi - lo))
    else:
        hulls.append(corners)


def turned_seat(mat, rings, f):
    """Closed shape from stacked rings, with the grain running straight across."""
    m, ju, jv = len(rings[0]), rng.random(), rng.random()
    verts = [p for r in rings for p in r]
    uv = [((p - f.o).dot(f.n) / 2.3 + ju, ((p - f.o).dot(f.u) + p.y) / 1.16 + jv) for p in verts]
    faces = [(i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j) for i in range(len(rings) - 1) for j in range(m)]
    faces += [tuple(range(m - 1, -1, -1)), tuple(range((len(rings) - 1) * m, len(rings) * m))]
    k._solid(k.detail, mat, verts, faces, [[uv[i] for i in q] for q in faces])


def chair(x, z, yaw):
    """Low armchair with a bowed back rail that sweeps down into the arms."""
    g = spot(x, 0, z, yaw)
    power = lambda q, p: math.copysign(abs(q) ** p, q)
    ring = lambda s, v: [g.at(s * (.221 + .011 * math.sin(a)) * power(math.cos(a), .55), v, s * .222 * power(math.sin(a), .62)) for a in [i * math.tau / 28 for i in range(28)]]
    turned_seat(TEAK, [ring(.90, .405), ring(.98, .410), ring(1, .422), ring(1, .434), ring(.97, .442), ring(.80, .438), ring(.5, .430), ring(.06, .428)], g)
    # Arms and back in one bow, from the front of one arm to the other.
    def bow(t):
        out = .02 - .275 * math.cos(t) if abs(t) < math.pi / 2 else .02 + .17 * (abs(t) - math.pi / 2) / .55
        return g.at(.262 * math.sin(t) if abs(t) < math.pi / 2 else math.copysign(.262, t), .665 + .150 * max(0, math.cos(t) * 1.15 - .15) ** 1.1, out)
    reach = math.pi / 2 + .55
    k.tube(TEAK, [bow(-reach + 2 * reach * i / 34) for i in range(35)], [.021 if 1 < i < 33 else .025 for i in range(35)], 10)
    for s in (-1, 1):
        k.lathe(TEAK, g.at(s * .185, .001, .165), [(r * .82, h * 1.176) for r, h in LEG], 14)
        k.tube(TEAK, [g.at(s * .195, .001, -.225), g.at(s * .183, .20, -.196), g.at(s * .172, .41, -.170)], [.014, .018, .019], 8)
        k.tube(TEAK, [g.at(s * .185, .165, .165), g.at(s * .186, .165, -.02), g.at(s * .186, .165, -.200)], [.009, .013, .009], 7)
        k.tube(TEAK, [g.at(s * .205, .430, .130), g.at(s * .222, .50, .135), g.at(s * .240, .58, .140), g.at(s * .258, .652, .145)], [.013, .020, .013, .015], 10)
    k.tube(TEAK, [g.at(-.186, .165, -.02), g.at(0, .165, -.02), g.at(.186, .165, -.02)], [.009, .013, .009], 7)
    # Flat slats from the seat up to the rail.
    for t in (-.92, -.56, -.19, .19, .56, .92):
        p1, p0 = bow(t), g.at(.190 * math.sin(t), .435, .01 - .200 * math.cos(t))
        side = (g.u * math.cos(t) + g.n * math.sin(t)).normalized()
        across = side - (p1 - p0).normalized() * side.dot((p1 - p0).normalized())
        k.sweep(TEAK, [p0, p0.lerp(p1, .5), p1], [(-.005, -.017), (.005, -.017), (.005, .017), (-.005, .017)], across)


def table(x, z, game=None):
    k.box(TEAK, (x, .742, z), (.74, .026, .74), .009, step=.19)
    k.box(TEAK, (x, .714, z), (.62, .032, .62), .006, step=.2)
    k.lathe(TEAK, (x, .06, z), [(.060, 0), (.064, .02), (.050, .05), (.034, .09), (.036, .12), (.052, .19), (.057, .25), (.047, .32), (.032, .40), (.030, .44), (.044, .455), (.044, .475), (.032, .49), (.040, .55), (.075, .615), (.110, .640)], 24)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        d = V(math.cos(a), 0, math.sin(a))
        k.sweep(TEAK, [V(x, 0, z) + d * r + UP * h for r, h in smooth([(.030, .165), (.110, .155), (.210, .085), (.285, .035), (.330, .024)], 4)],
                [(-.020, -.020), (.020, -.020), (.020, .020), (-.020, .020)], UP.cross(d))
    y = .756
    if game == "draughts":
        k.box(TEAK, (x, y + .006, z), (.36, .012, .36), .003)
        for i in range(64):
            a, b = i % 8, i // 8
            px, pz = x + (a - 3.5) * .040, z + (b - 3.5) * .040
            k.box(INK if (a + b) % 2 else CARD, (px, y + .0125, pz), (.0396, .0016, .0396), 0)
            if (a + b) % 2 and (b < 3 or b > 4) and rng.random() < .8:
                k.lathe("RoomV_RedLead" if b < 3 else CARD, (px, y + .0135, pz), [(.0150, 0), (.0160, .002), (.0160, .006), (.0145, .008), (.011, .007), (.001, .007)], 16)
    elif game == "books":
        for i, (w, l, mat, yaw) in enumerate(((.13, .19, D_DARK, 12), (.12, .18, "RoomV_Velvet", -9))):
            g, v = spot(x + .12, 0, z - .10, yaw), y + .001 + i * .027
            for lo, hi in ((v, v + .003), (v + .023, v + .026)):
                block(k, mat, g, (-w / 2, w / 2), (lo, hi), (-l / 2, l / 2), .001)
            block(k, mat, g, (-w / 2 - .002, -w / 2 + .003), (v, v + .026), (-l / 2, l / 2), .001)
            block(k, CARD, g, (-w / 2 + .003, w / 2 - .004), (v + .003, v + .023), (-l / 2 + .004, l / 2 - .004), 0)
    elif game == "news":
        g = Frame((x - .05, y + .0045, z + .04), (1, 0, .22), UP, V(.22, 0, -1).normalized())
        k.box(CARD, g.at(0, 0, -.0022), (.19, .004, .38), 0, Matrix((g.u, g.n, -g.v)).transposed())
        paper(g, "news", -.095, .095, -.19, .19, .0004)
    elif game == "dominoes":
        for i in range(9):
            g = spot(x - .20 + i * .045, 0, z + .05 * math.sin(i * .9), 90 if i % 3 else 0)
            block(k, INK, g, (-.011, .011), (y, y + .007), (-.021, .021), .001)
            block(k, CARD, g, (-.0095, .0095), (y + .0068, y + .0076), (-.0195, .0195), 0)
            for e in (-1, 1):
                for j in range(1 + (i * 5 + e) % 3):
                    k.lathe(INK, g.at((j - .7) * .005, y + .0076, e * (.010 + .003 * (j % 2))), [(.0017, 0), (.0016, .0003)], 6)


def table_group(x, z, game, third=0):
    table(x, z, game)
    chair(x, z - .60, 180)
    chair(x, z + .60, 0)
    boxes.append(((x, .43, z), (.74, .86, 1.72)))
    if third:
        chair(x + third * .60, z, 90 * third)
        boxes.append(((x + third * .60, .43, z), (.52, .86, .52)))


def piano():
    """Upright piano, with no maker's name. PianoLid is the fall over the keys."""
    f = Frame((PIANO_X, 0, FWD + .055), (1, 0, 0), (0, 0, 1))
    flat, w = "Room_PianoCase", .735
    inner = w - .036
    cheek = [(0, .002), (.355, .002), (.365, .09), (.345, .12), (.345, .50), (.40, .555), (.555, .585), (.600, .620), (.605, .705), (.575, .748), (.470, .765), (.400, .800), (.365, .870), (.350, .960), (.345, 1.235), (0, 1.235)]
    for s in (-1, 1):
        board(k, CASE, Frame(f.at(s * (w - .018), 0), f.n, f.u * s), cheek, -.018, .018)
        k.lathe(CASE, f.at(s * (w - .040), .09, .545), [(.036, 0), (.040, .012), (.026, .030), (.032, .060), (.040, .130), (.042, .190), (.034, .270), (.026, .340), (.036, .360), (.036, .378), (.026, .395), (.034, .440), (.044, .475), (.044, .500)], 20)
        block(k, CASE, f, tuple(sorted((s * (w + .004), s * (w - .085)))), (.002, .092), (.33, .600), .010, .3)
        block(k, CASE, f, tuple(sorted((s * inner, s * .618))), (.646, .722), (.385, .575), .010, .2)
        k.lathe(BRASS, f.at(s * .075, .052, .335), [(.013, 0), (.013, .004), (.009, .006), (.009, .040)], 12, f.n)
        block(k, BRASS, f, (s * .075 - .026, s * .075 + .026), (.043, .053), (.370, .455), .004, .2)
    block(k, CASE, f, (-inner, inner), (.10, 1.232), (0, .290), .004, .3)
    block(k, CASE, f, (-inner, inner), (.002, .115), (0, .335), .008, .3)
    # Lower doors, keybed, the rail in front of the keys and the rail behind them.
    low = Frame(f.at(0, 0, .290), f.u, f.n)
    for a, b in ((-inner + .03, -.02), (.02, inner - .03)):
        k.panel(low, a, b, .16, .545, flat)
    block(k, CASE, f, (-inner, inner), (.585, .648), (.28, .592), .008, .3)
    block(k, CASE, f, (-inner, inner), (.646, .690), (.574, .594), .006, .3)
    block(k, CASE, f, (-inner, inner), (.646, .712), (.288, .388), .004, .3)
    # Upper doors and a sloping music desk.
    for a, b in ((-inner + .03, -.36), (-.32, .32), (.36, inner - .03)):
        k.panel(low, a, b, .90, 1.19, flat)
    desk = Frame(f.at(0, .915, .322), f.u, f.n + UP * .16, (UP - f.n * .16).normalized())
    block(k, CASE, desk, (-.31, .31), (0, .225), (.006, .020), .005, .2)
    block(k, CASE, f, (-.33, .33), (.900, .916), (.288, .372), .005, .2)
    block(k, CASE, f, (-.33, .33), (.914, .927), (.364, .372), .002, .2)
    block(k, CARD, desk, (-.209, .209), (.007, .320), (.0204, .0220), 0)
    paper(desk, "music", -.21, .21, .006, .321, .0226)
    # Top with a moulded edge.
    block(k, CASE, f, (-w - .022, w + .022), (1.236, 1.262), (0, .372), .010, .3)
    block(k, CASE, f, (-w - .010, w + .010), (1.216, 1.238), (0, .358), .008, .3)
    with k.moving("PianoKeys", f.at(0, .668, .390)):
        pitch = 1.222 / 52
        for i in range(52):
            u = -.611 + pitch * (i + .5)
            block(k, "RoomV_China", f, (u - pitch / 2 + .0006, u + pitch / 2 - .0006), (.668, .690), (.392, .568), .0016, .06)
            # 88 keys start on A, so black keys follow A, C, D, F and G.
            if i < 51 and i % 7 in (0, 2, 3, 5, 6):
                c = u + pitch / 2
                k._loft(INK, [[f.at(c + a, v, d) for a, v in ((-.0062, .688), (.0062, .688), (.0050, h), (-.0050, h))]
                              for d, h in ((.392, .7005), (.440, .7005), (.474, .7005), (.486, .692))], True, False)
    hinge = f.at(0, .714, .386)
    with k.moving("PianoLid", hinge):
        # Open, leaning back on the upper door. Turning it 98 degrees about +X shuts it.
        t = math.radians(8)
        q = Frame(hinge, f.u, f.n * math.cos(t) + UP * math.sin(t), UP * math.cos(t) - f.n * math.sin(t))
        block(k, CASE, q, (-.614, .614), (.004, .178), (-.012, .002), .004, .2)
        block(k, CASE, q, (-.614, .614), (.166, .184), (-.012, .020), .005, .2)
        k.tube(BRASS, [q.at(-.60 + .2 * i, 0, -.004) for i in range(7)], .0045, 8)
        for s in (-1, 1):
            k.ball(BRASS, q.at(s * .30, .150, .008), .008, 10)
    # Revolving stool.
    x, z = PIANO_X, FWD + .055 + .84
    g = spot(x, 0, z)
    turned_seat(CASE, [[g.at(r * math.cos(a), h, r * math.sin(a)) for a in [i * math.tau / 32 for i in range(32)]]
                       for r, h in ((.030, .44), (.135, .446), (.160, .458), (.165, .474), (.158, .486), (.140, .490), (.060, .484), (.004, .483))], g)
    k.lathe(BRASS, (x, .30, z), [(.014, 0), (.014, .142)], 12)
    k.lathe(CASE, (x, .10, z), [(.020, 0), (.034, .010), (.038, .05), (.026, .09), (.036, .14), (.040, .18), (.028, .205), (.022, .215)], 20)
    for i in range(3):
        a = math.pi / 2 + i * math.tau / 3
        d = V(math.cos(a), 0, math.sin(a))
        k.tube(CASE, [V(x, 0, z) + d * r + UP * h for r, h in smooth([(.02, .20), (.08, .185), (.135, .09), (.175, .018)], 4)], .014, 8)
    boxes.append(((PIANO_X, .64, FWD + .33), (1.54, 1.28, .67)))
    boxes.append(((x, .25, z), (.34, .50, .34)))


def clock():
    """Plain round wall clock over the piano. The scene adds the moving hands."""
    f, u, v = Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1)), PIANO_X, CLOCK_V
    k.lathe(TEAK, f.at(u, v, 0), [(.176, 0), (.180, .012), (.178, .040), (.166, .058), (.150, .062), (.142, .058), (.140, .042)], 48, f.n)
    k.lathe(BRASS, f.at(u, v, .040), [(.146, 0), (.148, .020), (.142, .026), (.132, .022), (.130, .003)], 48, f.n)
    k.lathe("RoomV_Dial", f.at(u, v, .046), [(.134, 0), (.134, .002), (.07, .0024), (.001, .0025)], 48, f.n)
    for i in range(60):
        a = i * math.tau / 60
        d = f.u * math.sin(a) + UP * math.cos(a)
        r, w = (.118, .0006) if i % 5 else (.1145, .0016)
        k.sweep(INK, [f.at(u, v, .0482) + d * r, f.at(u, v, .0482) + d * .124], [(-w, 0), (-w, .0006), (w, .0006), (w, 0)], f.n)
    for i, name in enumerate(("XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI")):
        a = i * math.tau / 12
        d, r = f.u * math.sin(a) + UP * math.cos(a), f.u * math.cos(a) - UP * math.sin(a)
        k.letters(INK, name, f.at(u, v, .0486) + d * .099, r, d, .022, .0004)


def furnish():
    for x in GIRDERS:
        for z in (-1.9, 1.9):
            settee(x, z)
            for dz in (-.9, .9):
                column(k, x, z + dz, 0, CEIL - GIRDER + .002, .046, PAINT, "plain")
    fwd = Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1))
    aft = Frame((0, 0, AFT), (-1, 0, 0), (0, 0, -1))
    inner = Frame((IN, 0, 0), (0, 0, -1), (1, 0, 0))
    wall_settee(fwd, -2.05, 2.5, 4)
    wall_settee(fwd, 3.05, 2.7, 4)
    wall_settee(aft, 2.1, 2.5, 4)
    wall_settee(aft, -1.15, 2.7, 4)
    for s in (-1, 1):
        wall_settee(inner, s * 1.95, 2.8, 4)
    (f1, _), (f2, _) = side_frames()
    wall_settee(f1, 3.05, 4.1, 6)
    wall_settee(f2, 1.80, 2.8, 4)
    table_group(-2.98, -1.9, "draughts")
    table_group(-2.98, 1.9, "news", -1)
    table_group(.52, -1.9, "books")
    table_group(.52, 1.9, "dominoes")
    table_group(2.61, -1.9, None)
    piano()
    clock()


def lamps():
    return [globe_lamp(k, (x, CEIL - .002, PITCH * i), .078, .10) for i in (-5.5, -1.5, 1.5, 5.5)
            for x in (-3.85, -.15, (GIRDERS[1] + side_x(PITCH * i)) / 2 + .15)]


def blockers():
    """Keep live sunlight to the ports. The ship's side has its own, from port_blocker."""
    m = "Blocker"
    k.box(m, (0, CEIL + .12, 0), (12.6, .08, 11.8), 0, layer=k.plain)
    k.box(m, (0, 1.3, AFT + .14), (12.6, 3.0, .08), 0, layer=k.plain)
    k.box(m, (0, 1.3, FWD - .14), (12.6, 3.0, .08), 0, layer=k.plain)
    k.box(m, (IN - .14, 1.3, 0), (.08, 3.0, 11.6), 0, layer=k.plain)


def colliders():
    t = .3
    room = [((-.125, -.1, 0), (11.95, .2, 11.6)), ((0, CEIL + .1, 0), (12.4, .2, 11.6)), ((IN - t / 2, 1.25, 0), (t, 2.5, 11.6)),
            ((0, 1.25, FWD - t / 2), (12.4, 2.5, t)), ((0, 1.25, AFT + t / 2), (12.4, 2.5, t))]
    sides = [[f.at(u, v, d) for u in (-.1, length + .1) for v in (0, CEIL) for d in (0, -.25)] for f, length in side_frames()]
    num = lambda ps: ", ".join(f"{round(c, 4) + 0:g}" for p in ps for c in p)
    print("[colliders] boxes = PackedVector3Array(" + num([p for b in room + boxes for p in b]) + ")")
    print("[colliders] hulls = Array[PackedVector3Array]([" + ", ".join(f"PackedVector3Array({num(h)})" for h in sides + hulls) + "])")


def despeckle():
    """Take out the single bright texels and vertices that path noise leaves. They
    showed as pale specks on the dark dado. Runs before split_moving exports again."""
    path = os.path.join(ROOT, "textures", NAME + "_light.png")
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    w, h = image.size
    px = np.empty(w * h * 4, np.float32)
    image.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    changed = 0
    for _ in range(2):
        near = np.stack([np.roll(px[..., :3], (i, j), (0, 1)) for i in (-1, 0, 1) for j in (-1, 0, 1) if i or j])
        limit = np.sort(near, 0)[-3] * 1.04 + .004
        changed += int((px[..., :3] > limit).any(2).sum())
        px[..., :3] = np.minimum(px[..., :3], limit)
    image.pixels.foreach_set(px.ravel())
    image.filepath_raw, image.file_format = path, "PNG"
    image.save()

    mesh = bpy.data.objects["Detail"].data
    colour = mesh.color_attributes["Col"].data
    values, ends = np.empty(len(mesh.vertices) * 4, np.float32), np.empty(len(mesh.edges) * 2, np.int64)
    colour.foreach_get("color", values)
    mesh.edges.foreach_get("vertices", ends)
    values, (a, b) = values.reshape(-1, 4), ends.reshape(-1, 2).T
    for _ in range(2):
        top = np.zeros_like(values)
        np.maximum.at(top, a, values[b])
        np.maximum.at(top, b, values[a])
        limit = top * 1.12 + .02
        changed += int((values > limit)[:, :3].any(1).sum())
        values[:, :3] = np.minimum(values, limit)[:, :3]
    colour.foreach_set("color", values.ravel())
    print(f"[general_room] despeckled {changed} texels and vertices")


def main():
    papers()
    if "--papers" in sys.argv:
        return
    rng.seed(1912)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    shell()
    ceiling()
    furnish()
    globes = lamps()
    blockers()
    colliders()
    print("[lamps]", [tuple(round(c, 3) for c in p) for p in globes])
    reflect = {**REFLECT, "Room_PianoCase": .06, "Room_Paper": .6, "Room_China": .8, "Room_Dial": .8, "Room_PatternTile": .28}
    finish(k, NAME, {PANE: 170}, ([(p, 28, .03) for p in globes], {GLOBE: 0}), reflect, samples=768, detail_samples=384, scale=(.95, .9))
    despeckle()
    split_moving(k, NAME)


main()
