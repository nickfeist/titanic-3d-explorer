"""Build and light the third-class family cabin, F-Deck aft, starboard side.

Local origin: ship (10.35, 1.7, 100), on the floor. -Z is the bow and +X the ship's
side. The stairs' door is in the inner wall and the porthole in the hull. The berths
stand along the forward and after partitions, with a lobby between them and the door.

Documented: four-berth cabins at the ship's side here (F-Deck plan).
Documented on Olympic (Byron Company photograph, Museum of the City of New York
  93.1.1.14036, dated about 1911-12 on Wikimedia Commons, but perhaps later): white
  partition in tall narrow boards with raised edges and rounded shoulders; bare deck
  beam, bracket and plating with rows of rivets; two-tier berths on both sides with
  dark lee boards; checked pillows, sheet turned down over a dark coverlet; slatted
  rack under the ceiling; one dark coat hook; small white basin on a dark round-
  shouldered board, a tank with one tap over it, a towel each side, and a mirror.
Secondary source (Wikipedia, after Beveridge): white-painted pine, salmon-pink
  linoleum, basins for families and single women only, White Star bed linen, enamelled
  tank that a steward filled by hand, with a waste tank below.
Reconstruction: the plan and the basin's place; the blanket. No third-class berth
  blanket of 1912 was found, so its blue wool, scarlet stripes (after an undated
  dealer's blanket) and the company burgee are a design for this project. Also the
  hooks' number, the life jackets, the pipe's route, the hull frames and the lamp.
Estimate: every dimension (2.9 x 2.4 x 2.2 m, from the plan) and all colours.
No cabin number is shown, because the exact cabin is not documented.

  blender --background --factory-startup --python-exit-code 1 \\
      --python tools/blender/build_third_class_cabin.py [-- --quick]
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from interior_kit import UP, Frame, Kit, V
from interior_light import ROOT, finish
from interior_parts import (BRASS, GLOBE, IRON, LINEN, PANE, PORCELAIN, REFLECT, _basin, berth_end_plain, block, cushion,
                            door, floor, hand, pipe_run, port_blocker, port_hole, porthole, sheet, split_moving)

NAME = "third_class_cabin"
IN, HULL, FWD, AFT, CEIL = -1.45, 1.45, -1.2, 1.2, 2.2
PORT, PORT_R = (0.0, 1.55), .15
FRAMES = (-.40, .40)                    # hull frames, each under a deck beam
BEAM = .14
BERTH, BERTH_W, TIERS = (-.49, 1.41), .67, (.32, 1.14)
DOOR_H = 1.80
RAIL = 2.02                             # top of the boards

PAINT, D_PAINT = "Room_CabinPaint", "RoomV_CabinPaint"
WOOD, CLOTH = "RoomV_BerthBoard", "RoomV_BerthCloth"
# Parts of the cloth sheet, as (u0, u1, v0, v1).
BLANKET_UV, CHECK_UV = (.004, .996, .008, .492), (.01, .49, .52, .98)

k = Kit(1912)
# Panel moulding with a sloping outer edge, for the door (found in F05).
k.OVOLO = [(-.018, 0), (-.018, .012), (-.011, .022), (0, .026), (.010, .022), (.013, .012), (.019, .006), (.029, 0)]

INNER = Frame((IN, 0, 0), (0, 0, -1), (1, 0, 0))        # u is -Z
FORE = Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1))         # u is X
BACK = Frame((0, 0, AFT), (-1, 0, 0), (0, 0, -1))       # u is -X
SIDE = Frame((HULL, 0, 0), (0, 0, 1), (-1, 0, 0))       # u is Z


# --- Shell ----------------------------------------------------------------------------

def framed_board(f, u0, u1, v0, v1, stile=.021, r=.036, t=.009):
    """One tall board with a flat raised edge and rounded shoulders inside it. The
    outer edge is square, so that neighbours leave only a narrow joint."""
    def side(a, b, n):
        return [tuple(p + (q - p) * i / n for p, q in zip(a, b)) for i in range(n)]
    a0, a1, b0, b1 = u0 + stile, u1 - stile, v0 + stile, v1 - stile
    arc = [i * math.pi / 8 for i in range(5)]
    tall = max(2, round((v1 - v0) / .4))
    inner = side((a0, b0), (a1, b0), 2) + side((a1, b0), (a1, b1 - r), tall)
    outer = side((u0, v0), (u1, v0), 2) + side((u1, v0), (u1, b1 - r), tall)
    inner += [(a1 - r + r * math.cos(a), b1 - r + r * math.sin(a)) for a in arc]
    outer += [(u1, b1 - r + (r + stile) * min(1, math.tan(a))) if a <= math.pi / 4 + .01 else (u1 - (r + stile) * (1 - 1 / math.tan(a)), v1) for a in arc]
    inner += [(a0 + r - r * math.sin(a), b1 - r + r * math.cos(a)) for a in arc]
    outer += [(u0 + (r + stile) * (1 - math.tan(a)), v1) if a <= math.pi / 4 + .01 else (u0, b1 - r + (r + stile) / math.tan(a)) for a in arc]
    inner += side((a0, b1 - r), (a0, b0), tall)[1:]
    outer += side((u0, b1 - r), (u0, v0), tall)[1:]
    rings = []
    for (a, b), (c, d) in zip(inner, outer):
        lean = lambda x, y, s: (x + (y - x) * s)
        rings.append([f.at(a, b, .0005), f.at(lean(a, c, .28), lean(b, d, .28), t), f.at(lean(a, c, .93), lean(b, d, .93), t), f.at(c, d, .0005)])
    k._loft(D_PAINT, rings, True, True)


def boards(f, u0, u1, v0=.105, v1=RAIL):
    n = max(1, round((u1 - u0) / .235))
    w = (u1 - u0) / n
    for i in range(n):
        framed_board(f, u0 + w * i + .0015, u0 + w * (i + 1) - .0015, v0, v1)


SKIRT = [(0, .0005), (0, .016), (.088, .016), (.098, .009), (.100, .0005)]
LATH = [(0, .0005), (.004, .014), (.040, .014), (.046, .0005)]
COVE = [(0, 0), (0, .030), (.006, .030), (.013, .016), (.030, .006), (.030, 0)]


def corner(x, z, sx, sz):
    """Bead in an upright corner, so that no light shows at the joint."""
    k.lathe(D_PAINT, (x + sx * .004, .003, z + sz * .004), [(.016, (CEIL - .006) * i / 6) for i in range(7)], 10)


def shell():
    outline = [(IN, FWD), (HULL, FWD), (HULL, AFT), (IN, AFT)]
    floor(k, "Room_SalmonLino", outline)
    k.poly(PAINT, [V(x, CEIL, z) for x, z in outline], -UP)
    k.rect(PAINT, INNER, -AFT, -FWD, 0, CEIL)
    k.rect(PAINT, FORE, IN, HULL, 0, CEIL)
    k.rect(PAINT, BACK, -HULL, -IN, 0, CEIL)
    gap = .475
    for f, spans in ((INNER, ((-AFT, -gap), (gap, -FWD))), (FORE, ((IN, HULL),)), (BACK, ((-HULL, -IN),))):
        for a, b in spans:
            k.run(D_PAINT, f, a, b, .001, SKIRT)
            boards(f, a + .014, b - .014)
        a, b = spans[0][0], spans[-1][1]
        k.run(D_PAINT, f, a, b, RAIL + .002, LATH)
        k.run(D_PAINT, f, a, b, CEIL - .001, COVE, up=False)
    door(k, INNER, 0, 0, .76, DOOR_H, PAINT, rows=((.07, .42), (.50, .93)), hinge=-1)
    for x, z, sx, sz in ((IN, FWD, 1, 1), (IN, AFT, 1, -1), (HULL, FWD, -1, 1), (HULL, AFT, -1, -1)):
        corner(x, z, sx, sz)
    # Switch by the door, on a wooden block.
    block(k, WOOD, INNER, (.545, .615), (1.30, 1.37), (.009, .022), .004)
    k.lathe(BRASS, INNER.at(.58, 1.335, .021), [(.022, 0), (.021, .010), (.012, .016), (.005, .017), (.005, .026), (.001, .028)], 18, INNER.n)


# --- Steelwork ------------------------------------------------------------------------

def rivet(p, n, r=.0115):
    """Round head, set just proud. A buried rim bakes black and reads as a hole."""
    k.lathe(D_PAINT, V(p) + V(n) * .0015, [(r, 0), (r * .92, r * .34), (r * .62, r * .66), (.0005, r * .80)], 8, n)


def deck_beam(z):
    """Rolled steel beam across the cabin with rows of rivets, as in the photograph."""
    a, b, down, w, web, fl = V(IN + .034, CEIL, z), V(HULL - .004, CEIL, z), -UP, .055, .008, .011
    half = [(w, -.004), (w, fl), (web + .010, fl + .004), (web, fl + .016), (web, BEAM - fl - .016), (web + .008, BEAM - fl - .003), (w * .85, BEAM - fl), (w * .85, BEAM)]
    k.sweep(D_PAINT, [a, b], half + [(-x, y) for x, y in reversed(half)], down, step=.3)
    n = 26
    for i in range(n):
        p = a.lerp(b, (i + .5) / n)
        for s in (-1, 1):
            rivet(p + V(0, 0, s * w * .64) + down * (fl + .001), down)


def knee(z, s, leg=.34, t=.005, n=5):
    """Triangular plate joining a frame to its beam. s is the side its rivets show."""
    x0, y0 = HULL - .060, CEIL - BEAM + .030
    at = lambda i, j, d: V(x0 - leg * i / n, y0 - (leg + .06) * j / n, z + d)
    ids = [(i, j) for i in range(n + 1) for j in range(n + 1 - i)]
    index = {p: q for q, p in enumerate(ids)}
    m = len(ids)
    verts = [at(i, j, d) for d in (-t, t) for i, j in ids]
    tris = []
    for i, j in ids:
        if i + j < n:
            tris.append((index[i, j], index[i + 1, j], index[i, j + 1]))
        if i + j < n - 1:
            tris.append((index[i + 1, j], index[i + 1, j + 1], index[i, j + 1]))
    faces = tris + [tuple(m + q for q in reversed(f)) for f in tris]
    rim = [(i, 0) for i in range(n)] + [(n - i, i) for i in range(n)] + [(0, n - i) for i in range(n)]
    ring = [index[p] for p in rim]
    faces += [(b, a, m + a, m + b) for a, b in zip(ring, ring[1:] + ring[:1])]
    k._solid(k.detail, D_PAINT, verts, faces, [[(verts[q].x, verts[q].y) for q in f] for f in faces])
    for i in range(4):
        rivet(V(x0 - .045 - .068 * i, y0 - .052, z + s * t), (0, 0, s))
        rivet(V(x0 - .018, y0 - .085 - .072 * i, z + s * t), (0, 0, s))


def hull_frame(z, s):
    """Bulb angle standing on the plating, riveted through its flange."""
    f, web, deep = SIDE, .005, .095
    top = CEIL - BEAM - .004
    outline = [(-web, .0005), (-web, deep - .012), (-.012, deep - .004), (-.010, deep + .003), (0, deep + .006), (.010, deep + .003), (.012, deep - .004),
               (web, deep - .012), (web, .014), (.012, .009), (.058, .008), (.058, .0005)]
    k.sweep(D_PAINT, [f.at(z, .004), f.at(z, top)], [(a * s * -1, b) for a, b in outline], f.n, step=.28)
    n = 18
    for i in range(n):
        v = .06 + (top - .10) * i / (n - 1)
        rivet(f.at(z + s * .036, v, .008), f.n)


def steelwork():
    sheet(k, PAINT, SIDE, FWD, AFT, 0, CEIL, [port_hole(*PORT)])
    porthole(k, SIDE, *PORT, PORT_R, .20, PAINT, PAINT, BRASS)
    for z in FRAMES:
        deck_beam(z)
        s = 1 if z > 0 else -1
        hull_frame(z, s)
        knee(z, -s)
    # Lapped joint between two strakes of plating, with a double row of rivets.
    for a, b in ((FWD + .02, FRAMES[0] - .062), (FRAMES[0] + .008, FRAMES[1] - .008), (FRAMES[1] + .062, AFT - .02)):
        block(k, D_PAINT, SIDE, (a, b), (.90, 1.0), (.0005, .008), .003, .2)
        n = round((b - a) / .072)
        for i in range(n):
            for v in (.925, .975):
                rivet(SIDE.at(a + (b - a) * (i + .5) / n, v, .008), SIDE.n, .0105)
    k.run(D_PAINT, SIDE, FWD, AFT, CEIL - .001, COVE, up=False)


def pipes():
    """Service pipe: up the forward corner of the lobby, over the berth, and out
    through the deck above. Painted like the walls."""
    x, z, y, r = IN + .085, FWD + .080, 2.095, .027
    path = [(x, .002, z), (x, y, z), (1.12, y, z), (1.12, CEIL - .001, z)]
    pipe_run(k, path, r, PAINT, D_PAINT, flanges=(1.35, 3.20), brackets=(.45, 2.45, 4.0), hang=(0, 0, -.078))
    for p, n in ((path[0], UP), (path[-1], -UP)):
        k.lathe(D_PAINT, V(p), [(r * 2.1, 0), (r * 2.1, .008), (r * 1.3, .014), (r * 1.02, .016)], 20, n)
    # A second, thinner pipe beside the first.
    x2, z2, y2, r2 = x + .075, z - .018, 2.110, .015
    pipe_run(k, [(x2, .002, z2), (x2, y2, z2), (1.22, y2, z2), (1.22, CEIL - .001, z2)], r2, PAINT, D_PAINT, brackets=(.45, 1.30, 2.45, 4.0), hang=(0, 0, -.060))
    for p, n in ((V(x2, .002, z2), UP), (V(1.22, CEIL - .001, z2), -UP)):
        k.lathe(D_PAINT, p, [(r2 * 2.2, 0), (r2 * 2.2, .006), (r2 * 1.02, .012)], 16, n)


# --- Berths ---------------------------------------------------------------------------

def soft(mat, f, u, v, d, area, puff, wrinkle=0.0, n=14, sides=22):
    """Like interior_parts.cushion, with one part of a picture laid over it from above."""
    cu, cv, cd = sum(u) / 2, sum(v) / 2, sum(d) / 2
    hu, hv, hd = (u[1] - u[0]) / 2, (v[1] - v[0]) / 2, (d[1] - d[0]) / 2
    sq = lambda x, p: math.copysign(abs(x) ** p, x)
    verts, uv = [], []
    for i in range(n + 1):
        s = sq(-math.cos(math.pi * i / n), .8)
        thick = max(.12, (1 - abs(s) ** (6 - 3 * puff)) ** .5)
        wide = 1 - (1 - thick) * (.10 + .15 * puff)
        for j in range(sides):
            a = math.tau * (j + .5) / sides
            w = wrinkle * (k.rng.random() - .5) if math.sin(a) > .3 else 0
            q = sq(math.cos(a), .45) * wide
            verts.append(f.at(cu + s * hu, cv + sq(math.sin(a), .55) * hv * thick + w, cd + q * hd))
            # The viewer stands at high d, so the picture's top is at the wall.
            uv.append((area[0] + (area[1] - area[0]) * (s + 1) / 2, area[2] + (area[3] - area[2]) * (1 - q) / 2))
    faces = [(i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j) for i in range(n) for j in range(sides)]
    faces += [tuple(range(sides - 1, -1, -1)), tuple(n * sides + j for j in range(sides))]
    k._solid(k.detail, mat, verts, faces, [[uv[q] for q in face] for face in faces], soft=True)


def berth(f, u, head):
    """Two-tier berth with plain white ends and dark lee boards. head: 1 puts the
    pillows at the high-u end. Both berths have their heads to the ship's side."""
    g = Frame(f.at(u, 0, .022), f.u, f.n)
    length = BERTH[1] - BERTH[0]
    for a, s in ((.024, -1), (length - .024, 1)):
        berth_end_plain(k, Frame(g.at(a, 0, 0), g.n, g.u * s), BERTH_W, 1.62, PAINT)
    lo, hi, w = .049, length - .049, BERTH_W
    along = lambda a, b: (lo + a, lo + b) if head < 0 else (hi - b, hi - a)
    for t in TIERS:
        block(k, D_PAINT, g, (lo, hi), (t, t + .022), (.020, w - .030), .004, .3)
        block(k, D_PAINT, g, (lo, hi), (t - .05, t + .19), (.004, .024), .005, .3)
        # Lee board with a rounded top edge, on white cleats at the ends.
        block(k, WOOD, g, (lo, hi), (t - .085, t + .135), (w - .034, w - .012), .008, .25)
        for e in (lo + .020, hi - .020):
            block(k, D_PAINT, g, (e - .019, e + .019), (t - .105, t - .002), (w - .072, w - .035), .004)
        top = t + .155
        cushion(k, LINEN, g, (lo + .008, hi - .008), (t + .020, top), (.028, w - .038), .08, n=14)
        soft(CLOTH, g, along(.02, .36), (top - .012, top + .090), (.070, w - .080), CHECK_UV, .9, .004, 12)
        soft(CLOTH, g, along(.50, hi - lo - .004), (top - .055, top + .026), (.026, w - .038), BLANKET_UV, .10, .008, 22)
        cushion(k, LINEN, g, along(.38, .60), (top - .050, top + .034), (.025, w - .037), .25, .004, 8)


def cloth():
    """Draw the blanket and the pillow check on one sheet."""
    n = 1024
    rng = np.random.default_rng(1912)
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    # Blanket: metres from its centre, 1.29 x 0.61 m, under the lower half of the sheet.
    a, b = (x / n - .5) * 1.30, (y / (n / 2) - .5) * .63
    ground, red, cream = np.array([.052, .070, .118]), np.array([.30, .042, .040]), np.array([.58, .55, .47])
    cover = np.broadcast_to(ground, (n, n, 3)).copy()
    paint = lambda mask, colour: cover.__setitem__(slice(None), cover * (1 - mask[..., None]) + colour * mask[..., None])
    edge = lambda d: np.clip(.5 - d / .0013, 0, 1)      # soft edge from a signed distance
    for c, half in ((.52, .030), (.575, .008), (.465, .008)):
        paint(edge(np.abs(np.abs(a) - c) - half), red)
    # Company burgee: a red swallowtail with a white star, hoist to the left.
    wide, high, notch = .122, .075, .060
    def burgee(grow):
        t = (a + wide) / (2 * wide)
        top = high * (1 - .22 * t)
        tail = a - (wide - notch * (1 - np.abs(b) / (high * .78)))
        return np.maximum(np.maximum(-wide - a, np.abs(b) - top), tail) - grow
    paint(edge(burgee(.007)), cream)
    paint(edge(burgee(0)), red)
    cx, r = -.028, .046
    ang, rad = np.arctan2(a - cx, b), np.hypot(a - cx, b)
    # Distance to the nearest side of a five-pointed star.
    w = np.abs((ang + math.pi / 5) % (math.tau / 5) - math.pi / 5)
    p, q = np.array([r, 0]), np.array([r * .382 * math.cos(math.pi / 5), r * .382 * math.sin(math.pi / 5)])
    e = (q - p) / np.linalg.norm(q - p)
    star = (rad * np.cos(w) - p[0]) * e[1] - (rad * np.sin(w) - p[1]) * e[0]
    paint(edge(star), cream)
    # Twill and uneven wool.
    twill = .5 + .5 * np.sin((x + y) * math.tau / 5)
    grain = rng.normal(0, 1, (n, n))
    coarse = np.kron(rng.normal(0, 1, (n // 16, n // 16)), np.ones((16, 16)))
    for _ in range(3):
        coarse = sum(np.roll(coarse, s, ax) for s in (-6, 6) for ax in (0, 1)) / 4
    cover *= (1 + .10 * (twill - .5) + .055 * grain + .10 * coarse)[..., None]
    # Check: 13 mm squares, blue-black and white, woven.
    m = 1024 / 0.70 * .0135 * .92
    i, j = (x / m).astype(int) % 2, (y / m).astype(int) % 2
    tone = np.where(i + j == 0, .80, np.where(i + j == 1, .43, .13))
    check = np.stack([tone, tone * .985, tone * .96 + .015], -1) * (1 + .04 * grain)[..., None]
    lower = (y < n / 2)[..., None]
    px = np.where(lower, cover, check)
    # Colours above are linear, so encode them.
    px = np.clip(px, 0, 1)
    px = np.where(px <= .0031308, px * 12.92, 1.055 * px ** (1 / 2.4) - .055)
    out = np.ones((n, n, 4), np.float32)
    out[..., :3] = px
    image = bpy.data.images.new("Cloth", n, n, alpha=False)
    image.pixels.foreach_set(out.ravel())
    image.filepath_raw, image.file_format = os.path.join(ROOT, "textures", NAME + "_cloth.png"), "PNG"
    image.save()
    bpy.data.images.remove(image)


# --- Fittings -------------------------------------------------------------------------

def hook(f, u, v):
    """Double iron coat hook."""
    block(k, IRON, f, (u - .011, u + .011), (v - .036, v + .036), (0, .006), .003, .1)
    for path in ([(.018, .004), (.014, .030), (.028, .054), (.058, .062)], [(-.012, .004), (-.036, .018), (-.042, .038), (-.022, .048)]):
        k.tube(IRON, [f.at(u, v + a, b) for a, b in path], [.0058, .0054, .0050, .0045], 8)
        k.ball(IRON, f.at(u, v + path[-1][0], path[-1][1]), .0088, 8)


def rack():
    """Slatted life-jacket rack over the hooks, with one jacket for each berth."""
    f, a, b, y, front = FORE, -1.285, -.515, 1.850, .43
    for u in (a + .07, b - .07):
        block(k, D_PAINT, f, (u - .016, u + .016), (y - .036, y), (.001, front), .004, .2)
        block(k, D_PAINT, f, (u - .016, u + .016), (y - .150, y - .030), (.001, .020), .004, .2)
        k.tube(D_PAINT, [f.at(u, y - .002, front - .022), f.at(u, 2.02, front - .022), f.at(u, CEIL - .002, front - .022)], .0075, 8)
        k.lathe(D_PAINT, f.at(u, CEIL - .001, front - .022), [(.026, 0), (.026, .005), (.009, .010)], 14, -UP)
    for i in range(6):
        d = .035 + (front - .070) * i / 5
        block(k, D_PAINT, f, (a, b), (y + .0005, y + .016), (d - .021, d + .021), .004, .2)
    block(k, D_PAINT, f, (a, b), (y + .040, y + .078), (front - .012, front + .004), .004, .2)
    # Cork jackets in canvas, folded flat: two layers each, in two stacks.
    for s, (u0, u1) in enumerate(((a + .02, a + .372), (b - .372, b - .02))):
        for layer in range(4):
            v = y + .017 + .0415 * layer
            shift = (.006, -.005, .004, -.008)[(layer + s) % 4]
            w = (u1 - u0) / 4
            for i in range(4):
                q = (i + s + layer) % 3 * .0012
                block(k, "RoomV_LifeCanvas", f, (u0 + w * i + .003 + shift, u0 + w * (i + 1) - .003 + shift), (v + .001, v + .040 - q), (.055 + q, front - .055 + shift), .011, .1)
            # The canvas between the blocks.
            block(k, "RoomV_LifeCanvas", f, (u0 + .01 + shift, u1 - .01 + shift), (v + .014, v + .026), (.062, front - .062 + shift), .003, .1)
        k.tube("RoomV_LifeCanvas", [f.at((u0 + u1) / 2 + .02, v0, d) for v0, d in ((y + .03, front - .048), (y + .10, front - .042), (y + .16, front - .050), (y + .187, front - .10))], .006, 6)
    # Hook rail below.
    block(k, D_PAINT, f, (-1.24, -.52), (1.500, 1.590), (.001, .022), .005, .2)
    g = Frame(f.at(0, 0, .022), f.u, f.n)
    for u in (-1.16, -.973, -.787, -.60):
        hook(g, u, 1.545)


def shaped(mat, f, u, rows, d0, d1, m=6):
    """Upright board from (height, half width) rows, with vertices across its face."""
    rings = [[f.at(u - w + 2 * w * i / m, v, d1) for i in range(m + 1)] + [f.at(u + w, v, d0), f.at(u - w, v, d0)] for v, w in rows]
    k._loft(mat, rings, True, False)


def towel(f, u, v, lean):
    """Towel hung by its middle from a hook, falling in loose folds."""
    rows = []
    for i in range(10):
        t = i / 9
        half = .016 + .062 * t ** .75
        c = u + lean * .045 * t
        y = v - .40 * t
        wave = [.012 * (.35 + t) * math.sin(j * 1.9 + 1.2 * lean) for j in range(9)]
        front = [f.at(c - half + 2 * half * j / 8, y - (.022 * t * lean * (j / 8 - .5)), .040 + wave[j]) for j in range(9)]
        rows.append(front + [p - f.n * .009 for p in reversed(front)])
    k._loft(LINEN, rows, True, False, soft=True)
    k.tube(BRASS, [f.at(u, v + .012, .024), f.at(u, v + .004, .050), f.at(u, v + .020, .060)], .0045, 8)


def looking_glass(f, u, v0, v1, w, d):
    """Like interior_parts.mirror, with a duller silvering (from F09)."""
    k.sweep(WOOD, [f.at(u + a * w / 2, b, d) for a, b in ((-1, v0), (1, v0), (1, v1), (-1, v1))],
            [(a * hand(f), b) for a, b in [(-.026, 0), (-.026, .010), (-.020, .016), (-.006, .018), (0, .012), (0, 0)]], f.n, True, .2)
    a, b, mid, n = w / 2 - .0265, (v1 - v0) / 2 - .0265, (v0 + v1) / 2, 5
    k._loft("RoomV_MirrorGlass", [[f.at(u - a + 2 * a * i / n, mid - b + 2 * b * j / n, d + .007) for i in range(n + 1)]
                                  + [f.at(u + a, mid - b + 2 * b * j / n, d + .003), f.at(u - a, mid - b + 2 * b * j / n, d + .003)] for j in range(n + 1)], True, False)


def washbasin():
    """Fixed basin with a hand-filled tank above it and a waste can below."""
    f, u, d0 = BACK, .985, .0095
    shoulder = [(1.33, .212)] + [(1.33 + .075 * math.sin(a), .137 + .075 * math.cos(a)) for a in [i * math.pi / 10 for i in range(1, 6)]]
    shaped(WOOD, f, u, [(.60 + .73 * i / 5, .212) for i in range(5)] + shoulder, d0, .030)
    # Tank with a shaped front, and its lid, which serves as a shelf.
    front = [(1.085, .128), (1.100, .150), (1.130, .158), (1.175, .148), (1.235, .150), (1.285, .166), (1.310, .172), (1.322, .168)]
    k.sweep(PORCELAIN, [f.at(u - .172, 0, 0), f.at(u + .172, 0, 0)], [(-v * hand(f), d) for v, d in [(1.085, .031), *front, (1.322, .031)]], f.n, step=.06)
    block(k, PORCELAIN, f, (u - .186, u + .186), (1.323, 1.341), (.031, .186), .005, .08)
    k.ball(PORCELAIN, f.at(u, 1.350, .110), .013, 12)
    # Tap: a straight pipe from the tank with a lever cock.
    k.tube(BRASS, [f.at(u, 1.090, .100), f.at(u, 1.02, .100), f.at(u, .955, .104), f.at(u, .925, .122)], .0085, 12)
    k.ball(BRASS, f.at(u, 1.025, .100), .016, 12)
    k.lathe(BRASS, f.at(u, 1.025, .108), [(.008, 0), (.008, .018), (.010, .020), (.010, .026), (.003, .028)], 12, f.n)
    k.tube(BRASS, [f.at(u - .030, 1.030, .131), f.at(u + .030, 1.020, .131)], .0045, 8)
    # Bowl against a square ledge, on iron brackets.
    rim = .800
    _basin(k, f, u, rim, .222, .400, .300, .125)
    block(k, PORCELAIN, f, (u - .195, u + .195), (rim - .040, rim + .022), (.031, .070), .008, .06)
    for s in (-1, 1):
        a = u + s * .095
        k.sweep(IRON, [f.at(a, rim - .27, .034), f.at(a, rim - .23, .037), f.at(a, rim - .150, .105), f.at(a, rim - .118, .215)], [(-.004, -.010), (.004, -.010), (.004, .010), (-.004, .010)], f.u)
        towel(f, u + s * .238, 1.10, s)
    # Waste pipe and enamelled can.
    k.tube(BRASS, [f.at(u, rim - .100, .222), f.at(u, .60, .180)], .015, 12)
    k.lathe(PORCELAIN, f.at(u, .330, .150), [(.070, 0), (.092, .010), (.104, .040), (.106, .200), (.112, .206), (.112, .222), (.098, .236), (.040, .250), (.024, .262)], 28)
    k.tube(IRON, [f.at(u - .108, .52, .150), f.at(u - .108, .52, .020)], .006, 8)
    k.tube(IRON, [f.at(u + .108, .52, .150), f.at(u + .108, .52, .020)], .006, 8)
    looking_glass(f, u, 1.475, 1.805, .255, .0095)
    # One drinking glass on the lid.
    k.lathe("RoomV_Tumbler", f.at(u + .115, 1.342, .105), [(.024, 0), (.027, .004), (.030, .088), (.0275, .088), (.0245, .010), (.002, .008)], 18)


def lamp():
    """One bare bulb on a short brass rod, fed by a cased wire along the ceiling."""
    x = -.30
    c = V(x, CEIL - .001, 0)
    block(k, D_PAINT, Frame((0, CEIL, 0), (1, 0, 0), -UP, V(0, 0, 1)), (IN + .034, x - .03), (-.014, .014), (.0005, .013), .004, .2)
    k.lathe(D_PAINT, c, [(.058, 0), (.060, .010), (.052, .020), (.020, .024)], 28, -UP)
    k.tube(BRASS, [c - UP * .020, c - UP * .095], .0065, 10)
    k.lathe(BRASS, c - UP * .088, [(.016, 0), (.016, .012), (.020, .016), (.021, .052), (.018, .058), (.012, .060)], 24, -UP)
    r, b = .034, c - UP * .191
    glass = [(.012, .046), (.015, .038), (.024, .026)] + [(r * math.sin(t), r * math.cos(t)) for t in [.95 + (math.pi - .98) * i / 9 for i in range(10)]]
    k.lathe(GLOBE, b, glass, 24, layer=k.plain)
    return b


def blockers():
    """Keep live sunlight to the porthole. port_blocker covers the ship's side."""
    m = "Blocker"
    k.box(m, (0, CEIL + .12, 0), (3.2, .08, 2.8), 0, layer=k.plain)
    for z in (FWD - .12, AFT + .12):
        k.box(m, (0, 1.1, z), (3.1, 2.6, .08), 0, layer=k.plain)
    k.box(m, (IN - .12, 1.1, 0), (.08, 2.6, 2.7), 0, layer=k.plain)
    port_blocker(k, SIDE, FWD - .15, AFT + .15, -.2, CEIL + .15, [PORT], PORT_R + .015)


def despeckle():
    """Take out single bright texels and vertices left by path noise (from F05). Runs
    before split_moving exports again."""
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
    print(f"[cabin] despeckled {changed} texels and vertices")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cloth()
    shell()
    steelwork()
    pipes()
    berth(FORE, BERTH[0], 1)
    berth(BACK, -BERTH[1], -1)
    rack()
    washbasin()
    bulb = lamp()
    blockers()
    for group in (k.shell, k.detail, k.plain):
        print("[triangles]", {m: sum(len(f) - 2 for f in part[1]) for m, part in sorted(group.items())})
    print("[lamp]", tuple(round(c, 3) for c in bulb))
    cycles = bpy.context.scene.cycles
    cycles.sample_clamp_indirect = 1.0      # stops specks on dark wood (found in F07)
    cycles.caustics_reflective = cycles.caustics_refractive = False
    reflect = {**REFLECT, "Room_SalmonLino": .40, "Room_BerthBoard": .06, "Room_BerthCloth": .12, "Room_LifeCanvas": .50, "Room_MirrorGlass": .45, "Room_Tumbler": .40}
    finish(k, NAME, {PANE: 90}, ([(bulb, 20, .02)], {GLOBE: 0}), reflect, size=1024, samples=768, detail_samples=384)
    despeckle()
    # No moving parts here. This writes the GLB again with the cleaned light.
    split_moving(k, NAME)


main()
