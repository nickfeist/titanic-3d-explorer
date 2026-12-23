"""Shared fittings for the period rooms: doors, portholes, beams, berths and lamps.

Every part takes a Kit, a position and its materials. Wall parts are placed on
a Frame: u runs along the wall, v up and d out into the room. For anything that
stands on the floor, spot() makes a frame that faces a given way. Materials are
named "Room_X". Each part picks the lightmapped or the vertex-lit form itself.

    k = Kit()
    wall = Frame((0, 0, -3), (1, 0, 0), (0, 0, 1))       # forward wall, facing aft
    boarding(k, wall, -2, 2, 0, 2.2, holes=[port_hole(.9, 1.45)])
    porthole(k, wall, .9, 1.45, plate="Room_PinePaint")
    door(k, wall, -.8, mat="Room_PinePaint")
    lamps = [(globe_lamp(k, (0, 2.2, 0)), 40, .03)]
    finish(k, "my_room", {PANE: 4}, (lamps, {GLOBE: 0}), REFLECT)

{GLOBE: 0} makes the lamp glass clear in the bake. Without it, a lamp at the
centre of its globe lights nothing. Keep the lamp radius under half the
globe's, clear of the metal, or the bake is speckled.

Sizes are estimates from photographs and usual practice of the time, unless a
part says otherwise. tests/fixtures/f02_check_parts.py measures every part.
"""
import math
import os

import bpy
from mathutils import Matrix

import interior_light
from interior_kit import UP, Frame, Kit, V

BRASS, IRON, SILVER = "RoomV_Brass", "RoomV_Iron", "RoomV_Silver"
PORCELAIN, LINEN = "RoomV_Porcelain", "RoomV_Linen"
GLOBE, PANE = "Lamp_Globe", "WindowGlass"

# Diffuse reflectance of the 2C finishes, and those they are used with, for finish().
REFLECT = {"Room_Sycamore": .50, "Room_Mahogany": .07, "Room_Tapestry": .09, "Room_Wilton": .08, "Room_Silk": .44,
           "Room_Enamel": .80, "Room_Porcelain": .85, "Room_CabinCarpet": .07, "Room_Floral": .62,
           "Room_PinePaint": .77, "Room_Dado": .05, "Room_Teak": .16, "Room_PatternTile": .20,
           "Room_CabinPaint": .70, "Room_SalmonLino": .27, "Room_Blanket": .56,
           "Room_BoilerPlate": .07, "Room_Lagging": .48, "Room_ChequerPlate": .06, "Room_Coal": .04, "Room_Ash": .21,
           "Room_RedLead": .12, "Room_GaugeGlass": .60,
           "Room_White": .78, "Room_Oak": .18, "Room_Iron": .05, "Room_Brass": .5, "Room_Silver": .7, "Room_Linen": .8,
           "Room_Ink": .02, "Room_DarkGlass": .02, "Room_Velvet": .08, "Blocker": .05}


# --- Placing --------------------------------------------------------------------------

def lit(mat):
    """The vertex-lit form of a finish, for mouldings and furniture."""
    return mat.replace("Room_", "RoomV_")


def flat(mat):
    """The lightmapped form of a finish, for large plain surfaces."""
    return mat.replace("RoomV_", "Room_")


def spot(x, y, z, yaw=0):
    """Frame for a free-standing part. Its front (d) faces yaw degrees: 0 is -Z, 90 is -X."""
    a = math.radians(yaw)
    n = V(-math.sin(a), 0, -math.cos(a))
    return Frame((x, y, z), UP.cross(n), n)


def hand(f):
    """-1 for a mirrored frame. Multiplies the first axis of a sweep's profile."""
    return 1 if f.u.cross(f.v).dot(f.n) > 0 else -1


def block(k, mat, f, u, v, d, bevel=.006, step=.5, layer=None):
    """Chamfered box from three (low, high) pairs in frame axes. Works on angled walls."""
    k.box(mat, f.at(sum(u) / 2, sum(v) / 2, sum(d) / 2), (u[1] - u[0], v[1] - v[0], d[1] - d[0]), bevel,
          Matrix((f.u, f.v, f.n)).transposed(), step, layer)


def strip(k, mat, f, pts, w, t, d=0.0, closed=False, step=.45):
    """Flat bar, w wide and t proud, along (u, v) points."""
    k.sweep(mat, [f.at(u, v, d) for u, v in pts], [(-w / 2, 0), (-w / 2, t), (w / 2, t), (w / 2, 0)], f.n, closed, step)


def board(k, mat, f, outline, d0, d1):
    """Flat board cut to any (u, v) outline. The grain runs up."""
    m = len(outline)
    verts = [f.at(u, v, d) for d in (d0, d1) for u, v in outline]
    faces = [tuple(range(m - 1, -1, -1)), tuple(range(m, 2 * m))]
    faces += [(i, (i + 1) % m, m + (i + 1) % m, m + i) for i in range(m)]
    ju, jv = k.rng.random(), k.rng.random()
    planar = [(v / 2.3 + ju, u / 1.16 + jv) for u, v in outline]
    edge = lambda i, d: (planar[i][0], planar[i][1] + d / 1.16)
    uvs = [[planar[i] for i in range(m - 1, -1, -1)], planar]
    uvs += [[edge(i, 0), edge((i + 1) % m, 0), edge((i + 1) % m, d1 - d0), edge(i, d1 - d0)] for i in range(m)]
    k._solid(k.detail, mat, verts, faces, uvs)


def cushion(k, mat, f, u, v, d, puff=.5, wrinkle=.0, n=12):
    """Soft block for mattresses, pillows and blankets, from (low, high) pairs.
    puff: 0 keeps the ends square, 1 draws them in like a pillow."""
    cu, cv, cd = sum(u) / 2, sum(v) / 2, sum(d) / 2
    hu, hv, hd = (u[1] - u[0]) / 2, (v[1] - v[0]) / 2, (d[1] - d[0]) / 2
    sq = lambda x, p: math.copysign(abs(x) ** p, x)
    rings, sides = [], 20
    for i in range(n + 1):
        s = -math.cos(math.pi * i / n)
        s = sq(s, .8)
        thick = max(.12, (1 - abs(s) ** (6 - 3 * puff)) ** .5)
        wide = 1 - (1 - thick) * (.10 + .15 * puff)
        row = []
        for j in range(sides):
            a = math.tau * (j + .5) / sides
            w = wrinkle * (k.rng.random() - .5) if math.sin(a) > .3 else 0
            row.append(f.at(cu + s * hu, cv + sq(math.sin(a), .55) * hv * thick + w, cd + sq(math.cos(a), .45) * hd * wide))
        rings.append(row)
    k._loft(mat, rings, True, False, soft=True)


def split_moving(k, name):
    """Give each Kit.moving() part its own node, and write the GLB again.

    Call straight after interior_light.finish(k, name, ...). Each node sits at
    its pivot with the room's axes, and keeps the light it was baked with."""
    detail = bpy.data.objects["Detail"]
    base, start = 0, {}
    for mat, part in sorted(k.detail.items()):
        start[mat] = base
        base += len(part[0])
    assert base == len(detail.data.vertices), "The detail mesh changed after it was built"
    owner = [None] * base
    for part, (_, spans) in k.moving_parts.items():
        assert spans, f"{part} is empty"
        for mat, a, b in spans:
            owner[start[mat] + a:start[mat] + b] = [part] * (b - a)

    def cut(obj, keep):
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[v for v, who in zip(bm.verts, owner) if who != keep], context="VERTS")
        bm.to_mesh(obj.data)
        bm.free()

    for part, (pivot, _) in k.moving_parts.items():
        obj = bpy.data.objects.new(part, detail.data.copy())
        bpy.context.collection.objects.link(obj)
        cut(obj, part)
        p = V(pivot[0], -pivot[2], pivot[1])
        obj.data.transform(Matrix.Translation(-p))
        obj.location = p
    cut(detail, None)
    bpy.context.view_layer.update()
    # The same settings as finish().
    path = os.path.join(interior_light.ROOT, "models", "interiors", name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
                              export_materials="EXPORT", export_vertex_color="ACTIVE",
                              export_active_vertex_color_when_no_material=True)
    print(f"[interior_parts] {name}: moving parts {', '.join(k.moving_parts)}")


# --- Walls and floors -----------------------------------------------------------------

def floor(k, mat, outline, y=0.0, grain=(1, 0, 0)):
    """Level floor from (x, z) points. Patterns line up between separate pieces."""
    k.poly(flat(mat), [V(x, y, z) for x, z in outline], UP, grain=grain, jitter=False)


def sheet(k, mat, f, u0, u1, v0, v1, holes=(), d=0.0, layer=None, dip=None, lines=()):
    """Wall with rectangular (u0, u1, v0, v1) holes, as one lightmap island.
    dip(u) recesses it, and lines adds upright cuts for that."""
    inside = lambda x, lo, hi: lo + 1e-5 < x < hi - 1e-5
    us = [u0, u1, *lines, *(h[i] for h in holes for i in (0, 1))]
    vs = [v0, v1, *(h[i] for h in holes for i in (2, 3))]
    tidy = lambda xs, lo, hi: sorted({round(x, 5) for x in xs if lo - 1e-6 <= x <= hi + 1e-6})
    us, vs = tidy(us, u0, u1), tidy(vs, v0, v1)
    ju, jv = k.rng.random(), k.rng.random()
    verts = [f.at(u, v, d - (dip(u) if dip else 0)) for u in us for v in vs]
    uv = [(v / 2.3 + ju, u / 1.16 + jv) for u in us for v in vs]
    faces, m = [], len(vs)
    for i in range(len(us) - 1):
        for j in range(m - 1):
            cu, cv = (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2
            if any(inside(cu, *h[:2]) and inside(cv, *h[2:]) for h in holes):
                continue
            q = (i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1)
            faces.append(q if hand(f) > 0 else q[::-1])
    k._store(k.shell if layer is None else layer, mat if layer is not None else flat(mat), verts, faces, [[uv[i] for i in q] for q in faces])


def port_hole(u, v, half=.29):
    """The square that boarding or a sheet leaves out for a porthole with a plate."""
    return (u - half, u + half, v - half, v + half)


def port_plate(k, mat, f, u, v, r, half=.29, d=0.0, layer=None, n=32):
    """Square plate with a round hole."""
    ring = [(math.cos(i * math.tau / n), math.sin(i * math.tau / n)) for i in range(n)]
    pts = [(u + r * c, v + r * s) for c, s in ring] + [(u + half * c / max(abs(c), abs(s)), v + half * s / max(abs(c), abs(s))) for c, s in ring]
    faces = [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    if hand(f) < 0:
        faces = [q[::-1] for q in faces]
    uv = [(b / 2.3, a / 1.16) for a, b in pts]
    k._store(k.shell if layer is None else layer, mat if layer is not None else flat(mat), [f.at(a, b, d) for a, b in pts], faces, [[uv[i] for i in q] for q in faces])


def wall_with_ports(k, f, u0, u1, v0, v1, ports, r=.16, mat="Room_Enamel", half=.29, d=0.0):
    """Plain wall with a round opening at each (u, v)."""
    sheet(k, mat, f, u0, u1, v0, v1, [port_hole(u, v, half) for u, v in ports], d)
    for u, v in ports:
        port_plate(k, mat, f, u, v, r, half, d)


def port_blocker(k, f, u0, u1, v0, v1, ports, r=.17, d=-.032, half=.29):
    """Shadow-only wall close behind the lining. It lets live sun in at the ports
    alone. Further out, slanting sun would miss the port and strike the lining."""
    back = Frame(f.at(0, 0, 0), -f.u, -f.n)
    for g, s, depth in ((f, 1, d), (back, -1, -d + .02)):
        spots = [(u * s, v) for u, v in ports]
        sheet(k, "Blocker", g, *sorted((u0 * s, u1 * s)), v0, v1, [port_hole(u, v, half) for u, v in spots], depth, k.plain)
        for u, v in spots:
            port_plate(k, "Blocker", g, u, v, r, half, depth, k.plain)


def boarding(k, f, u0, u1, v0, v1, mat="Room_PinePaint", width=.105, holes=(), d=0.0, groove=.009, depth=.007):
    """Vertical boards with V joints. `width` is adjusted to fit whole boards.
    holes are (u0, u1, v0, v1) openings for doors, port_hole() and windows."""
    n = max(1, round((u1 - u0) / width))
    w = (u1 - u0) / n
    seams = [u0 + w * i for i in range(1, n)]

    def dip(u):
        if n < 2:
            return 0
        near = min(max(round((u - u0) / w), 1), n - 1)
        return depth * max(0, 1 - abs(u - u0 - w * near) / (groove / 2))

    sheet(k, mat, f, u0, u1, v0, v1, holes, d, None, dip, [s + e for s in seams for e in (-groove / 2, 0, groove / 2)])
    # The joint itself carries vertex light, which a lightmap is too coarse for.
    for s in seams:
        runs = [(v0, v1)]
        for a, b, lo, hi in holes:
            if a - groove < s < b + groove:
                # Stop short, where the opening's own frame covers the wall. The ends would bake black.
                runs = [p for x, y in runs for p in ((x, min(y, lo - .024)), (max(x, hi + .024), y)) if p[1] - p[0] > .1]
        for lo, hi in runs:
            # Short end pieces keep the dark of a buried end from spreading along the joint.
            m = max(1, math.ceil((hi - lo - .08) / .45))
            cuts = [lo] + [lo + .04 + (hi - lo - .08) * j / m for j in range(m + 1)] + [hi]
            m += 2
            verts = [f.at(s + a, v, d - b) for v in cuts for a, b in ((-groove / 2, -.0004), (0, depth * .8), (groove / 2, -.0004))]
            faces = [q if hand(f) > 0 else q[::-1] for j in range(m) for c in (0, 1)
                     for q in [(j * 3 + c, j * 3 + c + 1, j * 3 + c + 4, j * 3 + c + 3)]]
            k._store(k.detail, lit(mat), verts, faces, [[(0, 0)] * 4] * len(faces))


def dado(k, f, u0, u1, y, n, h=.86, mat="Room_Mahogany", wall=False):
    """n low raised panels under a chair rail. wall=True also draws the wall behind
    them, for a dado that differs from the wall above it."""
    d_mat = lit(mat)
    if wall:
        k.rect(flat(mat), f, u0, u1, y, y + h)
    k.run(d_mat, f, u0, u1, y, Kit.SKIRTING)
    k.run(d_mat, f, u0, u1, y + h, [(0, 0), (0, .02), (.02, .04), (.035, .055), (.05, .055), (.06, .035), (.07, 0)])
    w = (u1 - u0) / n
    for i in range(n):
        k.panel(f, u0 + w * i + .07, u0 + w * (i + 1) - .07, y + .24, y + h - .07, flat(mat))


def panelling(k, f, u0, u1, v0, v1, n, mat="Room_Enamel", rows=(1,), gap=.055, wall=True, top=None):
    """Raised panels in n columns. rows gives their relative heights from the bottom.
    wall=False adds the panels to a wall that is already there."""
    if wall:
        k.rect(flat(mat), f, u0, u1, v0, v1)
    w, total, v = (u1 - u0) / n, sum(rows), v0
    for r, share in enumerate(rows):
        h = (v1 - v0) * share / total
        for i in range(n):
            k.panel(f, u0 + w * i + gap, u0 + w * (i + 1) - gap, v + gap, v + h - gap, flat(mat), top=top if r == len(rows) - 1 else None)
        v += h


def pilaster(k, f, u, v0, v1, w=.22, d=.05, mat="Room_Mahogany"):
    """Flat fluted pier with a carved drop."""
    mat = lit(mat)
    c = f.at(u, (v0 + v1) / 2, d / 2)
    size = V(0, v1 - v0, 0) + V(abs(f.u.x), 0, abs(f.u.z)) * w + V(abs(f.n.x), 0, abs(f.n.z)) * d
    k.box(mat, c, size, .006, step=.4)
    for i in range(3):
        q = f.at(u + (i - 1) * w * .24, 0, d)
        k.sweep(mat, [q + UP * (v0 + .32), q + UP * (v1 - .32)],
                [(-w * .085, 0), (-w * .06, .008), (w * .06, .008), (w * .085, 0)], f.n, step=.4)
    for v, hh, e in ((v0 + .13, .26, .025), (v1 - .1, .05, .03), (v1 - .035, .07, .05)):
        k.box(mat, f.at(u, v, (d + e) / 2), V(0, hh, 0) + V(abs(f.u.x), 0, abs(f.u.z)) * (w + 2 * e) + V(abs(f.n.x), 0, abs(f.n.z)) * (d + e), .01)
    # Carved drop below the capital.
    for j in range(7):
        k.ball(mat, f.at(u, v1 - .2 - j * .055, d + .004), .034 - .0032 * j, 7, tuple(.5 if abs(c) > .5 else 1.1 for c in f.n))


# --- Doors and windows ----------------------------------------------------------------

def door(k, f, u, v=0.0, w=.76, h=1.98, mat="Room_Enamel", frame=None, metal=BRASS, sign=None, hinge=-1, rows=((.07, .40), (.50, .93)), cols=2):
    """Closed panelled door against a wall, centred on u, in a moulded frame.

    rows: (low, high) of each row of panels, as fractions of h. hinge: -1 hangs
    it on the low-u side. sign: optional text for a plate over the frame. A door
    the visitor can use gets its plaque from door_portal.gd instead."""
    case, s = lit(frame or mat), -hand(f)
    face = .020
    k.sweep(case, [f.at(u - w / 2, v + .001), f.at(u - w / 2, v + h), f.at(u + w / 2, v + h), f.at(u + w / 2, v + .001)],
            [(a * s, b) for a, b in [(-.010, 0), (-.010, .042), (.010, .054), (.052, .050), (.074, .030), (.090, .026), (.090, 0)]], f.n, step=.4)
    k.rect(flat(mat), f, u - w / 2, u + w / 2, v, v + h, face)
    block(k, case, f, (u - w / 2 - .02, u + w / 2 + .02), (v, v + .022), (.0, .075), .006)
    stile, mid = .095, .05
    pw = (w - 2 * stile - (cols - 1) * 2 * mid) / cols
    for lo, hi in rows:
        for i in range(cols):
            a = u - w / 2 + stile + i * (pw + 2 * mid)
            k.panel(f, a, a + pw, v + h * lo, v + h * hi, flat(mat), face)
    # Knob on a long plate with a keyhole, on the side away from the hinges.
    hx, hy = u - hinge * (w / 2 - .048), v + min(1.02, h * .5)
    block(k, metal, f, (hx - .022, hx + .022), (hy - .12, hy + .065), (face, face + .005), .002)
    k.lathe(metal, f.at(hx, hy, face + .004), [(.017, 0), (.015, .006), (.009, .010), (.009, .030), (.017, .036), (.0255, .046), (.0265, .056), (.020, .066), (.004, .070)], 20, f.n)
    k.lathe("RoomV_Ink", f.at(hx, hy - .07, face + .004), [(.0055, 0), (.0055, .0016)], 10, f.n)
    block(k, "RoomV_Ink", f, (hx - .002, hx + .002), (hy - .089, hy - .071), (face + .004, face + .0056), .0004)
    for q in (.12, .52, .90):
        x = u + hinge * (w / 2 - .012)
        for j in (-1, 0, 1):
            k.lathe(metal, f.at(x, v + h * q + j * .034 - .0155, .056), [(.0085, 0), (.0085, .031)], 10)
        block(k, metal, f, tuple(sorted((x, x - hinge * .030))), (v + h * q - .05, v + h * q + .05), (face, face + .004), .001)
    if sign:
        size = .044
        half = max(.12, len(sign) * size * .36 + .03)
        y = v + h + .155
        block(k, metal, f, (u - half, u + half), (y - .042, y + .042), (0, .008), .003)
        k.letters("RoomV_Ink", sign, f.at(u, y, .0085), f.u * hand(f), UP, size, .0006)
        for e in (-1, 1):
            k.lathe(metal, f.at(u + e * (half - .014), y, .008), [(.005, 0), (.003, .003)], 8, f.n)


def window(k, f, u, y0, y1, w, mat="Room_Mahogany", metal=BRASS, arched=True):
    """Clear light in a moulded frame, for the opening wall_with_windows leaves.
    arched: a round head with leaded panes. Otherwise a square head with a transom."""
    wood, d_wood = flat(mat), lit(mat)
    h = w / 2
    spring = y1 - h if arched else y1 - (y1 - y0) * .27
    outline = [(u - h, y0), (u + h, y0)]
    outline += [(u + h * math.cos(a), spring + h * math.sin(a)) for a in [i * math.pi / 20 for i in range(21)]] if arched else [(u + h, y1), (u - h, y1)]
    big = [(-.035, 0), (-.035, .05), (-.012, .06), (0, .045), (.03, .045), (.05, .03), (.062, 0)]
    k.sweep(d_wood, [f.at(a, b) for a, b in outline], big, f.n, True, None if arched else .4)
    # Reveal through the wall.
    for i in range(len(outline)):
        a, b = outline[i], outline[(i + 1) % len(outline)]
        mid = V(f.at(u, (y0 + y1) / 2, -.075))
        q = [f.at(*a), f.at(*b), f.at(*b, -.15), f.at(*a, -.15)]
        nn = (q[1] - q[0]).cross(q[3] - q[0])
        if nn.length > 1e-9:
            k.poly(wood, q, nn if nn.dot(mid - q[0]) > 0 else -nn, grain=f.n)
    k.poly(PANE, [f.at(a, b, -.11) for a, b in outline], f.n, layer=k.plain)
    bar = [(-.013, -.012), (.013, -.012), (.013, .012), (-.013, .012)]
    lead = [(-.004, -.005), (.004, -.005), (.004, .005), (-.004, .005)]
    k.sweep(d_wood, [f.at(u, y0, -.1), f.at(u, spring, -.1)], bar, f.n, step=.4)
    k.sweep(d_wood, [f.at(u - h, spring, -.1), f.at(u + h, spring, -.1)], bar, f.n)
    if arched:
        for r in (.35, .68):
            k.sweep(metal, [f.at(u + h * r * math.cos(a), spring + h * r * math.sin(a), -.1) for a in [i * math.pi / 16 for i in range(17)]], lead, f.n)
        for a in [i * math.pi / 6 for i in range(1, 6)]:
            k.sweep(metal, [f.at(u + h * .35 * math.cos(a), spring + h * .35 * math.sin(a), -.1), f.at(u + h * math.cos(a), spring + h * math.sin(a), -.1)], lead, f.n)
    else:
        for t in (-.5, 0, .5):
            k.sweep(d_wood, [f.at(u + t * w * .5, spring, -.1), f.at(u + t * w * .5, y1, -.1)], [(a * .7, b * .8) for a, b in bar], f.n)
    k.box(d_wood, f.at(u, y0 - .02, .05), V(.06, .05, .06) + V(abs(f.u.x), 0, abs(f.u.z)) * (w + .12) + V(abs(f.n.x), 0, abs(f.n.z)) * .09, .015)


def wall_with_windows(k, f, length, y0, y1, centres, sill, head, w, mat="Room_Mahogany", arched=True):
    """Flat wall from u = 0 to length, split round the openings for window()."""
    wood = flat(mat)
    h = w / 2
    spring = head - h
    cuts, prev = [], 0
    for u in centres:
        cuts.append((prev, u - h))
        k.rect(wood, f, u - h, u + h, y0, sill)
        if arched:
            arc = [(u + h * math.cos(a), spring + h * math.sin(a)) for a in [i * math.pi / 20 for i in range(21)]]
            for i in range(20):
                k.poly(wood, [f.at(*arc[i]), f.at(*arc[i + 1]), f.at(arc[i + 1][0], y1), f.at(arc[i][0], y1)], f.n)
        else:
            k.rect(wood, f, u - h, u + h, head, y1)
        prev = u + h
    cuts.append((prev, length))
    for a, b in cuts:
        k.rect(wood, f, a, b, y0, y1)


def porthole(k, f, u, v, r=.15, depth=.20, plate=None, lining="Room_Enamel", metal=BRASS, cover="RoomV_Iron", deadlight="open", half=.29):
    """Hinged brass side light, with a sleeve to the hull and an iron deadlight.

    r: clear glass radius. The wall opening is r + 0.01, from wall_with_ports, or
    from port_hole() with plate set to the wall's finish, which also adds a
    square moulding. deadlight: "open" (hooked up), "closed" or None."""
    hole = r + .01
    circle = lambda q, n=48, d=0.0: [f.at(u + q * math.cos(i * math.tau / n), v + q * math.sin(i * math.tau / n), d) for i in range(n)]
    s = hand(f)
    ring = lambda q, prof, n=48: k.sweep(metal, circle(q, n), [(a * s, b) for a, b in prof], f.n, True)
    if plate:
        port_plate(k, plate, f, u, v, hole, half)
        k.sweep(lit(plate), [f.at(u + a * half, v + b * half) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
                [(-.022, 0), (-.022, .010), (-.010, .018), (.014, .018), (.022, .008), (.022, 0)], f.n, True, .3)
    # Sleeve, facing its own axis.
    n = 32
    verts = [f.at(u + hole * math.cos(i * math.tau / n), v + hole * math.sin(i * math.tau / n), -depth * j) for j in (0, 1) for i in range(n)]
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    if s > 0:
        faces = [q[::-1] for q in faces]
    k._store(k.shell, flat(lining), verts, faces, [[(0, 0), (.02, 0), (.02, .1), (0, .1)]] * n)
    # Fixed flange with eight bolts, then the opening ring that holds the glass.
    ring(hole, [(-.004, -.012), (-.004, .010), (.004, .016), (.040, .016), (.048, .010), (.048, 0)])
    ring(r, [(-.012, .006), (-.012, .024), (-.004, .032), (.014, .032), (.022, .024), (.022, .010)])
    for i in range(8):
        a = (i + .5) * math.tau / 8
        k.lathe(metal, f.at(u + (hole + .036) * math.cos(a), v + (hole + .036) * math.sin(a), .013), [(.0075, 0), (.0075, .007), (.004, .009)], 6, f.n)
    k.poly(PANE, circle(r - .006, 32, .016), f.n, layer=k.plain)
    # Hinge at the left, two screw dogs at the right.
    k.lathe(metal, f.at(u - r - .034, v - .035, .026), [(.009, 0), (.009, .07)], 10)
    block(k, metal, f, (u - r - .040, u - r - .010), (v - .024, v + .024), (.014, .028), .003)
    for a in (-.62, .62):
        c, q = math.cos(a), math.sin(a)
        p = f.at(u + (r + .030) * c, v + (r + .030) * q)
        k.lathe(metal, p + f.n * .012, [(.010, 0), (.010, .020), (.0045, .022), (.0045, .046), (.011, .047), (.011, .056), (.004, .060)], 12, f.n)
        side = f.u * -q + f.v * c
        for e in (-1, 1):
            k.ball(metal, p + f.n * .063 + side * .015 * e, .0105, 8)
    if deadlight:
        # Dished iron cover, hinged above the ring.
        hinge = f.at(u, v + r + .066, .030)
        k.tube(metal, [hinge - f.u * .05, hinge + f.u * .05], .007, 8)
        if deadlight == "open":
            axis, drop = (f.n * math.cos(.16) - f.v * math.sin(.16)).normalized(), f.v * math.cos(.16) + f.n * math.sin(.16)
        else:
            axis, drop = f.n, -f.v
        rad = r + .020
        c = hinge + drop * (rad + .008) + axis * (.006 if deadlight == "open" else .004)
        k.lathe(cover, c, [(rad - .012, .000), (rad, .004), (rad, .012), (rad - .010, .016), (rad - .028, .013), (rad * .55, .020), (.03, .024), (.004, .024)], 40, axis)
        for t in (0, math.pi / 2):
            d = f.u * math.cos(t) + drop * math.sin(t)
            k.sweep(cover, [c + d * -(rad - .02) + axis * .012, c + axis * .024, c + d * (rad - .02) + axis * .012], [(-.007, -.004), (.007, -.004), (.005, .007), (-.005, .007)], axis)
        for e in (-1, 1):
            k.tube(cover, [hinge + f.u * .028 * e, hinge + f.u * .028 * e + drop * .030 + axis * .010], .006, 6)
        if deadlight == "open":
            tip = c + drop * (rad - .004)
            k.tube(metal, [tip + axis * .012, tip + drop * .026 + axis * .010, tip + drop * .036 - f.n * .02, V(tip + drop * .036 - f.n * ((tip + drop * .036 - f.o).dot(f.n) - .002))], .0035, 6)


# --- Structure ------------------------------------------------------------------------

def rivet(k, mat, p, n, r=.011):
    k.lathe(mat, p, [(r, 0), (r * .86, r * .42), (r * .4, r * .70)], 7, n)


def beam(k, a, b, depth=.16, width=.12, mat="Room_Enamel", style="riveted", pitch=.16):
    """Ceiling beam between two points on the ceiling, hanging down from them.

    riveted: rolled steel section with rivet heads under both flanges.
    boxed: timber casing with a bead along each lower edge."""
    mat, a, b, down = lit(mat), V(a), V(b), -UP
    run = (b - a).normalized()
    side = run.cross(down).normalized()
    w = width / 2
    if style == "boxed":
        half = [(w + .016, -.004), (w + .016, .018), (w + .004, .030), (w, .036), (w, depth - .040), (w - .006, depth - .034),
                (w + .002, depth - .026), (w + .004, depth - .014), (w - .004, depth - .004), (w - .014, depth)]
        k.sweep(mat, [a, b], half + [(-x, y) for x, y in reversed(half)], down, step=.4)
        return
    web, flange = .008, .012
    half = [(w, -.004), (w, flange), (web + .010, flange + .004), (web, flange + .016), (web, depth - flange - .016), (web + .008, depth - flange - .003),
            (w * .8, depth - flange), (w * .8, depth)]
    k.sweep(mat, [a, b], half + [(-x, y) for x, y in reversed(half)], down, step=.4)
    n = max(1, int((b - a).length / pitch))
    for i in range(n):
        p = a + run * ((b - a).length * (i + .5) / n)
        for s in (-1, 1):
            rivet(k, mat, p + side * s * w * .62 + down * (flange - .001), down)
            rivet(k, mat, p + side * s * w * .42 + down * (depth - .001), down)


def spiral(cu, cv, r, turns, start, sense, taper=.16, n=26):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        a = start + sense * turns * math.tau * t
        q = r * (1 - (1 - taper) * t)
        pts.append((cu + q * math.cos(a), cv + q * math.sin(a)))
    return pts


def column(k, x, z, y0, y1, r=.135, mat="Room_White", style="ionic", pedestal=0, pedestal_mat="Room_Mahogany"):
    """Round column from floor to ceiling.

    ionic: fluted, with scrolls. fluted: fluted, with a plain turned cap.
    plain: slim post with collars, for r of about 0.05. pedestal: height of a
    panelled square block that lifts the column."""
    mat = lit(mat)
    if pedestal:
        w, wood = r * 1.55, lit(pedestal_mat)
        k.box(wood, (x, y0 + pedestal / 2, z), (w * 2, pedestal - .004, w * 2), .006, step=.3)
        k.box(wood, (x, y0 + .062, z), (w * 2 + .05, .12, w * 2 + .05), .012)
        k.box(wood, (x, y0 + pedestal - .024, z), (w * 2 + .05, .044, w * 2 + .05), .012)
        for yaw in range(0, 360, 90):
            g = spot(x, y0, z, yaw)
            k.panel(Frame(g.at(0, 0, w), g.u, g.n), -w + .035, w - .035, .16, pedestal - .08, flat(pedestal_mat))
        y0 += pedestal
    h = y1 - y0
    if style == "plain":
        k.lathe(mat, (x, y0 + .002, z), [(r * 1.9, 0), (r * 1.9, .018), (r * 1.55, .030), (r * 1.35, .070), (r * 1.1, .084), (r, .10)]
                + [(r, .10 + (h - .22) * i / 5) for i in range(1, 6)]
                + [(r * 1.25, h - .105), (r * 1.25, h - .085), (r * 1.05, h - .075), (r * 1.5, h - .035), (r * 1.9, h - .024), (r * 1.9, h - .004)], 24)
        return
    # Set a hair off the floor and ceiling, or the touching edges bake black.
    k.box(mat, (x, y0 + .064, z), (r * 2.9, .12, r * 2.9), .012)
    shaft = [(r * 1.4, .12), (r * 1.42, .15), (r * 1.32, .185), (r * 1.16, .2), (r * 1.2, .225), (r * 1.08, .25), (r, .28)]
    shaft += [(r * (1 - .13 * i / 8), .3 + (h - .62) * i / 8, 1) for i in range(9)]
    shaft += [(r * .87, h - .3), (r * .95, h - .285), (r * .9, h - .27), (r * 1.05, h - .22), (r * 1.2, h - .17), (r * 1.1, h - .12)]
    k.lathe(mat, (x, y0, z), shaft, 48, flute=(24, .09))
    if style == "ionic":
        for sx in (-1, 1):
            for f in (-1, 1):
                pts = spiral(sx * r * 1.12, h - .175, .062, 1.7, math.pi / 2, sx, n=22)
                k.sweep(mat, [V(x + u, y0 + v, z + f * r * .98) for u, v in pts], [(-.009, -.02), (.009, -.02), (.009, .022), (-.009, .022)], (0, 0, f))
            k.lathe(mat, (x + sx * r * 1.12, y0 + h - .175, z - r * 1.0), [(.05, 0), (.036, r), (.05, r * 2)], 14, (0, 0, 1))
    k.box(mat, (x, y0 + h - .039, z), (r * 2.9, .07, r * 2.9), .014)
    k.box(mat, (x, y0 + h - .09, z), (r * 2.5, .05, r * 2.2), .012)


def pipe_run(k, path, r=.045, mat="Room_Lagging", metal=IRON, flanges=(), brackets=(), hang=(0, .18, 0), valves=(), bend=2.6):
    """Pipe through corner points, with rounded elbows.

    flanges, brackets and valves are distances in metres along the path. hang
    points from the pipe's centre to the surface that carries its brackets. A
    valve is a distance, or (distance, direction of its stem)."""
    path, line = [V(p) for p in path], []
    for i, p in enumerate(path):
        if 0 < i < len(path) - 1:
            back, on = (path[i - 1] - p), (path[i + 1] - p)
            cut = min(r * bend, back.length * .45, on.length * .45)
            a, b = p + back.normalized() * cut, p + on.normalized() * cut
            line += [(a * (1 - t) + p * t) * (1 - t) + (p * (1 - t) + b * t) * t for t in [j / 6 for j in range(7)]]
        else:
            line.append(p)
    fine = []
    for a, b in zip(line, line[1:]):
        m = max(1, math.ceil((b - a).length / .45))
        fine += [a.lerp(b, j / m) for j in range(m)]
    k.tube(lit(mat), fine + [line[-1]], r, 14)

    def place(s):
        for a, b in zip(line, line[1:]):
            if s <= (b - a).length + 1e-6:
                return a + (b - a).normalized() * s, (b - a).normalized()
            s -= (b - a).length
        return line[-1], (line[-1] - line[-2]).normalized()

    def flange(p, t):
        k.lathe(metal, p - t * .017, [(r * 1.02, -.012), (r * 1.18, 0), (r * 1.95, .001), (r * 1.95, .016), (r * 1.90, .017), (r * 1.95, .018), (r * 1.95, .033), (r * 1.18, .034), (r * 1.02, .046)], 20, t)
        x = t.cross(UP if abs(t.y) < .9 else V(1, 0, 0)).normalized()
        y = t.cross(x)
        for i in range(6):
            a = i * math.tau / 6
            q = p + (x * math.cos(a) + y * math.sin(a)) * r * 1.57
            k.lathe(metal, q - t * .026, [(r * .17, 0), (r * .17, .052)], 6, t)

    for s in flanges:
        flange(*place(s))
    for s in brackets:
        p, t = place(s)
        k.lathe(metal, p - t * .014, [(r * 1.0, 0), (r * 1.13, .001), (r * 1.13, .027), (r * 1.0, .028)], 18, t)
        up = V(hang)
        k.tube(metal, [p + up.normalized() * r * 1.05, p + up], .008, 8)
        k.lathe(metal, p + up, [(.030, 0), (.030, .006), (.010, .010)], 12, -up)
    for item in valves:
        s, stem = item if isinstance(item, (tuple, list)) else (item, UP)
        p, t = place(s)
        for e in (-1, 1):
            flange(p + t * e * r * 2.6, t)
        valve(k, p, stem, r, metal)


def valve(k, p, stem=UP, r=.045, metal=IRON, wheel="RoomV_RedLead"):
    """Globe valve body with a spoked hand wheel about 4r across, on a pipe of radius r."""
    p, n = V(p), V(stem).normalized()
    k.ball(metal, p, r * 1.75, 16)
    k.lathe(metal, p + n * r * 1.2, [(r * 1.05, 0), (r * 1.05, r * .6), (r * 1.4, r * .62), (r * 1.4, r * .95), (r * .75, r * 1.0), (r * .5, r * 1.9), (r * .34, r * 2.0), (r * .34, r * 2.3)], 18, n)
    k.lathe(BRASS, p + n * r * 3.4, [(r * .16, 0), (r * .16, r * 1.7)], 10, n)
    x = n.cross(V(0, 0, 1) if abs(n.z) < .9 else V(1, 0, 0)).normalized()
    y, c, big = n.cross(x), p + n * r * 4.7, r * 2.0
    k.tube(wheel, [c + (x * math.cos(a) + y * math.sin(a)) * big for a in [i * math.tau / 28 for i in range(28)]], r * .19, 8, True)
    k.lathe(wheel, c - n * r * .2, [(r * .36, 0), (r * .36, r * .4)], 12, n)
    for i in range(5):
        a = i * math.tau / 5
        d = x * math.cos(a) + y * math.sin(a)
        k.tube(wheel, [c + d * r * .25, c + d * big], r * .12, 6)


# --- Lamps ----------------------------------------------------------------------------

def globe_lamp(k, pos, r=.075, drop=.0, metal=BRASS, glass=GLOBE):
    """Opal globe under a ceiling rose, on a rod of length drop. pos is on the
    ceiling. Returns the centre of the globe, for the baked and live lamps."""
    p = V(pos)
    k.lathe(metal, p, [(.062, 0), (.064, .006), (.050, .014), (.030, .022), (.016, .030), (.012, .034)], 28, -UP)
    if drop:
        k.tube(metal, [p - UP * .03, p - UP * (.035 + drop)], .007, 10)
        k.ball(metal, p - UP * (.035 + drop * .5), .013, 10)
    q = p - UP * (.030 + drop)
    k.lathe(metal, q, [(.012, 0), (.034, .006), (r * .62, .022), (r * .66, .040), (r * .60, .042)], 28, -UP)
    c = q - UP * (.036 + r * .78)
    k.lathe(glass, c, [(r * math.sin(t), r * math.cos(t)) for t in [.62 + (math.pi - .66) * i / 12 for i in range(13)]], 28, layer=k.plain)
    return c


def bulkhead_lamp(k, f, u, v, metal=BRASS, glass=GLOBE, cage=True):
    """Oval wall lamp in a wire guard. Returns the point just in front of it."""
    k.lathe(metal, f.at(u, v, 0), [(.088, 0), (.092, .006), (.088, .018), (.070, .026), (.066, .034), (.058, .034)], 32, f.n)
    rows = [[f.at(u + .056 * math.sin(t) * math.cos(a), v + .056 * math.sin(t) * math.sin(a), .026 + .080 * math.cos(t)) for a in [i * math.tau / 24 for i in range(24)]]
            for t in [math.pi / 2 - (math.pi / 2 - .05) * i / 8 for i in range(9)]]
    k._loft(glass, rows, True, False, k.plain)
    if cage:
        for i in range(3):
            a = i * math.pi / 3 + math.pi / 2
            k.tube(metal, [f.at(u + .070 * math.cos(t) * math.cos(a), v + .070 * math.cos(t) * math.sin(a), .026 + .092 * math.sin(t)) for t in [j * math.pi / 14 for j in range(15)]], .0032, 6)
        k.tube(metal, [f.at(u + .058 * math.cos(a), v + .058 * math.sin(a), .078) for a in [i * math.tau / 28 for i in range(28)]], .0032, 6, True)
        k.ball(metal, f.at(u, v, .119), .007, 8)
    k.tube(metal, [f.at(u, v + .085, .010), f.at(u, v + .108, .010)], .010, 8)
    return f.at(u, v, .17)


# --- Berths, washbasins and soft furnishings ------------------------------------------

def berth_end_plain(k, e, w, h, mat):
    """Two square posts, two rails and upright boards. e: u runs out from the wall, d away from the berth."""
    mat, p = lit(mat), .048
    for a in (0, w - p):
        block(k, mat, e, (a, a + p), (.001, h), (-.024, .024), .005, .3)
    for v0, v1 in ((.16, .25), (h - .13, h - .05)):
        block(k, mat, e, (p - .006, w - p + .006), (v0, v1), (-.016, .016), .004, .3)
    n = max(3, round((w - 2 * p) / .11))
    for i in range(n):
        a = p + (w - 2 * p) * i / n
        block(k, mat, e, (a + .0015, a + (w - 2 * p) / n - .0015), (.24, h - .12), (-.009, .009), .003, .3)


def berth_end_shaped(k, e, w, h, mat):
    """Panelled board with a curved head between turned posts, as in Olympic's cabin E89."""
    wood, p = lit(mat), .030
    head = [(p + (w - 2 * p) * t, h - .20 + .13 * math.sin(math.pi * t) ** 1.5) for t in [i / 16 for i in range(17)]]
    board(k, wood, e, [(p, .14), (w - p, .14)] + head[::-1], -.012, .012)
    k.tube(wood, [e.at(a, b, 0) for a, b in head], .019, 10)
    k.box(wood, e.at(w / 2, .14, 0), V(abs(e.u.x), 0, abs(e.u.z)) * (w - 2 * p) + V(abs(e.n.x), 0, abs(e.n.z)) * .036 + UP * .05, .008, step=.3)
    for s in (-1, 1):
        g = Frame(e.at(0 if s > 0 else w, 0, .012 * s), e.u * s, e.n * s)
        for v0, v1 in ((.22, h * .46), (h * .50, h - .24)):
            k.panel(g, p + .06, w - p - .06, v0, v1, flat(mat))
    turned = [(.018, 0), (.024, .012), (.024, .03), (.015, .05), (.022, .09), (.028, .12), (.028, .20), (.021, .215), (.027, .235), (.021, .255), (.024, h * .30), (.024, h * .44),
              (.018, h * .46), (.029, h * .475), (.018, h * .49), (.023, h * .53), (.021, h - .20), (.028, h - .185), (.028, h - .10), (.017, h - .088), (.012, h - .075),
              (.025, h - .052), (.028, h - .034), (.021, h - .014), (.004, h)]
    for a in (p, w - p):
        k.lathe(wood, e.at(a, .001, 0), turned, 16)


def berth(k, f, u, v=0.0, length=1.90, width=.68, mat="Room_CabinPaint", end=berth_end_plain, height=1.72, tiers=(.34, 1.16),
          blanket="Room_Blanket", pillow_at=-1, gap=.030):
    """Berth against a wall, from u to u + length and out to `width`, with bedding.

    end(k, frame, width, height, mat) draws each end, so a room can supply its
    own. tiers: height of each bed board. The sleeping surface is 0.17 m higher.
    pillow_at: -1 puts the pillow at the low-u end. gap clears panel mouldings."""
    wood = lit(mat)
    g = Frame(f.at(u, v, gap), f.u, f.n)
    for a, s in ((.024, -1), (length - .024, 1)):
        end(k, Frame(g.at(a, 0, 0), g.n, g.u * s), width, height, mat)
    lo, hi = .040, length - .040
    for t in tiers:
        # Bed board, back rail and the lee board that keeps the sleeper in.
        block(k, wood, g, (lo, hi), (t, t + .024), (.020, width - .030), .004, .3)
        block(k, wood, g, (lo, hi), (t - .06, t + .20), (.004, .026), .005, .3)
        block(k, wood, g, (lo, hi), (t - .07, t + .115), (width - .040, width - .014), .007, .3)
        k.tube(wood, [g.at(lo + (hi - lo) * i / 6, t + .115, width - .027) for i in range(7)], .0155, 10)
        top = t + .155
        cushion(k, LINEN, g, (lo + .008, hi - .008), (t + .022, top), (.030, width - .044), .08, n=14)
        along = lambda a, b: (lo + a, lo + b) if pillow_at < 0 else (hi - b, hi - a)
        cushion(k, LINEN, g, along(.03, .37), (top - .012, top + .085), (.075, width - .090), .9, .004)
        # Blanket with the sheet turned down over it.
        cushion(k, lit(blanket), g, along(.47, hi - lo - .015), (top - .055, top + .024), (.028, width - .043), .10, .007, 16)
        cushion(k, LINEN, g, along(.41, .56), (top - .050, top + .030), (.027, width - .042), .30, .003, 6)


def _basin(k, f, u, v, d, w, depth, h):
    """Porcelain bowl with a rounded rim. v is the height of the rim, d its centre."""
    sq = lambda x: math.copysign(abs(x) ** .72, x)
    rows = [(.34, -h), (.60, -h * .92), (.84, -h * .55), (.95, -.030), (1, -.020), (1, -.004), (.98, .003), (.92, .003), (.88, -.004),
            (.80, -h * .42), (.58, -h * .74), (.30, -h * .84), (.05, -h * .86)]
    rings = [[f.at(u + sq(math.cos(a)) * w / 2 * s, v + y, d + sq(math.sin(a)) * depth / 2 * s) for a in [i * math.tau / 32 for i in range(32)]] for s, y in rows]
    k._loft(PORCELAIN, rings, True, False, soft=True)
    k.lathe(BRASS, f.at(u, v - h * .855, d), [(.019, 0), (.019, .003), (.008, .0035)], 14)


def _tap(k, f, u, v, d):
    """Pillar tap facing the room."""
    k.lathe(BRASS, f.at(u, v, d), [(.017, 0), (.017, .006), (.010, .010), (.010, .062), (.013, .066), (.011, .078), (.004, .080)], 14)
    k.tube(BRASS, [f.at(u, v + .050, d), f.at(u, v + .058, d + .030), f.at(u, v + .050, d + .052), f.at(u, v + .034, d + .058)], [.007, .007, .0065, .006], 8)
    for a in (0, math.pi / 2):
        x = f.u * math.cos(a) + f.n * math.sin(a)
        c = f.at(u, v + .086, d)
        k.tube(BRASS, [c - x * .022, c + x * .022], .0045, 6)


def mirror(k, f, u, v0, v1, w, mat="Room_Mahogany", d=0.0):
    """Silvered glass in a moulded frame."""
    s = hand(f)
    k.sweep(lit(mat), [f.at(u + a * w / 2, b, d) for a, b in ((-1, v0), (1, v0), (1, v1), (-1, v1))],
            [(a * s, b) for a, b in [(-.034, 0), (-.034, .010), (-.026, .016), (-.010, .024), (0, .016), (0, 0)]], f.n, True, .3)
    # The glass needs vertices in the open. Under the frame they bake black, and
    # the engine dims reflections with the baked light.
    a, b, n = w / 2 - .0345, (v1 - v0) / 2 - .0345, 4
    mid = (v0 + v1) / 2
    k._loft(SILVER, [[f.at(u - a + 2 * a * i / n, mid - b + 2 * b * j / n, d + .007) for i in range(n + 1)] + [f.at(u + a, mid - b + 2 * b * j / n, d + .003), f.at(u - a, mid - b + 2 * b * j / n, d + .003)]
                     for j in range(n + 1)], True, False)


def washbasin(k, f, u, v=0.0, folding=False, mat="Room_Mahogany", w=None, name="WashbasinFold"):
    """Small basin with a mirror over it, against a wall.

    Fixed: porcelain bowl on iron brackets with two taps, 0.46 m wide. It needs a
    plain wall, because panel mouldings would show through its splashback. Folding:
    0.58 m mahogany cabinet with bottle racks. Its open flap and basin become the
    node `name`, hinged about the wall's u axis, so call split_moving() after
    finish(). Turning it 90 degrees up closes the cabinet, and its casing then
    stands 0.12 m proud."""
    if not folding:
        w, rim = w or .46, v + .80
        _basin(k, f, u, rim, .175, w, .31, .135)
        block(k, PORCELAIN, f, (u - w / 2, u + w / 2), (rim - .03, rim + .13), (.001, .024), .008, .2)
        block(k, PORCELAIN, f, (u - w / 2 + .02, u + w / 2 - .02), (rim - .022, rim + .002), (.018, .060), .005, .2)
        for s in (-1, 1):
            _tap(k, f, u + s * w * .30, rim, .042)
            a = u + s * w * .33
            k.sweep(IRON, [f.at(a, rim - .24, .004), f.at(a, rim - .20, .006), f.at(a, rim - .075, .11), f.at(a, rim - .032, .25)], [(-.004, -.011), (.004, -.011), (.004, .011), (-.004, .011)], f.u)
            block(k, IRON, f, (a - .015, a + .015), (rim - .27, rim - .05), (0, .006), .002)
        k.tube(BRASS, [f.at(u, rim - .130, .175), f.at(u, rim - .24, .175), f.at(u, rim - .29, .150), f.at(u, rim - .30, .10), f.at(u, rim - .30, .0)], .016, 12)
        k.lathe(BRASS, f.at(u, rim - .30, 0), [(.034, 0), (.034, .004), (.018, .010)], 18, f.n)
        mirror(k, f, u, rim + .24, rim + .70, w * .84, mat)
        block(k, lit(mat), f, (u - w * .46, u + w * .46), (rim + .185, rim + .201), (0, .105), .004)
        return
    w, wood, deep, t = w or .58, lit(mat), .23, .018
    hinge, top = v + .80, v + 1.72
    shut = hinge + .40
    # Carcass, open at the front between the hinge and `shut`.
    for s in (-1, 1):
        block(k, wood, f, tuple(sorted((u + s * w / 2, u + s * (w / 2 - t)))), (v + .001, top), (.002, deep), .004, .3)
    inner = (u - w / 2 + t - .002, u + w / 2 - t + .002)
    block(k, wood, f, inner, (v + .06, top - .01), (.028, .038), .002, .3)
    for y in (v + .07, hinge - .022, shut):
        block(k, wood, f, inner, (y, y + .018), (.030, deep - .004), .003, .3)
    k.sweep(wood, [f.at(u - w / 2 - .001, top, .002), f.at(u - w / 2 - .001, top, deep), f.at(u + w / 2 + .001, top, deep), f.at(u + w / 2 + .001, top, .002)],
            [(a * hand(f), b) for a, b in [(-.02, 0), (.006, 0), (.022, .018), (.026, .034), (-.02, .034)]], UP)
    block(k, wood, f, (u - w / 2 + .010, u + w / 2 - .010), (top + .002, top + .026), (.002, deep - .010), .003, .3)
    block(k, wood, f, (u - w / 2 + .006, u + w / 2 - .006), (v + .001, v + .07), (.02, deep - .025), .003, .3)
    # Cupboard door below.
    g = Frame(f.at(u, 0, deep - .016), f.u, f.n)
    half = w / 2 - t - .002
    k.rect(flat(mat), g, -half, half, v + .088, hinge - .024, .012)
    k.panel(g, -half + .05, half - .05, v + .13, hinge - .066, flat(mat), .012)
    k.ball(BRASS, g.at(half - .026, hinge - .15, .025), .012, 10)
    # Mirror door above, with a bottle rack on each side.
    mirror(k, Frame(f.at(0, 0, .037), f.u, f.n), u, shut + .035, top - .025, w * .54, mat)
    for s in (-1, 1):
        a, b = sorted((u + s * (w / 2 - t), u + s * (w * .27 + .012)))
        for y in (shut + .06, shut + .27):
            block(k, wood, f, (a, b), (y, y + .010), (.036, .125), .002, .3)
            strip(k, BRASS, Frame(f.at(0, 0, .118), f.u, f.n), [(a, y + .055), (b, y + .055)], .006, .005)
        k.lathe("RoomV_GaugeGlass", f.at((a + b) / 2, shut + .070, .080), [(.027, 0), (.029, .004), (.029, .085), (.012, .108), (.012, .130), (.016, .132), (.016, .150), (.004, .152)], 16)
        k.lathe(PORCELAIN, f.at((a + b) / 2, shut + .280, .080), [(.026, 0), (.031, .006), (.033, .078), (.029, .078), (.025, .010), (.003, .008)], 20)
    # Tap over the open flap.
    k.lathe(BRASS, f.at(u, hinge + .26, .037), [(.024, 0), (.024, .005), (.012, .010), (.012, .033)], 14, f.n)
    k.tube(BRASS, [f.at(u, hinge + .26, .060), f.at(u, hinge + .262, .120), f.at(u, hinge + .24, .140), f.at(u, hinge + .215, .142)], .009, 8)
    k.tube(BRASS, [f.at(u - .024, hinge + .288, .050), f.at(u + .024, hinge + .288, .050)], .005, 6)
    k.lathe(BRASS, f.at(u, hinge + .264, .050), [(.006, 0), (.006, .022)], 8)
    with k.moving(name, f.at(u, hinge, deep)):
        # Shallow casing that hides the bowl when folded, with the rim proud of its top.
        a, reach, low = w / 2 - t - .004, .385, hinge - .118
        for s in (-1, 1):
            block(k, wood, f, tuple(sorted((u + s * a, u + s * (a - .040)))), (hinge - .009, hinge + .009), (deep + .004, deep + reach), .003, .2)
            block(k, wood, f, tuple(sorted((u + s * a, u + s * (a - .012)))), (low, hinge - .006), (deep + .004, deep + reach), .003, .2)
        for lo, hi in ((.004, .030), (reach - .030, reach)):
            block(k, wood, f, (u - a + .036, u + a - .036), (hinge - .009, hinge + .009), (deep + lo, deep + hi), .003, .2)
        block(k, wood, f, (u - a + .010, u + a - .010), (low, hinge - .006), (deep + reach - .014, deep + reach - .001), .003, .2)
        block(k, wood, f, (u - a + .010, u + a - .010), (low + .001, low + .012), (deep + .005, deep + reach - .012), .003, .2)
        _basin(k, f, u, hinge + .014, deep + reach / 2, 2 * a - .060, reach - .040, .105)
        k.tube(BRASS, [f.at(u - a, hinge, deep), f.at(u + a, hinge, deep)], .0055, 8)
        for s in (-1, 1):
            k.tube(BRASS, [f.at(u + s * (a - .012), hinge + .008, deep + .24), f.at(u + s * (a - .012), hinge + .016, deep + .235)], .008, 8)
    # Stays that hold the flap level. They stay with the cabinet.
    for s in (-1, 1):
        x = u + s * (w / 2 - t - .016)
        k.tube(BRASS, [f.at(x, hinge + .21, deep - .02), f.at(x, hinge + .016, deep + .235)], .0035, 6)


def settee(k, x, z, face, wood="Room_Oak", cloth="Room_Velvet", length=1.5):
    """Carved settee against a wall. face is +1 or -1 along X. Use Kit.placed to turn it."""
    wood, cloth, half = lit(wood), lit(cloth), length / 2
    f = lambda a, b, c: V(x + face * a, b, z + c)
    k.box(cloth, f(.02, .40, 0), (.56, .13, length - .08), .045, step=.25)
    k.box(wood, f(.02, .31, 0), (.6, .075, length), .012)
    tilt = Matrix.Rotation(face * .16, 3, "Z")
    k.box(cloth, f(-.27, .74, 0), (.09, .5, length - .14), .035, tilt, step=.25)
    e, q = half - .01, half * .6
    k.sweep(wood, [f(-.24, .44, -e), f(-.33, .98, -e), f(-.345, 1.05, -q), f(-.35, 1.09, 0), f(-.345, 1.05, q), f(-.33, .98, e), f(-.24, .44, e)],
            [(-.03, -.03), (.03, -.03), (.03, .03), (-.03, .03)], (face, .16, 0))
    for c in (.03 - half, half - .03):
        k.sweep(wood, [f(-.27, .68, c), f(.0, .7, c), f(.24, .665, c), f(.29, .6, c), f(.27, .33, c)],
                [(-.022, -.028), (.022, -.028), (.022, .028), (-.022, .028)], (0, 0, 1))
        for a in (-.25, .27):
            k.lathe(wood, f(a, 0, c), [(.018, 0), (.026, .02), (.018, .05), (.028, .2), (.034, .27), (.03, .29)], 12)


def curtain(k, f, u0, u1, v0, v1, mat="Room_Floral", folds=None, d=.06, deep=.028, rod=BRASS, tie=None):
    """Pleated curtain on a rod with rings. tie: height at which it is drawn in
    toward u0, for a pair of window curtains. Swap u0 and u1 to draw it the other way."""
    lo, hi = sorted((u0, u1))
    folds = folds or max(2, round((hi - lo) / .085))
    n, m = folds * 6, max(4, math.ceil((v1 - v0) / .16))
    phase = [k.rng.random() * .5 for _ in range(folds + 1)]
    rings = []
    for j in range(m + 1):
        v = v0 + (v1 - v0) * j / m
        pull = 1.0
        if tie is not None:
            pull = 1 - .62 * math.exp(-((v - tie) / (.30 if v > tie else .42)) ** 2)
        front, back = [], []
        for i in range(n + 1):
            t = i / n
            u = u0 + (u1 - u0) * t * pull
            a = t * folds * math.tau
            sway = phase[int(t * folds)] * math.sin(j * .9 + i * .13) * .010
            q = d + deep * (math.sin(a) * (.75 + .25 * j / m) + .22 * math.sin(2 * a + j * .25)) + sway
            front.append(f.at(u, v, q + .002))
            back.append(f.at(u, v, q - .002))
        rings.append(front + back[::-1])
    k._loft(lit(mat), rings, True, False, soft=True)
    if rod:
        y = v1 + .022
        k.tube(rod, [f.at(lo - .04, y, d), f.at(hi + .04, y, d)], .009, 10)
        for u in (lo - .045, hi + .045):
            k.ball(rod, f.at(u, y, d), .016, 10)
            k.tube(rod, [f.at(u + (.02 if u < u1 and u < u0 else -.02), y, 0), f.at(u + (.02 if u < u1 and u < u0 else -.02), y, d)], .006, 8)
        for i in range(folds):
            u = lo + (hi - lo) * (i + .25) / folds
            k.tube(rod, [f.at(u, y - .004 + .0145 * math.cos(a), d + .0145 * math.sin(a)) for a in [q * math.tau / 12 for q in range(12)]], .0022, 5, True)
    if tie is not None:
        w = abs(u1 - u0) * .38 + .012
        s = 1 if u1 > u0 else -1
        loop = [f.at(u0 + s * (w / 2 + (w / 2 + .006) * math.cos(a)), tie + .03 * math.cos(a), d + (deep * 1.35 + .008) * math.sin(a)) for a in [i * math.tau / 24 for i in range(24)]]
        k.tube(rod or lit(mat), loop, .007, 6, True)
