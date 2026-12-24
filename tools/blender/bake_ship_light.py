"""Bake the light around the ship into a 3D map: how much sky each place sees and from where,
sunlight and skylight bounced from teak and paint, and the lamps' light bounced at night.

blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_ship_light.py
Run it after changing the exterior, boat_deck_details, ship_detail, the deck lamps in
atmosphere_controller.gd or the sun. "-- --quick" makes a noisy preview; never commit one.

Every cell has six small white faces, one each way, which Cycles bakes. No ray sees them.
Layers follow the sheer, so that they lie along the decks. Writes assets/textures/
ship_light_{sky,sun,way}.png, read by assets/materials/ship_light.gdshaderinc, which holds
the same grid. x runs across a tile, z down it, and tiles go up the ship.
  sky: r mean, gba direction      the share of the sky's own light that arrives
  sun: rgb root of the mean / SUN_MOST, a the same at night / LAMP_MOST
  way: rgb direction of the sun's bounce, a height of the lamps' bounce
Cells that no light reaches are inside something. They take the light of the cells beside
them, and those further in are zero in every channel of "sky", which nothing may read.
"""
import math
import re
import sys
import time
from pathlib import Path

import bpy
from mathutils import Vector
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
QUICK = "--quick" in sys.argv
NX, NZ = 66, 453
DX, DZ = .45, .6
BANDS = [(0., 1.2, 7), (8.4, .3, 44), (21.6, 1., 9)]   # from, step, layers: finest where people walk
NY = sum(b[2] for b in BANDS)
ACROSS = 10
SUN_MOST, LAMP_MOST = 1.2, .5
# As the game has them: atmosphere_controller.gd, and its sky measured from sky_bake_panorama().
SUN_AZIMUTH, SUN_ELEVATION, DAY_SUN = 47., 24., 2.65
SUN_COLOUR = (1., .745, .479)
SKY, SEA = (.168, .225, .310), (.105, .155, .205)
LAMP_COLOUR = (1., .429, .138)
TEAK, WHITE = (.36, .25, .16), (.80, .79, .75)
PAINTS = {                                               # Finishes the game changes, in linear light
    "deck_planks": TEAK, "hull_black": (.006, .006, .007), "hull_red": (.155, .012, .008),
    "buff": (.318, .181, .057), "mast_buff": (.318, .181, .057), "crane_buff": (.318, .181, .057),
    "funnel_black": (.01, .01, .01), "casing_white": (.76, .75, .72),
}
WHITES = ("hull_white", "super_white", "house_white", "bridge_white", "ivory enamel", "detail_white",
          "fitting_white", "davit_paint")
WOODS = ("teak", "wood", "boat_trim", "mahogany", "oak")


def sheer(z):
    return 3.962 * (np.maximum(-z - 30, 0) / 104.53) ** 2 + 1.77 * (np.maximum(z - 50, 0) / 84.53) ** 2


def load_ship():
    for path in ("exterior/titanic_exterior", "props/boat_deck_details", "props/ship_detail"):
        bpy.ops.import_scene.gltf(filepath=str(ROOT / "assets/models" / (path + ".glb")))
    # A lamp's light starts inside its fitting, which would hold it in.
    for ob in list(bpy.data.objects):
        if ob.name.startswith(("LampPost", "CeilingLamp", "LampGlasses", "BulkheadLamp")):
            bpy.data.objects.remove(ob)
    for mat in bpy.data.materials:
        name = mat.name.lower().split(".")[0]
        old = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if mat.node_tree else None
        colour = tuple(old.inputs["Base Color"].default_value[:3]) if old else (.5, .5, .5)
        if name in PAINTS:
            colour = PAINTS[name]
        elif name in WHITES:
            colour = WHITE
        elif any(w in name for w in WOODS):
            colour = (.22, .13, .075)
        clear = name in ("windowglass", "instrumentglass")
        if "glass" in name or "window" in name and "frame" not in name:
            colour = (.03, .035, .04)
        lit = name.startswith("nightglow") and "masthead" not in name
        mat.use_nodes = True
        tree = mat.node_tree
        tree.nodes.clear()
        out = tree.nodes.new("ShaderNodeOutputMaterial")
        shader = tree.nodes.new("ShaderNodeBsdfTransparent" if clear else "ShaderNodeBsdfDiffuse")
        if not clear:
            shader.inputs["Color"].default_value = (*colour, 1)
        tree.links.new(shader.outputs[0], out.inputs["Surface"])
        mat["lit"] = lit
    glaze_promenade()


def glaze_promenade():
    """The model's screen round the forward promenade is a blank plate with windows laid on it.
    Here the plate lets through what those windows would, or the deck behind it would be black."""
    def pane(name, share):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        tree = mat.node_tree
        tree.nodes.clear()
        clear, out = tree.nodes.new("ShaderNodeBsdfTransparent"), tree.nodes.new("ShaderNodeOutputMaterial")
        clear.inputs["Color"].default_value = (share, share, share, 1)
        tree.links.new(clear.outputs[0], out.inputs["Surface"])
        return mat
    # Half the light in all, through two plates.
    plate, laid = pane("screen plate", .7), pane("screen window", 1.)
    count = 0
    for ob in bpy.data.objects:
        if ob.type != "MESH" or not ob.name.startswith("Superstructure"):
            continue
        names = [m.name.lower().split(".")[0] if m else "" for m in ob.data.materials]
        ob.data.materials.append(plate)
        ob.data.materials.append(laid)
        for face in ob.data.polygons:
            name = names[face.material_index]
            solid = name in ("super_inside", "super_white")
            if not solid and "window" not in name:
                continue
            at = ob.matrix_world @ face.center
            if abs(at.x) > 12.6 and 14.7 < at.z - sheer(-at.y) < 17.45 and 19 < at.y < 78 and abs((ob.matrix_world.to_3x3() @ face.normal).z) < .5:
                face.material_index = len(names) + (0 if solid else 1)
                count += solid
    print(f"open promenade panes: {count} faces")
    assert count > 0


def lamps():
    """The lamps of deck_lamps.gd, read from the script so that they cannot drift apart."""
    text = (ROOT / "scripts/world/deck_lamps.gd").read_text()
    found = []
    for row in re.findall(r"^\t\[(POST|BOWL|WALL|GLOW), (BOTH|\[-?1\]), ([\d.]+), ([\d.]+), ([\d.]+), [\d.]+, (\[.+?\])(?:, (\w+))?", text, re.M):
        kind, sides, x, y, energy, along, facing = row
        for side in [-1, 1] if sides == "BOTH" else eval(sides):
            # Which way the lamp shines, as the script turns it, or None for all round.
            out = {"OUT": (side, 0, 0), "FORWARD": (0, 0, -1), "AFT": (0, 0, 1)}.get(facing, (0, 0, 0))
            way = (out[0], -1, out[2]) if kind in ("BOWL", "WALL") else None
            found += [((float(x) * side, float(y), z), float(energy), way) for z in eval(along)]
    assert len(found) > 80, len(found)
    return found


def cells_mesh():
    """All faces of all cells in one mesh: six blocks of one atlas, each with NY*NZ*NX pixels."""
    xs = np.arange(NX + 1) * DX - NX * DX / 2
    zs = np.arange(NZ + 1) * DZ - NZ * DZ / 2
    xm, zm = (xs[1:] + xs[:-1]) / 2, (zs[1:] + zs[:-1]) / 2
    ym = np.concatenate([lo + (np.arange(n) + .5) * d for lo, d, n in BANDS])
    edge = np.cumsum([0] + [b[2] for b in BANDS])
    wide = NX * 40                                       # atlas width in pixels
    verts, uvs, at, blocks = [], [], 0, []
    done_v, done_u = [], []

    def quads(p, q):                                     # p: n,4,3 in Godot axes; q: n,4,2 pixels
        verts.append(p)
        uvs.append(q)

    for axis in range(3):
        for sign in (1, -1):
            # Strips of (slice, along): each block is packed as tiles, `down` pixels tall.
            slices, w, h = ((NX, NY, NZ), (NY, NX, NZ), (NZ, NX, NY))[axis]
            per = wide // w
            rows = -(-slices // per)
            blocks.append((axis, sign, at, per, w, h))
            for s in range(slices):
                ox, oy = (s % per) * w, at + (s // per) * h
                if axis == 2:
                    z = zm[s]
                    for (lo, d, n), e in zip(BANDS, edge):
                        y0, y1 = lo + sheer(z), lo + d * n + sheer(z)
                        p = np.array([[xs[0], y0, z], [xs[-1], y0, z], [xs[-1], y1, z], [xs[0], y1, z]])
                        q = np.array([[0, e], [w, e], [w, e + n], [0, e + n]]) + (ox, oy)
                        quads(p[None], q[None])
                    continue
                k = np.arange(NZ)
                za, zb = zs[:-1], zs[1:]
                if axis == 1:
                    a, b = np.full(NZ, xs[0]), np.full(NZ, xs[-1])
                    ya, yb = ym[s] + sheer(za), ym[s] + sheer(zb)
                    p = np.stack([np.stack(c, -1) for c in ((a, ya, za), (b, ya, za), (b, yb, zb), (a, yb, zb))], 1)
                    q = np.stack([np.stack(c, -1) for c in ((0 * k, k), (0 * k + w, k), (0 * k + w, k + 1), (0 * k, k + 1))], 1)
                    quads(p, q + np.array([ox, oy]))
                else:
                    x = np.full(NZ, xm[s])
                    for (lo, d, n), e in zip(BANDS, edge):
                        hi = lo + d * n
                        p = np.stack([np.stack(c, -1) for c in ((x, lo + sheer(za), za), (x, hi + sheer(za), za),
                                                                (x, hi + sheer(zb), zb), (x, lo + sheer(zb), zb))], 1)
                        q = np.stack([np.stack(c, -1) for c in ((0 * k + e, k), (0 * k + e + n, k), (0 * k + e + n, k + 1), (0 * k + e, k + 1))], 1)
                        quads(p, q + np.array([ox, oy]))
            # Turn every face of the block the way it should look.
            for i in range(len(verts)):
                p = verts[i]
                if np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])[0, axis] * sign < 0:
                    verts[i], uvs[i] = p[:, ::-1], uvs[i][:, ::-1]
            done_v.extend(verts)
            done_u.extend(uvs)
            verts.clear()
            uvs.clear()
            at += rows * h
    tall = at
    p, q = np.concatenate(done_v).reshape(-1, 3), np.concatenate(done_u).reshape(-1, 2)
    n = len(p) // 4
    me = bpy.data.meshes.new("cells")
    me.vertices.add(len(p))
    me.vertices.foreach_set("co", np.column_stack([p[:, 0], -p[:, 2], p[:, 1]]).astype(np.float32).ravel())
    me.loops.add(len(p))
    me.loops.foreach_set("vertex_index", np.arange(len(p), dtype=np.int32))
    me.polygons.add(n)
    me.polygons.foreach_set("loop_start", np.arange(0, len(p), 4, dtype=np.int32))
    me.update(calc_edges=True)
    me.uv_layers.new(name="uv").data.foreach_set("uv", (q / (wide, tall)).astype(np.float32).ravel())
    ob = bpy.data.objects.new("cells", me)
    bpy.context.collection.objects.link(ob)
    for ray in ("camera", "diffuse", "glossy", "transmission", "volume_scatter", "shadow"):
        setattr(ob, "visible_" + ray, False)
    return ob, blocks, wide, tall


def world(upper, lower):
    w = bpy.data.worlds.new("sky")
    bpy.context.scene.world = w
    w.use_nodes = True
    t = w.node_tree
    t.nodes.clear()
    geo, split = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeSeparateXYZ")
    span, mix = t.nodes.new("ShaderNodeMapRange"), t.nodes.new("ShaderNodeMixRGB")
    back, out = t.nodes.new("ShaderNodeBackground"), t.nodes.new("ShaderNodeOutputWorld")
    span.inputs["From Min"].default_value, span.inputs["From Max"].default_value = .02, -.02   # Incoming points back
    mix.inputs[1].default_value, mix.inputs[2].default_value = (*lower, 1), (*upper, 1)
    t.links.new(geo.outputs["Incoming"], split.inputs[0])
    t.links.new(split.outputs["Z"], span.inputs["Value"])
    t.links.new(span.outputs[0], mix.inputs[0])
    t.links.new(mix.outputs[0], back.inputs["Color"])
    t.links.new(back.outputs[0], out.inputs["Surface"])


def bake(ob, blocks, wide, tall, parts, bounces, samples):
    """Six numbers for every cell and colour: [axis, sign] -> y, z, x, rgb."""
    scene = bpy.context.scene
    scene.cycles.samples = 12 if QUICK else samples
    scene.cycles.max_bounces = scene.cycles.diffuse_bounces = bounces
    img = bpy.data.images.new("bake", wide, tall, float_buffer=True, is_data=True)
    mat = ob.data.materials[0]
    node = mat.node_tree.nodes["target"]
    node.image = img
    mat.node_tree.nodes.active = node
    started = time.time()
    bpy.ops.object.bake(type="DIFFUSE", pass_filter=parts, margin=0, use_clear=True)
    px = np.empty(wide * tall * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(tall, wide, 4)[..., :3]
    bpy.data.images.remove(img)
    out = np.empty((3, 2, NY, NZ, NX, 3), np.float32)
    for axis, sign, at, per, w, h in blocks:
        slices = (NX, NY, NZ)[axis]
        got = np.stack([px[at + (s // per) * h:at + (s // per) * h + h, (s % per) * w:(s % per) * w + w] for s in range(slices)])
        got = got.transpose(((2, 1, 0, 3), (0, 1, 2, 3), (1, 0, 2, 3))[axis])
        out[axis, 0 if sign > 0 else 1] = got
    print(f"  baked in {time.time() - started:.0f} s, mean {out.mean():.4f}")
    return out


def split(six):
    """Mean and direction, so that light on a surface facing n is mean + direction . n."""
    return six.mean((0, 1)), np.stack([(six[a, 0] - six[a, 1]) / 2 for a in range(3)], -1)


def fill(fields, good):
    """Cells inside things take the mean of the cells beside them that light does reach."""
    known = good.copy()
    for _ in range(3):
        total = [np.zeros_like(f) for f in fields]
        count = np.zeros(known.shape, np.float32)
        for axis in range(3):
            for step in (1, -1):
                near = np.roll(known, step, axis)
                edge = [slice(None)] * 3
                edge[axis] = 0 if step > 0 else -1
                near[tuple(edge)] = False
                count += near
                for t, f in zip(total, fields):
                    t += np.roll(f, step, axis) * near.reshape(near.shape + (1,) * (f.ndim - 3))
        new = ~known & (count > 0)
        for t, f in zip(total, fields):
            f[new] = t[new] / count[new].reshape((-1,) + (1,) * (f.ndim - 3))
        known |= new
    for f in fields:
        f[~known] = 0
    return known


def write(name, data):
    """y, z, x, 4 in 0..1 to one picture of tiles, first layer top left."""
    rows = [np.concatenate(list(data[r * ACROSS:(r + 1) * ACROSS]), 1) for r in range(NY // ACROSS)]
    img = np.concatenate(rows)
    b = bpy.data.images.new(name, img.shape[1], img.shape[0], alpha=True, is_data=True)
    b.alpha_mode = "CHANNEL_PACKED"
    b.pixels.foreach_set(img[::-1].clip(0, 1).astype(np.float32).ravel())
    path = ROOT / "assets/textures" / f"ship_light_{name}.png"
    b.filepath_raw, b.file_format = str(path), "PNG"
    b.save()
    print(f"{path.name}: {path.stat().st_size / 1e6:.1f} MB")


def main():
    started = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    load_ship()
    ob, blocks, wide, tall = cells_mesh()
    white = bpy.data.materials.new("cells")
    white.use_nodes = True
    tree = white.node_tree
    tree.nodes.clear()
    diffuse, out, target = (tree.nodes.new(n) for n in ("ShaderNodeBsdfDiffuse", "ShaderNodeOutputMaterial", "ShaderNodeTexImage"))
    diffuse.inputs["Color"].default_value = (1, 1, 1, 1)
    target.name = "target"
    tree.links.new(diffuse.outputs[0], out.inputs["Surface"])
    ob.data.materials.append(white)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "METAL"
    prefs.get_devices()
    for device in prefs.devices:
        device.use = device.type == "METAL"
    scene.cycles.device = "GPU"
    scene.cycles.use_denoising = False
    scene.cycles.sample_clamp_indirect = 4
    scene.cycles.transparent_max_bounces = 8
    scene.render.bake.use_selected_to_active = False
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    print(f"ready after {time.time() - started:.0f} s: {NX} x {NY} x {NZ} cells, atlas {wide} x {tall}")

    world((1, 1, 1), (1, 1, 1))
    sky, sky_way = split(bake(ob, blocks, wide, tall, {"DIRECT"}, 0, 192)[..., 0])

    world(SKY, SEA)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = DAY_SUN * math.pi
    sun.data.color = SUN_COLOUR
    sun.data.angle = .01
    sun.rotation_euler = (math.radians(90 - SUN_ELEVATION), 0, math.radians(SUN_AZIMUTH))
    scene.collection.objects.link(sun)
    day, day_way = split(bake(ob, blocks, wide, tall, {"INDIRECT"}, 4, 256))
    bpy.data.objects.remove(sun)

    world((0, 0, 0), (0, 0, 0))
    for place, energy, way in lamps():
        lamp = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "SPOT" if way else "POINT"))
        if way:
            lamp.data.spot_size, lamp.data.spot_blend = math.radians(158), .8
            lamp.rotation_euler = Vector((way[0], -way[2], way[1])).to_track_quat("-Z", "Y").to_euler()
        lamp.data.energy = energy * 4 * math.pi ** 2
        lamp.data.shadow_soft_size = .1
        lamp.location = (place[0], -place[2], place[1])
        scene.collection.objects.link(lamp)
    for mat in bpy.data.materials:
        if mat.get("lit"):
            tree = mat.node_tree
            glow = tree.nodes.new("ShaderNodeEmission")
            glow.inputs["Color"].default_value = (*LAMP_COLOUR, 1)
            glow.inputs["Strength"].default_value = .25
            tree.links.new(glow.outputs[0], next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
    night, night_way = split(bake(ob, blocks, wide, tall, {"INDIRECT"}, 2, 256)[..., 0])

    good = (sky > .025) | (day.max(-1) > .04)
    fields = [sky, sky_way, day, day_way, night, night_way]
    known = fill(fields, good)
    # Noise only: a light blur that inner cells take no part in.
    for f in fields:
        for axis in range(3):
            w = known.reshape(known.shape + (1,) * (f.ndim - 3)).astype(np.float32)
            top = 2 * f * w + np.roll(f * w, 1, axis) + np.roll(f * w, -1, axis)
            low = 2 * w + np.roll(w, 1, axis) + np.roll(w, -1, axis)
            f[...] = np.where(w > 0, top / np.maximum(low, 1), 0)
    print(f"open {good.mean():.2f}, filled {(known & ~good).mean():.3f}, inside {(~known).mean():.2f}")
    luma = np.array([.2126, .7152, .0722], np.float32)
    way = (day_way * luma[:, None]).sum(-2) / np.maximum((day * luma).sum(-1), 1e-3)[..., None]
    lift = night_way[..., 1] / np.maximum(night, 1e-3)
    inside = ~known
    first = np.concatenate([sky[..., None].clip(1 / 255, 1), sky_way * .5 + .5], -1)
    first[inside] = 0
    write("sky", first)
    write("sun", np.concatenate([np.sqrt(day.clip(0) / SUN_MOST), np.sqrt(night.clip(0) / LAMP_MOST)[..., None]], -1))
    second = np.concatenate([way * .5 + .5, lift[..., None] * .5 + .5], -1)
    second[inside] = .5
    write("way", second)
    seen = known & (sky < .98)
    print("day 99.9%%: %.2f, night 99.9%%: %.2f" % (np.quantile(day[seen], .999), np.quantile(night[seen], .999)))
    print(f"done in {time.time() - started:.0f} s")


main()
