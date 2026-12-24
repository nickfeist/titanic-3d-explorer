"""Guard rails and stair handrails for the open decks. Dimensions in metres, ship coordinates.

A rail is a line of points on the deck, each with the sort of post that stands there. run() sweeps
one teak rail and three bars along the whole line, round every corner and down every stair, and
stands the posts under it. Everything is gathered by place, so that finish() writes one object for
about 25 m of deck with two finishes: a hidden stretch can be skipped, and one in view costs two
draw calls.

No drawing of the ship's rails was used. The height, the three bars and the spacing of the posts
follow the rails replaced. The turned posts with a ball at each bar, the bolted feet, the section
of the teak and the length of its scarfs are estimates from common practice of the period.
"""
import math

import bpy
from mathutils import Vector

from deck_fittings import Part
from deck_seats import round_bar

TAU = math.tau
HEIGHT = 1.0                # The line that the teak is swept along. Its top is 4 cm higher.
BARS = (.75, .50, .25)      # Below that line
CORNER = math.radians(28)   # A sharper turn is a corner, with a bend. A lesser one is a curve.
BEND = .10
OVERHANG = .055             # Teak past an end post
SCARF = 4.6                 # Least length between scarf joints
STRING_TOP = .137           # Top of a stair's string above the line of the stair
# Flat below, rounded above: 9 cm across and 6 cm deep.
TEAK = [(.036, -.020), (.045, -.012), (.045, .008), (.037, .026), (.020, .037), (0, .040),
        (-.020, .037), (-.037, .026), (-.045, .008), (-.045, -.012), (-.036, -.020)]
UP = Vector((0, 1, 0))


def level_way(ahead):
    """The level direction square to a line, and the one square to both."""
    side = ahead.cross(UP).normalized()
    return side, side.cross(ahead)


class Line:
    """The line of the top rail through its points, and how far along it each point is."""

    def __init__(self, points):
        p = [Vector(q) + UP * HEIGHT for q in points]
        n = len(p)
        way = [(b - a).normalized() for a, b in zip(p, p[1:])]
        corner = [0 < i < n - 1 and way[i - 1].angle(way[i]) > CORNER for i in range(n)]
        self.path, marks = [p[0]], [0]
        for i in range(1, n):
            a, b = p[i - 1], p[i]
            if not (corner[i - 1] or corner[i]):
                # A smooth curve through the posts, where they do not stand in a straight line
                size = (b - a).length
                ta = (b - p[i - 2]).normalized() * size if i > 1 else b - a
                tb = (p[i + 1] - a).normalized() * size if i < n - 1 else b - a
                at = lambda t: a * (2*t**3 - 3*t*t + 1) + ta * (t**3 - 2*t*t + t) + b * (3*t*t - 2*t**3) + tb * (t**3 - t*t)
                bow = max((at(t) - a.lerp(b, t)).length for t in (.25, .5, .75))
                steps = 1 if bow < .0012 else 2 if bow < .006 else 4 if bow < .04 else 6
                self.path += [at(k / steps) for k in range(1, steps)]
            if not corner[i]:
                self.path.append(b)
                marks.append(len(self.path) - 1)
                continue
            turn = way[i - 1].angle(way[i])
            reach = min(BEND * math.tan(turn / 2), .45 * (b - a).length, .45 * (p[i + 1] - b).length)
            r = reach / math.tan(turn / 2)
            across = (way[i] - way[i - 1] * math.cos(turn)).normalized()
            start = b - way[i - 1] * reach
            steps = 2 * max(1, round(turn / math.radians(30)))
            self.path += [start + across * r * (1 - math.cos(turn * k / steps)) + way[i - 1] * r * math.sin(turn * k / steps) for k in range(steps + 1)]
            marks.append(len(self.path) - 1 - steps // 2)
        self.far = [0.0]
        for a, b in zip(self.path, self.path[1:]):
            self.far.append(self.far[-1] + (b - a).length)
        self.marks = [self.far[m] for m in marks]
        self.posts = [self.path[m] for m in marks]
        self.corner = corner
        # Points in a straight line add nothing.
        keep = [0]
        for i in range(1, len(self.path) - 1):
            a, b, c = self.path[keep[-1]], self.path[i], self.path[i + 1]
            if (b - a).cross(c - a).length / (c - a).length > .0004:
                keep.append(i)
        keep.append(len(self.path) - 1)
        self.path, self.far = [self.path[k] for k in keep], [self.far[k] for k in keep]

    def at(self, s):
        """The place at a distance along, which may lie past either end."""
        k = next((i for i in range(1, len(self.far) - 1) if self.far[i] >= s), len(self.far) - 1)
        a, b = self.far[k - 1], self.far[k]
        return self.path[k - 1].lerp(self.path[k], (s - a) / (b - a)) if a <= s <= b else \
            (self.path[0] + (self.path[1] - self.path[0]).normalized() * s if s < 0 else
             self.path[-1] + (self.path[-1] - self.path[-2]).normalized() * (s - self.far[-1]))

    def between(self, s0, s1):
        inner = [(s, p) for s, p in zip(self.far, self.path) if s0 + .004 < s < s1 - .004]
        return [(s0, self.at(s0)), *inner, (s1, self.at(s1))]


class Rails:
    def __init__(self, paint, wood, place_of):
        """place_of(x, y, z) names the stretch of deck that a part belongs to."""
        self.paint, self.wood, self.place_of, self.parts = paint, wood, place_of, {}
        self.posts = 0

    def part(self, p):
        key = self.place_of(*p)
        if key not in self.parts:
            self.parts[key] = Part("RailingsAndStays_Rail_" + key)
        return self.parts[key]

    def sweep(self, model, mat, line, section, lean=(0, 0), ends=(None, None)):
        """line: (distance, place). lean cuts an end on the slant, for a scarf. ends: rings of
        (distance back from the end, size) that round it off."""
        rows = []
        for i, (s, p) in enumerate(line):
            a, b = line[max(i - 1, 0)][1], line[min(i + 1, len(line) - 1)][1]
            ahead = (b - a).normalized()
            rounds = ends[0] if i == 0 else ends[1] if i == len(line) - 1 else None
            slant = lean[0] if i == 0 else lean[1] if i == len(line) - 1 else 0
            rings = [(ahead * (d if i == 0 else -d), size) for d, size in rounds] if rounds else [(Vector(), 1)]
            for move, size in rings if i == 0 else rings[::-1]:
                rows.append((s, p + move, ahead, size, slant))
        n, verts, faces, uvs = len(section), [], [], []
        girth = [0.0]
        for k in range(n):
            girth.append(girth[-1] + math.dist(section[k], section[(k + 1) % n]))
        shift = len(model.verts) * .6180339 % 1
        for s, p, ahead, size, slant in rows:
            side, up = level_way(ahead)
            verts += [p + side * a * size + up * b * size + ahead * a * slant for a, b in section]
        for i in range(len(rows) - 1):
            for k in range(n):
                m = (k + 1) % n
                faces.append((i*n + k, i*n + n + k, i*n + n + m, i*n + m))
                uvs.append([(rows[i + e][0] / 2.3 + shift, girth[k + f] / 1.16 + shift * 3) for e, f in ((0, 0), (1, 0), (1, 1), (0, 1))])
        if mat is self.wood:
            for ring in (range(n), range(len(verts) - n, len(verts))):
                faces.append(tuple(ring))
                uvs.append([(a / 2.3 + shift, b / 1.16) for a, b in section])
        model.add(mat, verts, faces, uvs)

    def post(self, top, foot, stout=1.0, slope=0.0, n=8):
        """A turned post with a ball at each bar, on a round bolted foot. top is a place on the
        line of the rail, foot the height it stands at, slope the fall of what it stands on."""
        self.posts += 1
        model, first = self.part(top), None
        first, base = len(model.verts), top.y - HEIGHT
        low = foot - base
        thick = lambda h: (.0215 - .0045 * h) * stout
        ball = .034 * (1 + stout) / 2
        shaft = [(.030 * stout, low + .011), (thick(low), low + .036)]
        for down in BARS:
            h = HEIGHT - down
            if h > low + .07:
                shaft += [(thick(h), h - .029), (ball, h - .012), (ball, h + .012), (thick(h), h + .029)]
        shaft += [(thick(1), .950), (.028 * stout, .984)]
        at = Vector((top.x, base, top.z))
        model.lathe(self.paint, at, UP, shaft, n)
        plate = .054 * stout
        ring = [Vector((math.cos(TAU * i / 12), 0, math.sin(TAU * i / 12))) for i in range(12)]
        verts = [at + UP * h + v * r for r, h in ((plate, low - .004), (plate, low + .008), (plate - .005, low + .012)) for v in ring]
        faces = [(k*12 + i, k*12 + (i + 1) % 12, k*12 + 12 + (i + 1) % 12, k*12 + 12 + i) for k in range(2) for i in range(12)] + [tuple(range(24, 36))]
        model.add(self.paint, verts, faces, [[(0, 0)] * len(f) for f in faces])
        for i in range(3):
            a = TAU * (i + .25) / 3
            model.dome(self.paint, at + Vector((.041 * stout * math.cos(a), low + .012, .041 * stout * math.sin(a))), UP, .0085, .007, 4)
        if slope:
            for i in range(first, len(model.verts)):
                x, back, y = model.verts[i]
                if y < foot + .04:
                    model.verts[i] = (x, back, y + slope * (-back - top.z))

    def run(self, points, ends=("post", "post"), fast=()):
        """points: ((x, y, z), sort). sort: "post", "end" (a stout one), "string" (it stands on
        the string of a stair) or None (nothing). ends: "post", or "wall" where the bars are let
        into one. fast: (from, to) places where a short bracket holds the rail to a column."""
        line = Line([p for p, _ in points])
        sorts = [k for _, k in points]
        standing = [i for i, k in enumerate(sorts) if k]
        for i in standing:
            p, base = line.posts[i], Vector(points[i][0])
            slope = 0
            if sorts[i] == "string":
                a, b = Vector(points[i - 1][0]), Vector(points[i + 1][0])
                slope = (b.y - a.y) / (b.z - a.z)
            self.post(p, base.y + (STRING_TOP if sorts[i] == "string" else 0), 1.3 if sorts[i] == "end" else 1.0, slope)

        # Bars, from the first post or wall to the last, parted only where the stretch changes
        first = 0 if ends[0] == "wall" else line.marks[standing[0]]
        last = line.far[-1] if ends[1] == "wall" else line.marks[standing[-1]]
        cuts = [first]
        for i in standing[1:-1]:
            before, after = line.at(line.marks[i] - .3), line.at(line.marks[i] + .3)
            if self.place_of(*before) != self.place_of(*after):
                cuts.append(line.marks[i])
        for a, b in zip(cuts, cuts[1:] + [last]):
            model = self.part(line.at((a + b) / 2) if b - a < 2 else line.at(a + .3))
            for down in BARS:
                self.sweep(model, self.paint, [(s, p - UP * down) for s, p in line.between(a, b)], round_bar(.015, 8))
        for s, sort, way in ((0, ends[0], 1), (line.far[-1], ends[1], -1)):
            if sort == "wall":
                p = line.at(s)
                axis = (line.at(s + way * .1) - p).normalized()
                for down in BARS:
                    self.part(p).lathe(self.paint, p - UP * down, axis, [(.036, -.004), (.036, .006), (.028, .012), (.015, .014)], 14)

        # Teak in lengths, scarfed a third of the way along a straight bay
        joints, start = [], 0
        for i, (a, b) in enumerate(zip(line.marks, line.marks[1:])):
            s = a + (b - a) * .36
            if b - a > 1.1 and not (line.corner[i] or line.corner[i + 1]) and s - start > SCARF and line.far[-1] - s > SCARF / 2:
                joints.append(s)
                start = s
        rounded = [(0, .68), (.012, 1)]
        out = [0 if e == "wall" else OVERHANG for e in ends]
        stops = [-out[0], *joints, line.far[-1] + out[1]]
        for i, (a, b) in enumerate(zip(stops, stops[1:])):
            left, right = i > 0, i < len(stops) - 2
            a, b = a + .001 * left, b - .001 * right
            self.sweep(self.part(line.at((a + b) / 2)), self.wood, line.between(a, b), TEAK, (2.4 * left, 2.4 * right),
                       (None if left or ends[0] == "wall" else rounded, None if right or ends[1] == "wall" else rounded))

        for a, b in fast:
            self.bracket(Vector(a), Vector(b))

    def bracket(self, a, b):
        """A flat bar 5 cm deep from a column to the rail."""
        x0, x1 = sorted((a.x, b.x))
        verts = [Vector((x, a.y + h, a.z + d)) for x in (x0, x1) for h, d in ((-.006, -.025), (.006, -.025), (.006, .025), (-.006, .025))]
        faces = [(0, 1, 2, 3), (7, 6, 5, 4)] + [(i, i + 4, (i + 1) % 4 + 4, (i + 1) % 4) for i in range(4)]
        self.part(a).add(self.paint, verts, faces, [[(0, 0)] * 4 for _ in faces])

    def coping(self, points):
        """The teak along the top of a bulwark, in one piece. points are on its underside."""
        section = [(a * 1.35, b + .020) for a, b in TEAK]
        line = Line([Vector(p) - UP * HEIGHT for p in points])
        self.sweep(self.part(line.at(line.far[-1] / 2)), self.wood, line.between(0, line.far[-1]), section)

    def finish(self):
        """Write the objects. Returns the triangles in them."""
        total = 0
        for key in sorted(self.parts):
            mesh = self.parts[key].build()
            obj = bpy.data.objects.new(mesh.name, mesh)
            bpy.context.scene.collection.objects.link(obj)
            total += sum(len(p.vertices) - 2 for p in mesh.polygons)
        print(f"[railings] {self.posts} posts, {len(self.parts)} objects, {total} triangles")
        return total


# ---- Points --------------------------------------------------------------------------------
def along(points, gaps=()):
    """Posts at these points, but for the gaps (from Z, to Z), which get a stout post on each
    side. Returns one list of points for each stretch."""
    out, z0, z1 = [], points[0][2], points[-1][2]
    edges = [z0, *[z for gap in gaps for z in gap], z1]
    spot = lambda z: next(Vector(a).lerp(Vector(b), (z - a[2]) / (b[2] - a[2])) for a, b in zip(points, points[1:]) if a[2] <= z <= b[2])
    for i in range(0, len(edges), 2):
        a, b = edges[i], edges[i + 1]
        if b - a < .3:
            continue
        inner = [(p, "post") for p in points if a + .45 < p[2] < b - .45]
        out.append([(tuple(spot(a)), "end"), *inner, (tuple(spot(b)), "end")])
    return out


def level(x0, x1, y, z, apart=1.55):
    """Posts across the ship at one Z, with both ends."""
    n = max(2, math.ceil(abs(x1 - x0) / apart) + 1)
    return [((x0 + (x1 - x0) * i / (n - 1), y, z), "post") for i in range(n)]


def stair(x, z0, y0, z1, y1):
    """Down (or up) one side of a stair, without the post at its start. The last is at its end."""
    at = lambda t: (x, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t)
    return [(at(k / 5), "string") for k in range(1, 5)] + [(at(1), "post")]


def newel(points):
    """Ends a handrail at the foot of a stair: a stout post, and the teak runs on level."""
    (x, y, z), _ = points[-1]
    ahead = 1 if z > points[-2][0][2] else -1
    return points[:-1] + [((x, y, z), "end"), ((x, y, z + ahead * .13), None)]


def mirrored(points, s):
    return [((s * x, y, z), k) for (x, y, z), k in points]
