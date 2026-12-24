"""One piece of a figure (a head, a skirt, a boot) as plain arrays, and the shared maths.

Figures stand on z = 0 and face +Y, so that the exported scene faces -Z in Godot.
The figure's own left is therefore -X. Lengths are metres.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree


class Part:
    """co (N,3), faces as index tuples, uv per face corner or None, weights {bone: (N,)}."""

    def __init__(self, name, co, faces, uv=None, weights=None):
        self.name, self.co, self.faces = name, np.asarray(co, float), [tuple(int(i) for i in f) for f in faces]
        self.uv, self.weights = uv, weights or {}
        self.density = 1.0   # Share of the texture, against its true size
        self.budget = None   # Triangles in the closest model
        self.high = None     # A finer Part to bake relief from

    def subset(self, name, keep):
        """The faces whose corners all pass the vertex mask."""
        return self.of_faces(name, [i for i, f in enumerate(self.faces) if all(keep[v] for v in f)])

    def of_faces(self, name, rows):
        used = sorted({v for i in rows for v in self.faces[i]})
        at = {v: k for k, v in enumerate(used)}
        uv = [self.uv[i] for i in rows] if self.uv is not None else None
        return Part(name, self.co[used], [tuple(at[v] for v in self.faces[i]) for i in rows], uv,
                    {b: w[used] for b, w in self.weights.items()})

    def cut(self, field):
        """Keep the part of the surface where a field (one value for each vertex) is above zero,
        with a clean edge along zero. Only for parts without a layout yet."""
        assert self.uv is None
        f = np.asarray(field, float)
        made, first, second, share, faces = {}, [], [], [], []

        def cross(a, b):
            k = (min(a, b), max(a, b))
            if k not in made:
                made[k] = len(self.co) + len(share)
                first.append(k[0])
                second.append(k[1])
                share.append(f[k[0]] / (f[k[0]] - f[k[1]]))
            return made[k]
        for face in self.faces:
            out = []
            for a, b in zip(face, face[1:] + face[:1]):
                if f[a] > 0:
                    out.append(a)
                if (f[a] > 0) != (f[b] > 0):
                    out.append(cross(a, b))
            if len(out) > 2:
                faces.append(tuple(out))
        t = np.array(share)
        blend = lambda v: np.concatenate([v, (v[first].T * (1 - t) + v[second].T * t).T]) if len(t) else v
        whole = Part(self.name, blend(self.co), faces, None, {b: blend(w) for b, w in self.weights.items()})
        return whole.of_faces(self.name, range(len(faces)))

    def copy(self, name=None):
        p = Part(name or self.name, self.co.copy(), self.faces, self.uv, {b: w.copy() for b, w in self.weights.items()})
        p.density, p.budget = self.density, self.budget
        return p

    # --- Topology ---
    def edges(self):
        e = {tuple(sorted((f[i], f[i - 1]))) for f in self.faces for i in range(len(f))}
        return np.array(sorted(e))

    def boundary(self):
        """Edges used by one face only."""
        count = {}
        for f in self.faces:
            for i in range(len(f)):
                k = tuple(sorted((f[i], f[i - 1])))
                count[k] = count.get(k, 0) + 1
        return np.array([k for k, n in count.items() if n == 1]).reshape(-1, 2)

    def normals(self):
        me = self.mesh()
        n = np.empty(len(me.vertices) * 3)
        me.vertices.foreach_get("normal", n)
        bpy.data.meshes.remove(me)
        return n.reshape(-1, 3)

    def triangles(self):
        return sum(len(f) - 2 for f in self.faces)

    # --- Shaping ---
    def relax(self, times, amount=.5, edges=None, only=None, keep_rim=True):
        """Pull each vertex towards the mean of its neighbours, like shrinking cloth."""
        e = self.edges() if edges is None else edges
        n = len(self.co)
        count = np.bincount(e.ravel(), minlength=n)[:, None].clip(1)
        move = np.full((n, 1), float(amount))
        if only is not None:
            move *= np.asarray(only, float).reshape(-1, 1)
        if keep_rim and edges is None:
            move[np.unique(self.boundary())] = 0
        for _ in range(times):
            total = np.zeros_like(self.co)
            np.add.at(total, e[:, 0], self.co[e[:, 1]])
            np.add.at(total, e[:, 1], self.co[e[:, 0]])
            self.co += (total / count - self.co) * move
        return self

    def smooth_rim(self, times=12):
        rim = self.boundary()
        if len(rim):
            on = np.zeros(len(self.co))
            on[np.unique(rim)] = 1
            self.relax(times, .5, edges=rim, only=on)
        return self

    def keep_outside(self, tree, gap):
        """Push vertices out until they clear another surface by `gap` (a number or one each)."""
        gap = np.broadcast_to(gap, len(self.co))
        for i, p in enumerate(self.co):
            at, normal, _, dist = tree.find_nearest(Vector(p))
            if at is None:
                continue
            depth = (Vector(p) - at).dot(normal)
            if dist < .08 and depth < gap[i]:
                self.co[i] = np.array(Vector(p) + normal * (gap[i] - depth))
        return self

    def subdivide(self, levels=1):
        me = self.mesh(weights=True)
        ob = bpy.data.objects.new("sub", me)
        bpy.context.scene.collection.objects.link(ob)
        m = ob.modifiers.new("s", "SUBSURF")
        m.levels, m.render_levels = levels, levels
        m.boundary_smooth = "ALL"
        return take(ob, self)

    def decimate(self, triangles):
        if self.triangles() <= triangles:
            return self.copy()
        ob = bpy.data.objects.new("dec", self.mesh(weights=True))
        bpy.context.scene.collection.objects.link(ob)
        t = ob.modifiers.new("t", "TRIANGULATE")
        t.quad_method = "SHORTEST_DIAGONAL"
        m = ob.modifiers.new("d", "DECIMATE")
        m.ratio = triangles / self.triangles()
        return take(ob, self)

    def hem(self, depth=.006):
        """Turn the rim inwards, so open edges look like folded cloth instead of paper."""
        rim = self.boundary()
        if not len(rim):
            return self
        normal = self.normals()
        ids = np.unique(rim)
        inward = np.zeros_like(self.co)
        count = np.zeros(len(self.co))
        edge_set = {tuple(e) for e in rim}
        flip = {}
        for row, f in enumerate(self.faces):
            for i in range(len(f)):
                a, b = f[i - 1], f[i]
                if tuple(sorted((a, b))) in edge_set:
                    flip[(a, b)] = self._beyond(row, i, depth * 1.2) if self.uv is not None else None
                    centre = self.co[list(f)].mean(0)
                    for v in (a, b):
                        inward[v] += centre - self.co[v]
                        count[v] += 1
        at = {v: len(self.co) + k for k, v in enumerate(ids)}
        step = inward[ids] / count[ids, None]
        step /= np.linalg.norm(step, axis=1, keepdims=True).clip(1e-6)
        self.co = np.vstack([self.co, self.co[ids] - normal[ids] * depth + step * depth * .6])
        for b in self.weights:
            self.weights[b] = np.r_[self.weights[b], self.weights[b][ids]]
        self.faces += [(b, a, at[a], at[b]) for a, b in flip]
        if self.uv is not None:
            self.uv += list(flip.values())
        return self

    def _beyond(self, row, i, depth):
        """Texture corners for a face folded back from edge i-1, i of a face, laid just outside it."""
        c = np.array(self.uv[row], float)
        a, b = c[i - 1], c[i]
        e = b - a
        out = np.array([e[1], -e[0]]) / max(np.linalg.norm(e), 1e-9)
        if np.dot(c.mean(0) - a, out) > 0:
            out = -out
        return [tuple(b), tuple(a), tuple(a + out * depth), tuple(b + out * depth)]

    def outward(self):
        """Make every closed piece face outwards."""
        me = self.mesh()
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.faces.ensure_lookup_table()
        for i, f in enumerate(bm.faces):
            now = tuple(v.index for v in f.verts)
            old = self.faces[i]
            k = old.index(now[0])
            if old[(k + 1) % len(old)] != now[1]:
                self.faces[i] = old[::-1]
                if self.uv is not None:
                    self.uv[i] = self.uv[i][::-1]
        bm.free()
        bpy.data.meshes.remove(me)
        return self

    # --- Blender ---
    def mesh(self, weights=False):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.co.tolist(), [], self.faces)
        if self.uv is not None:
            layer = me.uv_layers.new(name="UVMap")
            layer.data.foreach_set("uv", np.array([c for f in self.uv for c in f], np.float32).ravel())
        if weights:
            for b, w in self.weights.items():
                me.attributes.new("w_" + b, "FLOAT", "POINT").data.foreach_set("value", w.astype(np.float32))
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.update()
        return me

    def tree(self):
        return BVHTree.FromPolygons([Vector(c) for c in self.co], self.faces)


def take(ob, like, remove=True):
    """Read an object back after its modifiers have been applied."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, depsgraph=dg)
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    faces = [tuple(p.vertices) for p in me.polygons]
    uv = None
    if like.uv is not None and me.uv_layers:
        flat = np.empty(len(me.loops) * 2, np.float32)
        me.uv_layers[0].data.foreach_get("uv", flat)
        flat = flat.reshape(-1, 2)
        uv = [[tuple(flat[i]) for i in p.loop_indices] for p in me.polygons]
    weights = {}
    for a in me.attributes:
        if a.name.startswith("w_"):
            w = np.empty(n, np.float32)
            a.data.foreach_get("value", w)
            weights[a.name[2:]] = w.astype(float)
    out = Part(like.name, co.reshape(-1, 3), faces, uv, weights)
    out.density, out.budget = like.density, like.budget
    if remove:
        old = ob.data
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(old)
    bpy.data.meshes.remove(me)
    return out


def join(name, parts):
    co, faces, uv, at = [], [], [], 0
    bones = {b for p in parts for b in p.weights}
    weights = {b: np.concatenate([p.weights.get(b, np.zeros(len(p.co))) for p in parts]) for b in bones}
    has_uv = all(p.uv is not None for p in parts)
    for p in parts:
        co.append(p.co)
        faces += [tuple(v + at for v in f) for f in p.faces]
        if has_uv:
            uv += list(p.uv)
        at += len(p.co)
    return Part(name, np.vstack(co), faces, uv if has_uv else None, weights)


def loft(name, rings, close_start=False, close_end=False):
    """Quads through rings of points. Every ring has the same count and runs anticlockwise from above."""
    n = len(rings[0])
    co = list(np.vstack(rings))
    around = np.mean([np.linalg.norm(np.roll(r, -1, 0) - r, axis=1).sum() for r in rings]) / n
    along = np.r_[0, np.cumsum([np.linalg.norm(b - a, axis=1).mean() for a, b in zip(rings, rings[1:])])]
    faces, uv = [], []
    for r in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
            u0, u1, v0, v1 = i * around, (i + 1) * around, along[r], along[r + 1]
            uv.append([(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    for close, ring, k, v, out in ((close_start, rings[0], 0, along[0], -1), (close_end, rings[-1], (len(rings) - 1) * n, along[-1], 1)):
        if close:
            tip = v + out * np.linalg.norm(ring - np.mean(ring, 0), axis=1).mean()
            co.append(np.mean(ring, 0))
            for i in range(n):
                j = (i + 1) % n
                u0, u1 = i * around, (i + 1) * around
                faces.append((len(co) - 1, k + j, k + i) if out < 0 else (len(co) - 1, k + i, k + j))
                uv.append([((u0 + u1) / 2, tip)] + ([(u1, v), (u0, v)] if out < 0 else [(u0, v), (u1, v)]))
    return Part(name, co, faces, uv)


def borrow_weights(part, source, smooth=4, near=6, bones=None):
    """Weights from the nearest points of another part, then evened out along the cloth."""
    names = [b for b in source.weights if bones is None or b in bones]
    table = np.stack([source.weights[b] for b in names], 1)
    tree = KDTree(len(source.co))
    for i, c in enumerate(source.co):
        tree.insert(c, i)
    tree.balance()
    out = np.zeros((len(part.co), len(names)))
    for i, c in enumerate(part.co):
        for _, j, d in tree.find_n(c, near):
            out[i] += table[j] / (d + .004) ** 2
    out /= out.sum(1, keepdims=True).clip(1e-9)
    e = part.edges()
    count = np.bincount(e.ravel(), minlength=len(part.co))[:, None].clip(1)
    for _ in range(smooth):
        total = np.zeros_like(out)
        np.add.at(total, e[:, 0], out[e[:, 1]])
        np.add.at(total, e[:, 1], out[e[:, 0]])
        out = out * .5 + total / count * .5
    part.weights = {b: out[:, k] for k, b in enumerate(names) if out[:, k].max() > .004}
    return part


def rigid(part, bone):
    part.weights = {bone: np.ones(len(part.co))}
    return part


def limit_weights(part, most=4):
    names = list(part.weights)
    w = np.stack([part.weights[b] for b in names], 1)
    if w.shape[1] > most:
        low = np.sort(w, 1)[:, -most][:, None]
        w = np.where(w >= low, w, 0)
    w[w < .01] = 0
    w /= w.sum(1, keepdims=True).clip(1e-9)
    part.weights = {b: w[:, k] for k, b in enumerate(names) if w[:, k].max() > 0}
    return part


def drape(part, bodies, pin, frames=24, stiffness=6.0, bend=.4, slack=0.0, gravity=1.0, gap=.004):
    """Let Blender's cloth solver hang a garment over the body. pin (N,) holds vertices, 0 to 1.

    slack above zero lets the cloth be larger than it was cut, which makes folds.
    """
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, frames
    sc.gravity = (0, 0, -9.81 * gravity)
    solids = []
    for b in bodies:
        ob = bpy.data.objects.new("body", b.mesh())
        sc.collection.objects.link(ob)
        ob.modifiers.new("c", "COLLISION")
        ob.collision.thickness_outer = gap
        ob.collision.cloth_friction = 12
        solids.append(ob)
    ob = bpy.data.objects.new("cloth", part.mesh(weights=True))
    sc.collection.objects.link(ob)
    group = ob.vertex_groups.new(name="pin")
    for i, w in enumerate(np.broadcast_to(pin, len(part.co))):
        if w > 0:
            group.add([i], float(w), "REPLACE")
    m = ob.modifiers.new("cloth", "CLOTH")
    s = m.settings
    s.quality, s.mass = 7, .25
    s.tension_stiffness = s.compression_stiffness = stiffness
    s.shear_stiffness = stiffness * .5
    s.bending_stiffness = bend
    s.tension_damping = s.compression_damping = 12
    s.air_damping = 4
    s.vertex_group_mass = "pin"
    s.pin_stiffness = 1
    s.shrink_min = -slack
    m.collision_settings.distance_min = gap
    m.collision_settings.collision_quality = 4
    m.point_cache.frame_start, m.point_cache.frame_end = 1, frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    out = take(ob, part)
    for b in solids:
        me = b.data
        bpy.data.objects.remove(b)
        bpy.data.meshes.remove(me)
    sc.frame_set(1)
    return out


# --- Small maths ---
def smoothstep(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bump(x, width):
    return np.exp(-(np.asarray(x) / width) ** 2)


_HASH = np.random.default_rng(1912).random(65536).astype(np.float32)


def noise(p, scale, seed=0):
    """Smooth value noise from 0 to 1 at points (..., 3). scale is one or three cell sizes, in metres."""
    q = np.asarray(p, np.float32) / np.asarray(scale, np.float32) + 211.3 + seed * 17.17
    base = np.floor(q)
    f = q - base
    f = f * f * (3 - 2 * f)
    base = base.astype(np.int64)
    out = np.zeros(q.shape[:-1], np.float32)
    for dx in (0, 1):
        wx = f[..., 0] if dx else 1 - f[..., 0]
        for dy in (0, 1):
            wy = f[..., 1] if dy else 1 - f[..., 1]
            for dz in (0, 1):
                wz = f[..., 2] if dz else 1 - f[..., 2]
                h = ((base[..., 0] + dx) * 73856093 ^ (base[..., 1] + dy) * 19349663 ^ (base[..., 2] + dz) * 83492791) & 65535
                out += wx * wy * wz * _HASH[h]
    return out


def fbm(p, scale, octaves=3, seed=0):
    total, size, amp = 0, 0, 1
    for k in range(octaves):
        total = total + amp * noise(p, np.asarray(scale) / 2 ** k, seed + k)
        size += amp
        amp *= .5
    return total / size
