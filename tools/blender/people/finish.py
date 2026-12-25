"""Turn a figure's fine parts into the game's model: one texture set, three distances, one rig."""
import json
import math
import os
import sys
import time

import bpy
import numpy as np
from mathutils import Matrix, Vector

import clips
import paint
import tailor
from part import Part, join, limit_weights, smoothstep

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "people")
QUICK = "--quick" in sys.argv


def hidden(parts, skip, whole=("shoes", "sash", "collar", "belt", "blouse")):
    """For each part, the vertices that nothing outside the figure can see.
    Views from straight below do not count, because nobody looks up a skirt or a trouser leg.
    Parts named in `whole` are kept, because walking and sitting uncover them."""
    from mathutils.bvhtree import BVHTree
    co, faces, at = [], [], 0
    for k, p in parts.items():
        if k in skip:
            continue
        co += [Vector(c) for c in p.co]
        faces += [tuple(v + at for v in f) for f in p.faces]
        at += len(p.co)
    tree = BVHTree.FromPolygons(co, faces)
    n = 26
    i = np.arange(n) + .5
    z = 1 - 2 * i / n
    a = math.pi * (1 + 5 ** .5) * i
    rays = [Vector(v) for v in np.stack([np.sqrt(1 - z * z) * np.cos(a), np.sqrt(1 - z * z) * np.sin(a), z], -1)]
    out = {}
    for k, p in parts.items():
        buried = np.zeros(len(p.co), bool)
        if k not in (*skip, *whole):
            for v, (c, m) in enumerate(zip(p.co, p.normals())):
                m = Vector(m)
                o = Vector(c) + m * .0012
                buried[v] = all(tree.ray_cast(o, r, 2.)[0] is not None for r in rays if r.dot(m) > .08 and r.z > -.55)
        out[k] = buried
    return out


def cull(part, buried, margin=2):
    """Remove buried faces, but keep a border that movement might uncover."""
    keep = ~buried
    e = part.edges()
    for _ in range(margin):
        grow = keep.copy()
        grow[e[:, 0]] |= keep[e[:, 1]]
        grow[e[:, 1]] |= keep[e[:, 0]]
        keep = grow
    return part.of_faces(part.name, [i for i, f in enumerate(part.faces) if any(keep[v] for v in f)])


def add(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def select(*obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[-1]


def weld(part, near=.004):
    """Simplifying a mesh pulls the layout apart by hairs. Close them, or it falls into shards."""
    at = {}
    uv = [[list(c) for c in f] for f in part.uv]
    for f, face in enumerate(part.faces):
        for k, v in enumerate(face):
            at.setdefault(v, []).append((f, k))
    for corners in at.values():
        todo = list(corners)
        while todo:
            first = np.array(uv[todo[0][0]][todo[0][1]])
            mine = [c for c in todo if np.abs(np.array(uv[c[0]][c[1]]) - first).max() < near]
            mean = np.mean([uv[f][k] for f, k in mine], 0)
            for f, k in mine:
                uv[f][k] = list(mean)
            todo = [c for c in todo if c not in mine]
    part.uv = [[tuple(c) for c in f] for f in uv]


def unwrap(parts, density, size):
    """One layout for all parts. Skin keeps the body's own seams, and cloth is cut by angle."""
    names = list(parts)
    for p in parts.values():
        if p.uv is not None:
            weld(p)
    co, faces, owner, at = [], [], [], 0
    for k, n in enumerate(names):
        p = parts[n]
        co.append(p.co)
        faces += [tuple(v + at for v in f) for f in p.faces]
        owner += [k] * len(p.faces)
        at += len(p.co)
    owner = np.array(owner)
    me = bpy.data.meshes.new("layout")
    me.from_pydata(np.vstack(co).tolist(), [], faces)
    layer = me.uv_layers.new(name="UVMap")
    flat = []
    for n in names:
        p = parts[n]
        flat += [c for f in p.uv for c in f] if p.uv is not None else [(0, 0)] * sum(len(f) for f in p.faces)
    layer.data.foreach_set("uv", np.array(flat, np.float32).ravel())
    ob = add(bpy.data.objects.new("layout", me))
    select(ob)
    own = np.array([parts[n].uv is not None for n in names])[owner]
    bpy.context.tool_settings.mesh_select_mode = (False, False, True)
    for polygons, op in ((~own, lambda: bpy.ops.uv.smart_project(angle_limit=math.radians(86), island_margin=.002)),
                         (np.ones(len(faces), bool), lambda: bpy.ops.uv.average_islands_scale())):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.object.mode_set(mode="OBJECT")
        me.polygons.foreach_set("select", polygons.tolist())
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.uv.select_all(action="SELECT")
        op()
        bpy.ops.object.mode_set(mode="OBJECT")
    # Give faces more of the texture than skirts: scale each island by its mean density.
    layer = me.uv_layers[0]
    uv = np.empty(len(me.loops) * 2, np.float32)
    layer.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    root = list(range(len(faces)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    seen = {}
    loops = [list(p.loop_indices) for p in me.polygons]
    for f, face in enumerate(faces):
        for v, l in zip(face, loops[f]):
            key = (v, round(float(uv[l, 0]), 5), round(float(uv[l, 1]), 5))
            if key in seen:
                root[find(f)] = find(seen[key])
            else:
                seen[key] = f
    groups = {}
    for f in range(len(faces)):
        groups.setdefault(find(f), []).append(f)
    centre = np.vstack(co)
    for rows in groups.values():
        want = np.mean([density(names[owner[f]], centre[list(faces[f])].mean(0)) for f in rows])
        ids = [l for f in rows for l in loops[f]]
        mid = uv[ids].mean(0)
        uv[ids] = mid + (uv[ids] - mid) * want
    layer.data.foreach_set("uv", uv.ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=3.0 / size, scale=True, shape_method="CONVEX")
    bpy.ops.object.mode_set(mode="OBJECT")
    layer = me.uv_layers[0]
    layer.data.foreach_get("uv", uv.ravel())
    out = np.empty(len(me.loops) * 2, np.float32)
    layer.data.foreach_get("uv", out)
    out = out.reshape(-1, 2)
    for k, n in enumerate(names):
        parts[n].uv = [[tuple(out[l]) for l in loops[f]] for f in np.nonzero(owner == k)[0]]
    count = {}
    for rows in groups.values():
        count[names[owner[rows[0]]]] = count.get(names[owner[rows[0]]], 0) + 1
    # No two faces may share a texel, or one shows in the other's place.
    print("layout:", count)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)


class Baker:
    def __init__(self, size):
        sc = bpy.context.scene
        sc.render.engine = "CYCLES"
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = d.type == "METAL"
        sc.cycles.device = "GPU"
        sc.cycles.use_denoising = False
        self.size = size

    def image(self, name):
        old = bpy.data.images.get(name)
        if old:
            bpy.data.images.remove(old)
        return bpy.data.images.new(name, self.size, self.size, alpha=True, float_buffer=True, is_data=True)

    def material(self, ob, image, attribute=None):
        mat = bpy.data.materials.new("bake")
        mat.use_nodes = True
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        nodes.active = node
        if attribute:
            src = nodes.new("ShaderNodeAttribute")
            src.attribute_name = attribute
            e = nodes.new("ShaderNodeEmission")
            links.new(src.outputs["Vector"], e.inputs[0])
            links.new(e.outputs[0], nodes["Material Output"].inputs[0])
        ob.data.materials.clear()
        ob.data.materials.append(mat)

    def run(self, kind, image, samples, **more):
        bpy.context.scene.cycles.samples = samples
        bpy.ops.object.bake(type=kind, margin=0, **more)
        px = np.empty(self.size * self.size * 4, np.float32)
        image.pixels.foreach_get(px)
        return px.reshape(self.size, self.size, 4)


def bake(low, high, size, apart=()):
    """Position, part number, normal, relief from the fine parts and contact shading, per texel."""
    b = Baker(size)
    names = list(low)
    obs = []
    for k, n in enumerate(names):
        me = low[n].mesh()
        co = low[n].co.astype(np.float32)
        nrm = low[n].normals().astype(np.float32)
        for name, data in (("where", co + 2), ("facing", nrm * .5 + .5), ("which", np.repeat(np.array([[k + 1, 0, 0]], np.float32), len(co), 0))):
            me.attributes.new(name, "FLOAT_VECTOR", "POINT").data.foreach_set("vector", data.ravel())
        obs.append(add(bpy.data.objects.new("low_" + n, me)))
    maps = {}
    for key in ("where", "facing", "which"):
        img = b.image(key)
        for o in obs:
            b.material(o, img, key)
        select(*obs)
        maps[key] = b.run("EMIT", img, 1)[..., :3].copy()
    # Emission may not be negative, so both were moved above zero.
    maps["where"] -= 2
    maps["facing"] = maps["facing"] * 2 - 1
    maps["id"] = np.rint(maps.pop("which")[..., 0]).astype(int)
    img = b.image("ao")
    for o, n in zip(obs, names):
        b.material(o, img)
        o.hide_render = False
    world = bpy.context.scene.world or bpy.data.worlds.new("w")
    bpy.context.scene.world = world
    world.light_settings.distance = .16
    # Hats and tools can be put away, so they cast no contact shade on the person.
    maps["ao"] = np.ones((size, size), np.float32)
    for group in ([n for n in names if n not in apart], [n for n in names if n in apart]):
        if group:
            for o, n in zip(obs, names):
                o.hide_render = n not in group
            select(*[o for o, n in zip(obs, names) if n in group])
            px = b.run("AO", img, 24 if QUICK else 160)[..., 0]
            mine = np.isin(maps["id"], [names.index(n) + 1 for n in group])
            maps["ao"][mine] = px[mine]
    img = b.image("relief")
    relief = np.zeros((size, size, 3), np.float32)
    relief[..., 2] = 1
    for o, n in zip(obs, names):
        b.material(o, img)
        o.hide_render = True
    for o, n in zip(obs, names):
        hi = add(bpy.data.objects.new("high", high[n].mesh()))
        o.hide_render = False
        select(hi, o)
        px = b.run("NORMAL", img, 1, use_selected_to_active=True, cage_extrusion=.012 if n not in ("skin", "eyes") else .005, max_ray_distance=.03)
        mine = (maps["id"] == names.index(n) + 1) & (px[..., 3] > .5)
        relief[mine] = px[mine][:, :3] * 2 - 1
        o.hide_render = True
        me = hi.data
        bpy.data.objects.remove(hi)
        bpy.data.meshes.remove(me)
    maps["relief"] = relief
    for o in obs:
        me = o.data
        bpy.data.objects.remove(o)
        bpy.data.meshes.remove(me)
    return maps, names


def overlaps(parts, maps, names):
    """Share of face centres whose texel was drawn by some other place on the figure."""
    size = maps["id"].shape[0]
    wrong, total = {}, 0
    for k, n in enumerate(names):
        p = parts[n]
        mid = np.array([np.mean(f, 0) for f in p.uv])
        co = np.array([p.co[list(f)].mean(0) for f in p.faces])
        i = (mid * size).astype(int).clip(0, size - 1)
        there = maps["where"][i[:, 1], i[:, 0]]
        known = maps["id"][i[:, 1], i[:, 0]] > 0
        off = known & (np.linalg.norm(there - co, axis=1) > .012)
        if off.any():
            wrong[n] = int(off.sum())
        total += len(co)
    return wrong, total


def spread(image, known, steps):
    """Carry island colours over their edges, so that distant mipmaps do not pick up the background."""
    image, known = image.copy(), known.copy()
    for _ in range(steps):
        total, count = np.zeros_like(image), np.zeros(known.shape, np.float32)
        for axis, by in ((0, 1), (0, -1), (1, 1), (1, -1)):
            k = np.roll(known, by, axis)
            total += np.roll(image, by, axis) * k[..., None]
            count += k
        new = ~known & (count > 0)
        image[new] = total[new] / count[new, None]
        known |= new
    if (~known).any():
        image[~known] = image[known].mean(0)
    return image


def save(name, rgba):
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True, is_data=True)
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(rgba.astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name + ".webp")
    img.file_format = "WEBP"
    img.save(quality=92)
    print(name, os.path.getsize(img.filepath_raw) // 1024, "KB")


def armature(figure, rig):
    data = bpy.data.armatures.new("Rig")
    ob = add(bpy.data.objects.new("Rig", data))
    select(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    for b in rig.order:
        e = data.edit_bones.new(b)
        head, tail = rig.rest[b]
        e.head, e.tail = head, tail
        if (e.tail - e.head).length < .004:
            e.tail = e.head + Vector((0, 0, .02))
        if rig.parents[b]:
            e.parent = data.edit_bones[rig.parents[b]]
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def animate(ob, rig, clip_names, lady):
    """Write each clip as one track. Bones keep their world pose, whatever their parents do."""
    sc = bpy.context.scene
    sc.render.fps = 30
    rest = {b.name: b.matrix_local.copy() for b in ob.data.bones}
    local_rest = {b: (rest[rig.parents[b]].inverted() @ rest[b]) if rig.parents[b] else rest[b] for b in rig.order}
    speeds = {}
    ob.animation_data_create()
    for pb in ob.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for name in clip_names:
        frames, count, speed = clips.sample(rig, name, lady)
        speeds[name] = dict(seconds=round(count / 30, 4), speed=speed)
        act = bpy.data.actions.new(name)
        ob.animation_data.action = act
        keys = {b: [] for b in rig.order}
        last = {}
        for D, P in frames + frames[:1]:
            world = {}
            for b in rig.order:
                m = Matrix(D[b].tolist()).to_4x4() @ rest[b].to_3x3().to_4x4()
                m.translation = Vector(P[b])
                world[b] = m
                up = world[rig.parents[b]] if rig.parents[b] else Matrix()
                basis = local_rest[b].inverted() @ up.inverted() @ m
                q = basis.to_quaternion()
                if b in last and last[b].dot(q) < 0:
                    q.negate()
                last[b] = q
                keys[b].append((*basis.translation, *q))
        for b, rows in keys.items():
            rows = np.array(rows)
            pb = ob.pose.bones[b]
            moves = np.ptp(rows[:, :3], 0).max() > 2e-4 or np.abs(rows[:, :3]).max() > 2e-4
            for path, first, n in (("location", 0, 3), ("rotation_quaternion", 3, 4)):
                if path == "location" and not moves:
                    continue
                for i in range(n):
                    fc = act.fcurve_ensure_for_datablock(ob, f'pose.bones["{b}"].{path}', index=i)
                    fc.keyframe_points.add(len(rows))
                    data = np.empty(len(rows) * 2)
                    data[::2], data[1::2] = np.arange(len(rows)), rows[:, first + i]
                    fc.keyframe_points.foreach_set("co", data)
                    for k in fc.keyframe_points:
                        k.interpolation = "LINEAR"
                    fc.update()
            assert pb
        track = ob.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, act)
        strip.name = name
        ob.animation_data.action = None
        track.mute = False
    return speeds


# Frames between kept keys. Slow clips need few, and Godot draws a smooth line between them.
KEEP = dict(stand=6, talk=3, sit=6, sit_read=4, lean_rail=6, work=2, walk=1)


def slim(path):
    """Rewrite the finished model with fewer and smaller keys: the movements are most of the file."""
    import struct
    raw = open(path, "rb").read()
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    blob = raw[28 + size:]
    kinds = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
    wide = dict(SCALAR=1, VEC2=2, VEC3=3, VEC4=4, MAT4=16)
    acc, views = doc["accessors"], doc["bufferViews"]

    def read(i):
        a = acc[i]
        v = views[a["bufferView"]]
        assert "byteStride" not in v
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, kinds[a["componentType"]], a["count"] * wide[a["type"]], at).reshape(a["count"], -1)
    data = {i: read(i) for i in range(len(acc))}
    new_acc, chunks, new_views, at = [], [], [], 0

    def put(values, like, **more):
        nonlocal at
        b = values.tobytes()
        b += b"\0" * (-len(b) % 4)
        view = dict(buffer=0, byteOffset=at, byteLength=len(b))
        if like and "target" in views[like["bufferView"]]:
            view["target"] = views[like["bufferView"]]["target"]
        new_views.append(view)
        chunks.append(b)
        at += len(b)
        new_acc.append({**{k: v for k, v in (like or {}).items() if k not in ("bufferView", "byteOffset", "count", "min", "max")},
                        **({"min": like["min"], "max": like["max"]} if like and "min" in like else {}), **more, "bufferView": len(new_views) - 1, "count": len(values)})
        return len(new_acc) - 1
    moved = {}

    def same(i):
        if i not in moved:
            moved[i] = put(data[i], acc[i])
        return moved[i]
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            prim["indices"] = same(prim["indices"])
            prim["attributes"] = {k: same(v) for k, v in prim["attributes"].items()}
    for skin in doc.get("skins", []):
        skin["inverseBindMatrices"] = same(skin["inverseBindMatrices"])
    worst, where = 0, None
    for anim in doc["animations"]:
        times, step = {}, KEEP.get(anim["name"], 1)
        for sm in anim["samplers"]:
            t, v = data[sm["input"]][:, 0], data[sm["output"]]
            n = len(t)
            if v.shape[1] == 4:      # The same turn has two signs. Keep to one, so that blending is safe
                flips = np.cumprod(np.r_[1, np.where((v[1:] * v[:-1]).sum(1) < 0, -1, 1)])
                v = v * flips[:, None].astype(np.float32)
            if n > 2 and step > 1:
                rows = np.unique(np.r_[np.arange(0, n - 1, step), n - 1])
                line = np.stack([np.interp(t, t[rows], v[rows, k]) for k in range(v.shape[1])], 1)
                if v.shape[1] == 4:
                    line /= np.linalg.norm(line, axis=1, keepdims=True)
                    off = 2 * np.arccos(np.clip(np.abs((line * v).sum(1)), 0, 1))
                    if off.max() > worst:
                        worst = float(off.max())
                        where = (anim["name"], round(float(t[off.argmax()]), 2)) + tuple(doc["nodes"][c["target"]["node"]]["name"] for c in anim["channels"] if anim["samplers"][c["sampler"]] is sm)
                t, v = t[rows], v[rows]
            key = t.tobytes()
            if key not in times:
                times[key] = put(t.astype(np.float32)[:, None], None, componentType=5126, type="SCALAR", min=[float(t.min())], max=[float(t.max())])
            sm["input"] = times[key]
            if v.shape[1] == 4:
                sm["output"] = put(np.rint(v.clip(-1, 1) * 32767).astype(np.int16), None, componentType=5122, normalized=True, type="VEC4")
            else:
                sm["output"] = put(v.astype(np.float32), None, componentType=5126, type="VEC3")
    doc["accessors"], doc["bufferViews"], doc["buffers"] = new_acc, new_views, [dict(byteLength=at)]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    body = b"".join(chunks)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(body)) + struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(body), 0x004E4942) + body)
    print(f"slimmed from {len(raw) // 1024} to {(28 + len(text) + len(body)) // 1024} KB, joints off by {math.degrees(worst):.2f} degrees at most, at {where}")


def cut_parts(parts, budgets, apart):
    """The fine and the drawn mesh of each part, without what others cover."""
    buried = hidden(parts, apart)
    high, low = {}, {}
    for k, p in parts.items():
        high[k] = cull(p, buried[k]) if buried[k].any() else p
        if k == "skin" and "shoes" in parts:   # Feet bend a little differently from boots, and would show through
            top = parts["shoes"].co[:, 2].max() - .035
            high[k] = high[k].of_faces(k, [i for i, f in enumerate(high[k].faces) if high[k].co[list(f)][:, 2].max() > top])
        if not high[k].faces:
            del high[k]
            continue
        low[k] = high[k].decimate(budgets[k])
        if k == "skin" and high[k].triangles() < 60000:
            high[k] = high[k].subdivide(1)
    return high, low


def build(figure, name, budgets, density, clip_names, lady, far=(6000, 1500), bare_only=False):
    """bare_only: make just <name>_bare.glb, the woman without her hat, for the finished <name>.glb and its textures."""
    started = time.time()
    size = 1024 if QUICK else 2048
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    parts = figure["parts"]
    tools = figure.get("tools", {"work": [k for k in parts if k in ("wood", "blade")]})
    held = [k for group in tools.values() for k in group]
    loose = figure.get("loose", {})       # Hats that come off: {label: parts}
    apart = held + [k for group in loose.values() for k in group]
    high, low = cut_parts(parts, budgets, apart)
    print("parts:", {k: (parts[k].triangles(), high[k].triangles(), p.triangles()) for k, p in low.items()}, f"{time.time() - started:.0f} s")
    unwrap(low, density, size)
    if bare_only:
        off = figure["takes_off"]
        same_layout(low, os.path.join(OUT, name + ".glb"))
        low["hair"] = tailor.hair_without_hat(low["hair"], off["hair"], off["scalp"], off["knot"])
        for k in off["hat"]:
            del low[k]
        print("bare:", {k: p.triangles() for k, p in low.items()}, sum(p.triangles() for k, p in low.items() if k not in held))
        export(figure, name, low, held, tools, {}, clip_names, lady, far, [("_bare", [k for k in low if k not in held])])
        return
    maps, names = bake(low, high, size, held + [k for g in loose.values() for k in g])
    print("faces drawn over by others: %s of %d" % overlaps(low, maps, names))
    print(f"baked {time.time() - started:.0f} s")
    colour, relief = paint.paint(maps, names, figure["marks"], name)
    known = maps["id"] > 0
    os.makedirs(OUT, exist_ok=True)
    save(name + "_color", spread(colour, known, 12))
    save(name + "_relief", spread(relief, known, 12))
    print(f"painted {time.time() - started:.0f} s")

    body = [k for k in low if k not in held]
    hats = [k for group in loose.values() for k in group]
    # One mesh for each distance, because Person expects just that. A hat that comes off gets a second
    # file, <name>_bare.glb, which shares the textures.
    models = [("", body)] + ([("_bare", [k for k in body if k not in hats])] if hats else [])
    rig, total, speeds, path = export(figure, name, low, held, tools, loose, clip_names, lady, far, models)
    height = float(max(p.co[:, 2].max() for k, p in low.items() if k in body) + rig.rise)
    info_path = os.path.join(OUT, "people.json")
    info = json.load(open(info_path)) if os.path.exists(info_path) else {}
    info[name] = dict(triangles=total, bones=len(rig.order), height=round(height, 3), clips=speeds, texture=size)
    json.dump(info, open(info_path, "w"), indent="\t", sort_keys=True)
    open(info_path, "a").write("\n")
    print(f"{name}: {total} triangles, {len(rig.order)} bones, {height:.3f} m, {os.path.getsize(path) // 1024} KB, {time.time() - started:.0f} s")


def same_layout(low, path):
    """Stop unless this build cut and laid out the parts just as the finished model did, whose textures it borrows."""
    known = set(list(bpy.data.objects))
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in known]
    me = next(o for o in new if o.type == "MESH" and "LOD0" in o.name).data
    there = np.empty(len(me.uv_layers[0].data) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", there)
    there = {tuple(q) for q in np.round(there.reshape(-1, 2) * 2048).astype(int)}
    near = lambda q: any((q[0] + i, q[1] + j) in there for i in (-1, 0, 1) for j in (-1, 0, 1))
    here = [tuple(q) for k in low if k != "book" for f in low[k].uv for q in np.round(np.array(f) * 2048).astype(int)]
    lost = sum(not near(q) for q in here)
    print(f"layout: {lost} of {len(here)} corners are not in {os.path.basename(path)}")
    assert lost < len(here) * .001, "This build differs from the finished figure, so its textures would not fit"
    for o in new:
        bpy.data.objects.remove(o)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)


def export(figure, name, low, held, tools, loose, clip_names, lady, far, models):
    """Rig, move and write each of the models: [(suffix, parts)]."""
    rig = clips.Rig(figure)
    arm = armature(figure, rig)
    mat = bpy.data.materials.new("person_" + name)
    total = {}
    body = [k for k in low if k not in held]
    sizes = {k: low[k].triangles() for k in body}
    whole = sum(sizes.values())
    speeds = None
    for suffix, wear in models:
        made_here = []
        for level, want in enumerate((None,) + tuple(far)):
            jobs = [(wear, f"LOD{level}")]
            if not level:
                jobs += [([k for k in group if k in low], "Tool" if clip == "work" else "Tool_" + clip) for clip, group in tools.items()]
            for group, label in jobs:
                if not group:
                    continue
                tool = "Tool" in label
                made = []
                for k in group:
                    p = low[k] if want is None else low[k].decimate(max(24, int(want * paint.FAR_SHARE.get(k, 1) * sizes[k] / whole)))
                    p = p.copy()
                    p.co[:, 2] += 0 if tool else rig.rise
                    made.append(limit_weights(p))
                p = join(name + "_" + label, made)
                ob = add(bpy.data.objects.new(p.name, p.mesh()))
                made_here.append(ob)
                ob.data.materials.append(mat)
                for b, w in p.weights.items():
                    vg = ob.vertex_groups.new(name=b)
                    for v in np.nonzero(w > 0)[0]:
                        vg.add([int(v)], float(w[v]), "REPLACE")
                ob.modifiers.new("Rig", "ARMATURE").object = arm
                ob.parent = arm
                if not suffix:
                    total["Tool" if tool else label] = p.triangles()
        speeds = speeds or animate(arm, rig, clip_names, lady)
        path = os.path.join(OUT, name + suffix + ".glb")
        select(arm, *made_here)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_animations=True,
                                  export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_optimize_animation_size=True,
                                  export_materials="EXPORT", export_image_format="NONE", export_skins=True, export_all_influences=False,
                                  export_tangents=False, export_apply=False)
        slim(path)
        for ob in made_here:
            me = ob.data
            bpy.data.objects.remove(ob)
            bpy.data.meshes.remove(me)
    return rig, total, speeds, path


def contact_shadow(size=128):
    """A soft dark patch for the floor under a figure (a decal in scripts/world/people/person.gd)."""
    a = (np.arange(size) + .5) / size * 2 - 1
    r = np.hypot(*np.meshgrid(a, a))
    px = np.zeros((size, size, 4), np.float32)
    px[..., 3] = 1 - smoothstep(.22, 1.0, r)
    img = bpy.data.images.new("contact_shadow", size, size, alpha=True, is_data=True)
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = os.path.join(OUT, "contact_shadow.png")
    img.file_format = "PNG"
    img.save()
