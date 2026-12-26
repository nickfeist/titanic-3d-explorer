"""Find parts of the ship that cut into each other, hang in the air, stand twice or flicker.

  blender --background --factory-startup --python-exit-code 1 --python tools/blender/find_clipping.py
  ... -- --json=/path/report.json   also write the full report (later parts compare counts)
  ... -- --near=4.7,20,47,3         list everything within 3 m of a place, joints included
  ... -- --top=40                   print more of each list

Reads the same four models, at the same places, as scenes/ship/ship_exterior.tscn. All places
are Godot ship coordinates in metres. It changes nothing and exits 0 when it could finish,
whatever it found. The same models always give the same counts.

How it works: the models are joined by material, so vertices are welded by position and split
into connected PIECES. Small pieces of one source that touch make one OBJECT (a bench, a
railing). Pieces of different objects are tested against each other. DEPTH is the shortest
push that would part them. JOINT and ALLOWED below say which contacts are normal.
"""
import json
import re
import struct
import sys
import time
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from mathutils import Quaternion, Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2]
MODELS = {
    "source": "exterior/titanic_exterior.glb",
    "details": "props/boat_deck_details.glb",
    "trim": "props/ship_detail.glb",
    "telegraph": "props/engine_telegraph.glb",
}
WELD = 2e-4        # vertices closer than this are one
JOINT = .03        # a part may sink this far into another: bolted, bedded or welded
TOUCH = .012       # a gap up to this still counts as standing on something
FLICKER = .002     # faces this close fight for the same pixels
FLICKER_AREA = .003
BIG = 12.0         # m2 of surface. Larger pieces are structure, never part of an object


def read_glb(path):
    """Yield (node name, material name, triangles as an N x 3 x 3 array) in model space."""
    blob = path.read_bytes()
    size = struct.unpack_from("<I", blob, 12)[0]
    doc = json.loads(blob[20:20 + size])
    data = memoryview(blob)[28 + size:]
    kinds = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}

    def read(index):
        acc = doc["accessors"][index]
        view = doc["bufferViews"][acc["bufferView"]]
        width = {"SCALAR": 1, "VEC3": 3}[acc["type"]]
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        kind = np.dtype(kinds[acc["componentType"]])
        assert view.get("byteStride", kind.itemsize * width) == kind.itemsize * width
        return np.frombuffer(data, kind, acc["count"] * width, start).reshape(-1, width)

    def walk(index, turn, shift):
        node = doc["nodes"][index]
        assert "matrix" not in node
        x, y, z, w = node.get("rotation", (0, 0, 0, 1))
        shift = turn @ np.array(node.get("translation", (0, 0, 0)), float) + shift
        turn = turn @ np.array(Quaternion((w, x, y, z)).to_matrix()) @ np.diag(node.get("scale", (1, 1, 1)))
        if "mesh" in node:
            for prim in doc["meshes"][node["mesh"]]["primitives"]:
                points = read(prim["attributes"]["POSITION"]).astype(float) @ turn.T + shift
                yield node["name"], doc["materials"][prim["material"]]["name"], points[read(prim["indices"]).ravel()].reshape(-1, 3, 3)
        for child in node.get("children", ()):
            yield from walk(child, turn, shift)

    for index in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        yield from walk(index, np.eye(3), np.zeros(3))


def components(count, a, b):
    """Label 0..count-1 by connection along the edges a-b. The label is the lowest member."""
    label = np.arange(count)
    while True:
        low = np.minimum(label[a], label[b])
        new = label.copy()
        np.minimum.at(new, label[a], low)
        np.minimum.at(new, label[b], low)
        new = np.minimum(new, new[new])
        while not np.array_equal(new, new[new]):
            new = new[new]
        if np.array_equal(new, label):
            return label
        label = new


class Piece:
    __slots__ = ("index", "source", "node", "material", "verts", "tris", "low", "high", "area", "normals", "areas", "twins", "tree")

    def __init__(self, source, node, material, triangles):
        self.source, self.node, self.material = source, node, material
        _, first, back = np.unique(np.round(triangles.reshape(-1, 3) / WELD).astype(np.int64), axis=0, return_index=True, return_inverse=True)
        self.verts = triangles.reshape(-1, 3)[first]
        self.tris = back.reshape(-1, 3)
        cross = np.cross(triangles[:, 1] - triangles[:, 0], triangles[:, 2] - triangles[:, 0])
        length = np.linalg.norm(cross, axis=1)
        self.normals, self.areas = cross / np.maximum(length, 1e-12)[:, None], length / 2
        self.area = float(self.areas.sum())
        self.low, self.high = self.verts.min(0), self.verts.max(0)
        # Two copies of one face, wound the same way, in one piece.
        roll = np.argmin(self.tris, 1)[:, None]
        same = np.take_along_axis(self.tris, (roll + np.arange(3)) % 3, 1)
        self.twins = len(same) - len(np.unique(same, axis=0))
        self.tree = None

    def bvh(self):
        if self.tree is None:
            self.tree = BVHTree.FromPolygons(self.verts.tolist(), self.tris.tolist(), all_triangles=True, epsilon=0)
        return self.tree


def load():
    pieces = []
    placed = (ROOT / "scenes/ship/ship_exterior.tscn").read_text()
    numbers = re.search(r'name="BridgeEngineTelegraph".*?\ntransform = Transform3D\((.*?)\)', placed).group(1).split(",")
    telegraph = np.array(numbers[9:], float)
    for source, name in MODELS.items():
        whole = defaultdict(list)
        for node, material, triangles in read_glb(ROOT / "assets/models" / name):
            if source == "telegraph":
                triangles = triangles + telegraph
            size = np.linalg.norm(np.cross(triangles[:, 1] - triangles[:, 0], triangles[:, 2] - triangles[:, 0]), axis=1)
            triangles = triangles[size > 1e-9]
            _, back = np.unique(np.round(triangles.reshape(-1, 3) / WELD).astype(np.int64), axis=0, return_inverse=True)
            corner = back.reshape(-1, 3)
            label = components(int(corner.max()) + 1, corner[:, [0, 1]].ravel(), corner[:, [1, 2]].ravel())[corner[:, 0]]
            order = np.argsort(label, kind="stable")
            for part in np.split(order, np.flatnonzero(np.diff(label[order])) + 1):
                pieces.append(Piece(source, node, material, triangles[part]))
    pieces.sort(key=lambda p: (p.source, p.node, p.material, *np.round(p.low, 3), *np.round(p.high, 3), len(p.tris)))
    for i, piece in enumerate(pieces):
        piece.index = i
    return pieces


def close_pairs(pieces, gap):
    """Pairs whose bounding boxes come within the gap, found by sweeping along the ship."""
    low = np.array([p.low for p in pieces]) - gap / 2
    high = np.array([p.high for p in pieces]) + gap / 2
    order = np.argsort(low[:, 2], kind="stable")
    low, high = low[order], high[order]
    long = high[:, 2] - low[:, 2] > 3
    found = []
    # Long pieces against everything; short ones against their neighbours in the sweep.
    for i in np.flatnonzero(long):
        hit = np.all((low <= high[i]) & (high >= low[i]), axis=1)
        hit[i] = False
        hit[:i] &= ~long[:i]
        j = np.flatnonzero(hit)
        found.append(np.stack([np.full(len(j), i), j], 1))
    short = np.flatnonzero(~long)
    slow, shigh = low[short], high[short]
    end = np.searchsorted(slow[:, 2], shigh[:, 2], side="right")
    for i in range(len(short)):
        j = np.arange(i + 1, end[i])
        j = j[np.all((slow[j, :2] <= shigh[i, :2]) & (shigh[j, :2] >= slow[i, :2]), axis=1)]
        found.append(np.stack([np.full(len(j), short[i]), short[j]], 1))
    pairs = np.sort(order[np.concatenate(found)], axis=1)
    return pairs[np.lexsort((pairs[:, 1], pairs[:, 0]))]


def crossings(a, b, pairs):
    """Points where the edges of either set of triangles go through the other, with that pair's row."""
    points, rows = [], []
    for one, two, i, j in ((a, b, pairs[:, 0], pairs[:, 1]), (b, a, pairs[:, 1], pairs[:, 0])):
        corner = one.verts[one.tris[i]]
        p, q, r = np.moveaxis(two.verts[two.tris[j]], 1, 0)
        u, v = q - p, r - p
        for k in range(3):
            start = corner[:, k]
            along = corner[:, (k + 1) % 3] - start
            h = np.cross(along, v)
            det = np.einsum("ij,ij->i", u, h)
            ok = np.abs(det) > 1e-14
            inv = 1 / np.where(ok, det, 1)
            s = start - p
            g = np.cross(s, u)
            bu = np.einsum("ij,ij->i", s, h) * inv
            bv = np.einsum("ij,ij->i", along, g) * inv
            t = np.einsum("ij,ij->i", v, g) * inv
            ok &= (bu >= -1e-6) & (bv >= -1e-6) & (bu + bv <= 1 + 1e-6) & (t >= 0) & (t <= 1)
            points.append(start[ok] + along[ok] * t[ok, None])
            rows.append(np.flatnonzero(ok))
    return np.concatenate(points), np.concatenate(rows)


def push_out(points, normals, other):
    """The shortest way the other piece can move along one of the crossed faces to come clear."""
    low = np.full(len(points), np.inf)
    for part in np.array_split(other, len(other) // 4000 + 1):
        np.minimum(low, (normals @ part.T).min(1), out=low)
    return float((np.einsum("ij,ij->i", normals, points) - low).min())


def flicker(a, b):
    """Area of faces of a and b that lie in one plane, look the same way and overlap."""
    low, high = np.maximum(a.low, b.low) - FLICKER, np.minimum(a.high, b.high) + FLICKER
    chosen = []
    for piece in (a, b):
        corner = piece.verts[piece.tris]
        chosen.append(np.flatnonzero((piece.areas > FLICKER_AREA / 4) & np.all((corner.min(1) <= high) & (corner.max(1) >= low), axis=1)))
    if not len(chosen[0]) or not len(chosen[1]) or len(chosen[0]) * len(chosen[1]) > 4e6:
        return 0, None
    i, j = np.nonzero(a.normals[chosen[0]] @ b.normals[chosen[1]].T > .9998)
    i, j = chosen[0][i], chosen[1][j]
    gap = np.abs(np.einsum("ij,ikj->ik", a.normals[i], b.verts[b.tris[j]] - a.verts[a.tris[i, 0]][:, None]))
    keep = gap.min(1) < FLICKER
    total, middle = 0.0, np.zeros(3)
    for i, j in zip(i[keep], j[keep]):
        normal = a.normals[i]
        one, two = a.verts[a.tris[i]], b.verts[b.tris[j]]
        # Clip one triangle by the sides of the other.
        shape = list(one)
        for k in range(3):
            side = np.cross(normal, two[(k + 1) % 3] - two[k])
            away = [float(side @ (p - two[k])) for p in shape]
            cut = []
            for m in range(len(shape)):
                p, q, dp, dq = shape[m - 1], shape[m], away[m - 1], away[m]
                if (dp >= 0) != (dq >= 0):
                    cut.append(p + (q - p) * (dp / (dp - dq)))
                if dq >= 0:
                    cut.append(q)
            shape = cut
            if len(shape) < 3:
                break
        if len(shape) < 3:
            continue
        shape = np.array(shape)
        # The planes must also be close where they overlap, not only at a corner.
        if np.abs((shape - two[0]) @ b.normals[j]).max() > FLICKER:
            continue
        area = float(np.linalg.norm(np.cross(shape[1:-1] - shape[0], shape[2:] - shape[0]).sum(0)) / 2)
        total += area
        middle += (shape.mean(0) + normal * .003) * area
    return total, middle / total if total else None


def measure(pair):
    """What two nearby pieces do to each other: None, or (touching, depth, places, reach, flicker area, place)."""
    a, b = PIECES[pair[0]], PIECES[pair[1]]
    area, where = flicker(a, b)
    hits = a.bvh().overlap(b.bvh())
    if hits:
        hits = np.array(sorted(hits))
        hits = hits[np.linspace(0, len(hits) - 1, min(len(hits), 600)).astype(int)]
        points, rows = crossings(a, b, hits)
        if len(points):
            pick = np.linspace(0, len(points) - 1, min(len(points), 200)).astype(int)
            at, row = points[pick], hits[rows[pick]]
            depth = min(push_out(at, b.normals[row[:, 1]], a.verts), push_out(at, a.normals[row[:, 0]], b.verts))
            return True, max(depth, 0.0), at[np.linspace(0, len(at) - 1, 7).astype(int)], float(np.linalg.norm(np.ptp(points, axis=0))), area, where
        return True, 0.0, None, 0.0, area, where
    near = gap_between(a, b, TOUCH) <= TOUCH
    return (near, 0.0, None, 0.0, area, where) if near or area else None


def gap_between(a, b, limit):
    best = np.inf
    for one, two in ((a, b), (b, a)):
        inside = one.verts[np.all((one.verts >= two.low - limit) & (one.verts <= two.high + limit), axis=1)]
        tree = two.bvh()
        for p in inside[:: len(inside) // 3000 + 1]:
            found = tree.find_nearest(p, limit)
            if found[3] is not None and found[3] < best:
                best = found[3]
    return best


RAYS = [Vector((x - 1, y - 1, z - 1)).normalized() for x, y, z in np.ndindex(3, 3, 3) if (x, y, z) != (1, 1, 1)]


def in_view(place):
    """How open a place is: the share of directions with 8 m of free air. Inside a casing it is 0."""
    place = Vector(place)
    return sum(SHIP.ray_cast(place + ray * .03, ray, 8)[0] is None for ray in RAYS) / len(RAYS)


# ---- What a piece is -------------------------------------------------------------------------
# [source, node, material, kind]: the first line that matches the whole of each wins. A kind that
# starts with "?" can be part of any small object it touches, and takes that object's kind.
KINDS = [
    [".*", "DeckChair_.*", ".*", "deck chair"],
    ["source", "DeckBench_.*", ".*", "source bench"],
    [".*", "DeckBench_.*", ".*", "bench"],
    [".*", "LifeRing_.*", ".*", "lifebuoy"],
    [".*", "CowlVent_.*", ".*", "cowl vent"],
    [".*", "MushroomVent_.*", ".*", "mushroom vent"],
    [".*", "Bollards_.*", ".*", "bollards"],
    [".*", "Hawser_.*", ".*", "coiled hawser"],
    [".*", "Fairlead_.*", ".*", "fairlead"],
    [".*", "DeckTelegraph_.*", ".*", "telegraph"],
    [".*", "CargoCrane_.*", ".*", "crane"],
    [".*", "Capstan_.*", ".*", "capstan"],
    [".*", "CargoWinch_.*", ".*", "cargo winch"],
    [".*", "CargoHatch_.*", ".*", "hatch"],
    [".*", "AnchorCables", ".*", "anchor cable"],
    [".*", "CentreAnchor_.*", ".*", "anchor gear"],
    [".*", "LampPost_.*|CeilingLamp_.*|LampGlasses", ".*", "lamp"],
    ["source", "BoatDeck|Superstructure", "deck_.*|teak_margin|joint_.*", "deck"],
    ["source", "Superstructure", "super_.*", "superstructure"],
    ["source", "Superstructure", "promenade_column", "promenade column"],
    ["source", "Superstructure", ".*window.*", "window"],
    ["source", "Hull", ".*porthole.*", "porthole"],
    ["source", "Hull", ".*", "hull"],
    ["source", "BoatFalls_.*", ".*", "boat falls"],
    ["source", "DavitFrame_.*|DavitArm_.*", ".*", "davit"],
    ["source", "Lifeboat_.*|Collapsible_.*", ".*", "lifeboat"],
    ["source", "Funnels|Funnel4", ".*", "funnel"],
    ["source", "Masts|MastGear.*", ".*", "mast"],
    ["source", "Anchors", ".*", "anchor gear"],
    ["source", "SternGear", ".*", "stern gear"],
    ["source", "Bridge", ".*", "bridge"],
    ["source", "Deckhouses", "casing_.*|fan_green", "casing"],
    ["source", "Deckhouses", ".*dome.*|.*skylight", "skylight"],
    ["source", "Deckhouses", ".*", "deckhouse"],
    ["source", "DeckFittings", "crane_buff|cab_glass", "crane"],
    ["source", "DeckFittings", "hatch_tarpaulin", "hatch"],
    ["source", "DeckFittings", "ensign_red", "flag"],
    ["source", "DeckFittings", "teak|deck_rug|chair_cushion|newspaper|straw_boater", "source chair or bench"],
    ["source", "DeckFittings", "fitting_white", "white fitting"],
    ["source", "DeckFittings", ".*", "?deck fitting"],
    ["details|telegraph", ".*", ".*", "?detail"],
    ["trim", "BoatGear_.*", "BoatCanvas|BoundCanvas", "boat cover"],
    ["trim", "BoatGear_.*", "Ivory enamel|Teak rail|Hemp|Graphite|Brass", "?boat lashing"],
    ["trim", "RailingsAndStays_.*", "deck_planks", "deck"],
    ["trim", "RailingsAndStays_.*", "Graphite", "stay"],
    ["trim", "RailingsAndStays_.*", ".*", "railing"],
    ["trim", "DeckhouseJoinery_.*", "Detail_BuoyRed", "lifebuoy"],
    ["trim", "DeckhouseJoinery_.*", ".*", "?joinery"],
]


def kind_of(piece):
    kind = next(k for s, n, m, k in KINDS if re.fullmatch(s, piece.source) and re.fullmatch(n, piece.node) and re.fullmatch(m, piece.material))
    size = np.sort(piece.high - piece.low)
    tall = piece.high[1] - piece.low[1]
    if kind == "stay" and size[0] > .2 and piece.area > .2 and tall < 6:
        return "railing"      # A stringer or a stair tread, not a wire.
    if kind == "railing" and piece.area > BIG and len(piece.tris) < 200:
        return "bulkhead"
    if kind == "crane" and size[2] > 5:
        return "crane jib"
    if kind == "funnel" and tall > 5 and size[1] < 2.5:
        return "funnel pipe"
    if piece.node.startswith("DeckhouseJoinery"):
        if piece.material == "Brass" and tall > 8:
            return "funnel pipe"
        if tall > 2.3 and size[1] < .2:
            return "downpipe"
        if size[2] > 4:
            return "gutter"
    if kind == "?detail":
        name = re.sub(r"[_.\d-]+$", "", piece.node)
        return "bench" if re.match("Bench|Seat|Shoe|Torus", name) else "lifebuoy" if "buoy" in name else name
    return kind


class Thing:
    """A piece of structure, or the small pieces that make one object."""

    def __init__(self, pieces, kinds):
        self.pieces = pieces
        self.low, self.high = np.min([p.low for p in pieces], 0), np.max([p.high for p in pieces], 0)
        self.middle, self.size = (self.low + self.high) / 2, self.high - self.low
        materials = Counter()
        for p in pieces:
            materials[p.material] += p.area
        self.materials = [m for m, _ in sorted(materials.items(), key=lambda kv: (-round(kv[1], 4), kv[0]))]
        self.source = pieces[0].source
        named = Counter({k: 0 for k in kinds if k[0] != "?"})
        for p, k in zip(pieces, kinds):
            if k[0] != "?":
                named[k] += p.area
        self.kind = min(named, key=lambda k: (-round(named[k], 4), k)) if named else kinds[0][1:]
        if self.kind == "joinery":
            have = set(self.materials)
            if have == {"Graphite", "Teak rail"} and 1.7 < self.size[2] < 1.85 and self.size[1] < 1.1:
                self.kind = "bench"
        if self.kind == "source chair or bench":
            soft = {"deck_rug", "chair_cushion"} & set(self.materials)
            self.kind = "deck chair" if soft else "source bench" if "deck_iron" in self.materials else "teak fitting"
        self.structure = len(pieces) == 1 and pieces[0].area > BIG

    @property
    def name(self):
        node = self.pieces[0].node.split("_")[0] if self.source == "trim" else self.pieces[0].node
        return f"{self.kind} [{self.source}:{node} {'+'.join(self.materials[:3])}]"


SEAT = re.compile("DeckChair_|DeckBench_|LifeRing_|CowlVent_|MushroomVent_|Bollards_|Hawser_|Fairlead_|DeckTelegraph_|LampPost_|CeilingLamp_|CargoCrane_|Capstan_|CargoWinch_|CargoHatch_|AnchorCables|CentreAnchor_")


def make_things(pieces, contacts):
    kinds = [kind_of(p) for p in pieces]
    a, b = [], []
    for (i, j), (touching, *_rest) in contacts.items():
        p, q = pieces[i], pieces[j]
        same_kind = kinds[i] == kinds[j] or "?" in (kinds[i][0], kinds[j][0])
        if touching and p.source == q.source and same_kind and not (SEAT.match(p.node) or SEAT.match(q.node)) and p.area < BIG and q.area < BIG \
                and (p.source != "trim" or p.node.split("_")[0] == q.node.split("_")[0]) \
                and (p.source != "source" or p.node == q.node):
            a.append(i)
            b.append(j)
    # Each node of the detail model, and each copy of a shared model, is one object already.
    first = {}
    for i, p in enumerate(pieces):
        if p.source in ("details", "telegraph") or SEAT.match(p.node):
            a.append(first.setdefault((p.source, p.node if p.source != "telegraph" else ""), i))
            b.append(i)
    label = components(len(pieces), np.array(a), np.array(b))
    members = defaultdict(list)
    for i, l in enumerate(label):
        members[int(l)].append(i)
    things, owner = [], {}
    for l in sorted(members):
        for i in members[l]:
            owner[i] = len(things)
        things.append(Thing([pieces[i] for i in members[l]], [kinds[i] for i in members[l]]))
    return things, owner


# ---- What is normal --------------------------------------------------------------------------
# [one kind, the other, greatest normal depth in metres, why]. Kinds are matched whole.
SHELL = "deck|superstructure|hull|porthole|window|deckhouse|casing|skylight|bulkhead|bridge|promenade column"
FITTED = ".*Door.*|SecondClassEntranceHouse|House.*|Sash.*"
ALLOWED = [
    [SHELL, SHELL, 999, "walls, decks and windows are built through each other"],
    [FITTED, SHELL + "|" + FITTED, 999, "doors, sashes and the entrance house are set into the walls"],
    ["BulkheadLamp", SHELL + "|" + FITTED, .15, "a lamp's back plate is let into its wall"],
    ["BinnacleStand|KelvinArm|Sphere|CompassCard", "BinnacleStand|KelvinArm|Sphere|CompassCard", 999, "one compass, made of several nodes"],
    ["mast|stern gear|anchor gear|crane|lifeboat|davit|funnel", "=", 999, "one machine, made of several pieces"],
    ["crane jib", "crane|deck fitting", 999, "one machine, made of several pieces"],
    ["mast|stern gear|anchor gear", SHELL + "|hatch|white fitting|deck fitting", 999, "passes through the deck or hull it is stepped in"],
    ["funnel", "casing|deckhouse", 999, "a funnel rises out of its casing; its overhang is tested separately"],
    ["funnel pipe", "deckhouse", 999, "the pipes come up through the house roof"],
    ["funnel", "funnel pipe", .25, "pipes are clamped to the funnel"],
    ["funnel pipe", "joinery", .25, "the pipe's own clamps"],
    ["anchor cable", "deck|hull", .25, "the cable goes below through its deck pipe"],
    ["stay", "mast|funnel|deck|deckhouse|anchor gear|superstructure|joinery|stay", 999, "a wire is shackled to this"],
    ["joinery", "deckhouse|bridge|mast|deck|joinery|superstructure|window", .15, "panels, trim and ladders are fixed on"],
    ["gutter|downpipe", "gutter|downpipe|joinery|deck|deckhouse|casing|superstructure", .30, "a pipe runs into its gutter and deck"],
    ["railing", "railing", 999, "rails run through their posts"],
    ["railing", "promenade column", .2, "the promenade rails end in its columns; looked at, it reads as a joint"],
    ["railing", "hull", .4, "the teak coping lies on the bulwark"],
    ["railing|bulkhead", "deck|superstructure|hull|bulkhead|deckhouse|bridge", .20, "posts and stringers are bedded in the deck"],
    ["boat cover", "lifeboat", 999, "the gunwale lies just under the cover; looked at, nothing shows"],
    ["boat cover|boat lashing", "boat cover|boat lashing|lifeboat", .35, "the cover is laced round the boat"],
    ["boat lashing", "davit|boat falls|deck", .12, "blocks and gripes hang on the davits and the deck"],
    ["boat falls", "davit|lifeboat", 999, "the falls are rove through the davit"],
    ["lamp", "deck|deckhouse|superstructure", .10, "a lamp's foot or ceiling plate"],
    ["white fitting|cowl vent", "superstructure", 1, "a vent's foot meets the top of a wall that ends flush with the deck; looked at, nothing shows"],
    ["davit", "deck", 1, "davit frames stand across the deck edge"],
    ["davit", "superstructure", 1, "davit frames stand across the deck edge"],
    ["hatch", "deck fitting|white fitting", .25, "the tarpaulin is battened down on its coaming"],
    ["white fitting|deck fitting|cowl vent|hatch|crane|flag", "=|white fitting|deck fitting|cowl vent|hatch", .20, "parts of one fitting"],
    ["white fitting|deck fitting|cowl vent|crane|bollards|coiled hawser|mushroom vent|fairlead|telegraph|teak fitting|source bench|bench|deck chair|capstan|cargo winch|anchor cable|hatch", "deck", .12, "stands on the deck"],
]


def why_normal(one, two, depth):
    for a, b, limit, reason in ALLOWED:
        for x, y in ((one, two), (two, one)):
            if depth <= limit and re.fullmatch(a, x) and (("=" in b.split("|") and x == y) or re.fullmatch(b, y)):
                return reason
    return None


# ---- The four searches -----------------------------------------------------------------------
def fault(sort, one, two, place, depth, weight, note=""):
    return {"sort": sort, "kinds": sorted(t.kind for t in (one, two) if t), "parts": sorted(t.name for t in (one, two) if t),
            "place": [round(float(v), 2) + 0.0 for v in place], "depth": round(float(depth), 3), "score": round(float(weight), 3), "note": note}


def exposure(places):
    """0 for a place nobody can see, 1 beside a walking deck, less elsewhere. Under water is 0."""
    best = 0.0
    for p in places:
        if p[1] > .3 and in_view(p) > 0:
            near = any(WALKS.ray_cast(Vector(p) + Vector((x, .3, z)), Vector((0, -1, 0)), 3.2)[0] is not None
                       for x, z in ((0, 0), (1.5, 0), (-1.5, 0), (0, 1.5), (0, -1.5)))
            best = max(best, 1.0 if near else .35)
    return best


def find_cuts(things, owner, contacts):
    worst, normal = {}, Counter()
    for (i, j), (_touching, depth, places, reach, *_rest) in contacts.items():
        a, b = sorted((owner[i], owner[j]))
        if a == b or places is None:
            continue
        reason = "sinks in by less than 3 cm" if depth <= JOINT else why_normal(things[a].kind, things[b].kind, depth)
        if reason:
            normal[reason] += 1
        else:
            worst.setdefault((a, b), []).append((depth, reach, places))
    found = []
    for (a, b), hits in sorted(worst.items()):
        hits.sort(key=lambda h: (-round(h[0], 4), -round(h[1], 4), h[2][0].tolist()))
        depth, _, places = hits[0]
        open_to = exposure([p for h in hits[:4] for p in h[2]])
        reach = min(1.5, sum(h[1] for h in hits))
        if open_to:
            found.append(fault("cut", things[a], things[b], places[3], depth, min(depth, .4) / .4 * (.3 + reach / 1.5) * open_to))
        else:
            normal["out of sight or under water"] += 1
    return found, normal


def find_floats(pieces, things, owner, contacts):
    links = np.array([pair for pair, hit in contacts.items() if hit[0]])
    label = components(len(pieces), links[:, 0], links[:, 1])
    members = defaultdict(list)
    for i, l in enumerate(label):
        members[int(l)].append(i)
    ship = max(members, key=lambda l: sum(pieces[i].area for i in members[l]))
    low, high = np.array([p.low for p in pieces]), np.array([p.high for p in pieces])
    found = []
    for l in sorted(members):
        mine = members[l]
        if l == ship or max(np.ptp(pieces[i].verts, axis=0).max() for i in mine) < .03:
            continue
        group = Thing([pieces[i] for i in mine], [kind_of(pieces[i]) for i in mine])
        places = [group.middle, group.low, group.high, *(pieces[i].verts[0] + pieces[i].normals[0] * .02 for i in mine[:3])]
        open_to = exposure(places)
        if not open_to:
            continue
        near = np.flatnonzero(np.all((low <= group.high + 1) & (high >= group.low - 1), axis=1) & (label != l))
        gap = min([gap_between(pieces[i], pieces[j], 1.0) for i in mine[:12] for j in near], default=np.inf)
        size = float(np.linalg.norm(group.size))
        found.append(fault("float", group, None, group.middle, min(gap, 1), (.02 + min(gap, .4)) * min(size, 2) * open_to,
                           f"gap {'over 1 m' if gap > 1 else f'{gap * 100:.1f} cm'}, {len(mine)} pieces, size {group.size.round(2).tolist()}"))
    # The foot of a pipe or post that ends in mid-air, although its other end holds on.
    for i, p in enumerate(pieces):
        size = np.sort(p.high - p.low)
        kind = things[owner[i]].kind
        if p.high[1] - p.low[1] < 1 or size[1] > .12 * size[2] or label[i] != ship or kind in ("stay", "boat falls", "window"):
            continue
        end = p.verts[p.verts[:, 1] < p.low[1] + .04]
        foot = end.mean(0)
        reach = float(np.linalg.norm(end - foot, axis=1).max()) + .06
        near = np.flatnonzero(np.all((low <= foot + reach) & (high >= foot - reach), axis=1))
        if all(j == i or pieces[j].bvh().find_nearest(foot, reach)[0] is None for j in near):
            open_to = exposure([foot - np.array((0, .05, 0))])
            if open_to:
                found.append(fault("float", things[owner[i]], None, foot, .06, .35 * open_to, "its lower end stands on nothing"))
    return found


def find_twins(things):
    # The girders of one jib run side by side and slope, so their boxes always overlap.
    small = [t for t in things if not t.structure and t.kind != "crane jib" and np.sort(t.size)[1] > .1 and t.high[1] > 0]
    found = []
    for i, j in close_pairs(small, 0.0):
        a, b = small[i], small[j]
        shared = np.prod(np.minimum(a.high, b.high) - np.maximum(a.low, b.low))
        union = np.prod(a.size) + np.prod(b.size) - shared
        ratio = np.maximum(a.size, b.size) / np.maximum(np.minimum(a.size, b.size), .02)
        nested = any(why_normal(a.kind, b.kind, .02) == r[3] for r in ALLOWED if r[2] >= .20) and "bench" not in a.kind
        if shared / union > .25 and ratio.max() < 2.2 and not nested:
            open_to = exposure([a.middle, a.high, b.high, a.low + .1])
            if open_to:
                found.append(fault("twin", a, b, (a.middle + b.middle) / 2, shared / union, (.5 + shared / union) * open_to, f"{shared / union:.0%} of their space is shared"))
    return found


def find_flicker(pieces, things, owner, contacts):
    hits = defaultdict(list)
    for (i, j), hit in contacts.items():
        # Two faces of one material look the same, whichever wins.
        if hit[4] > FLICKER_AREA and pieces[i].material != pieces[j].material:
            hits[tuple(sorted((owner[i], owner[j])))].append((hit[4], hit[5]))
    found = []
    for (a, b), spots in sorted(hits.items()):
        spots = sorted(((area, p) for area, p in spots if p[1] > .3 and in_view(p) > 0), key=lambda s: (-round(s[0], 5), s[1].tolist()))
        if spots:
            area = sum(s[0] for s in spots)
            found.append(fault("flicker", things[a], things[b], spots[0][1], 0, min(area, .5) * exposure([spots[0][1]]), f"{area * 1e4:.0f} cm2 in one plane"))
    for i, p in enumerate(pieces):
        if p.twins and p.high[1] > .3:
            found.append(fault("flicker", things[owner[i]], None, (p.low + p.high) / 2, 0, .05, f"{p.twins} faces are there twice"))
    return found


def funnel_overhang(things):
    """A funnel should rise from inside the rim of its casing, which is its roof if it has one."""
    found = []
    rims = [t for t in things if t.kind == "casing" and t.structure and 8 < t.size[0] < 9 and t.size[2] < 11]
    for casing in (t for t in rims if not any(abs(o.middle[2] - t.middle[2]) < 3 and o.size[2] > t.size[2] for o in rims)):
        for funnel in (t for t in things if t.kind == "funnel" and t.structure):
            near = funnel.pieces[0].verts
            near = near[(near[:, 1] < casing.high[1] + .6) & (np.abs(near[:, 2] - casing.middle[2]) < 8)]
            if len(near):
                over = max(near[:, 2].max() - casing.high[2], casing.low[2] - near[:, 2].min())
                if over > 0:
                    end = near[near[:, 2].argmax()]
                    found.append(fault("cut", funnel, casing, end, over, .3 + min(over, .4), f"the funnel overhangs its casing by {over * 100:.0f} cm"))
    return found


def fold_mirrors(faults):
    """One entry for a port and starboard pair."""
    kept, seen = [], defaultdict(list)
    for f in sorted(faults, key=lambda f: (-f["score"], f["sort"], f["parts"], -f["place"][0], f["place"])):
        x, y, z = f["place"]
        key = (f["sort"], *f["kinds"])
        twin = next((k for k in seen[key] if k["place"][0] * x < 0 and not k["mirrored"]
                     and abs(k["place"][0] + x) < .4 and abs(k["place"][1] - y) < .4 and abs(k["place"][2] - z) < .4), None)
        if twin:
            twin["mirrored"] = True
        else:
            f["mirrored"] = False
            seen[key].append(f)
            kept.append(f)
    return kept


def main():
    global PIECES, SHIP, WALKS
    began = time.time()
    options = dict(a.lstrip("-").split("=", 1) for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []))
    assert set(options) <= {"json", "near", "top"}, f"Unknown option in {options}"
    top = int(options.get("top", 12))
    PIECES = load()
    starts = np.cumsum([0] + [len(p.verts) for p in PIECES])
    SHIP = BVHTree.FromPolygons(np.concatenate([p.verts for p in PIECES]).tolist(),
                                np.concatenate([p.tris + s for p, s in zip(PIECES, starts)]).tolist(), all_triangles=True)
    walks = [p for p in PIECES if p.material == "deck_planks"]
    starts = np.cumsum([0] + [len(p.verts) for p in walks])
    WALKS = BVHTree.FromPolygons(np.concatenate([p.verts for p in walks]).tolist(),
                                 np.concatenate([p.tris + s for p, s in zip(walks, starts)]).tolist(), all_triangles=True)
    contacts = {}
    for pair in close_pairs(PIECES, TOUCH).tolist():
        hit = measure(pair)
        if hit:
            contacts[tuple(pair)] = hit
    things, owner = make_things(PIECES, contacts)
    cuts, normal = find_cuts(things, owner, contacts)
    raw = cuts + funnel_overhang(things) + find_floats(PIECES, things, owner, contacts) + find_twins(things) + find_flicker(PIECES, things, owner, contacts)
    faults = fold_mirrors(raw)
    counts = {sort: sum(f["sort"] == sort for f in faults) for sort in ("cut", "float", "twin", "flicker")}
    counts["total"] = len(faults)

    print(f"{len(PIECES)} pieces in {len(things)} objects, {sum(normal.values())} normal contacts, {time.time() - began:.0f} s")
    titles = {"cut": "CUT INTO EACH OTHER", "float": "HANG IN THE AIR", "twin": "STAND TWICE", "flicker": "WOULD FLICKER"}
    for sort, title in titles.items():
        causes = defaultdict(list)
        for f in faults:
            if f["sort"] == sort:
                causes[" x ".join(f["kinds"])].append(f)
        ranked = sorted(causes.items(), key=lambda kv: (-kv[1][0]["score"], kv[0]))
        print(f"\n{title}: {counts[sort]} faults of {len(ranked)} sorts (a mirrored pair is one)")
        for kinds, group in ranked[:top]:
            f = group[0]
            x, y, z = f["place"]
            print(f"  {len(group):3d} x {kinds}: worst at ({'±' if f['mirrored'] else ''}{abs(x) if f['mirrored'] else x}, {y}, {z})"
                  + (f", {f['depth'] * 100:.0f} cm deep" if sort == "cut" else "") + (f", {f['note']}" if f["note"] else "") + f", score {f['score']}")
    if "near" in options:
        *place, radius = map(float, options["near"].split(","))
        print(f"\nNEAR {place}")
        for f in faults:
            if np.linalg.norm(np.array([abs(f["place"][0]) if f["mirrored"] else f["place"][0], *f["place"][1:]]) - place) < radius:
                print("  ", f["sort"], f["score"], f["place"], f"{f['depth'] * 100:.0f} cm", f["note"], *f["parts"], sep=" | ")
    if "json" in options:
        Path(options["json"]).write_text(json.dumps({"counts": counts, "normal": dict(sorted(normal.items())), "faults": faults}, indent=None, separators=(",", ":")).replace('{"sort"', '\n{"sort"') + "\n")
    print("\nCOUNTS", json.dumps(counts))


if __name__ == "__main__":
    main()
