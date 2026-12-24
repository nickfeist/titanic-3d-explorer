"""What people need to be seen from one metre, for finished figures that must not change.

export BLENDER_USER_RESOURCES=...   (see README.md)
blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_close.py [-- names]

Cuts and lays out each figure as build_people.py did, stops if that no longer fits the finished
model, and writes to assets/models/people/close/:
  <figure>.png   r: kind of stuff (see KINDS), g: metres across the texture / 4,
                 b: nearness of the hairline, a: how thin the flesh is (ears, fingers, nose)
  faces.json     where the eyes, mouth, nose and hair are, in the model's own metres
  fine_skin.png, fine_cloth.png   small repeating reliefs; rg slope, b height
"""
import json
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_people  # noqa: E402
import finish  # noqa: E402
import mpfb_body  # noqa: E402
import paint  # noqa: E402

OUT = os.path.join(finish.OUT, "close")
SIZE = 1024
ALL = ("woman", "fireman", "first_class_man", "second_class_man", "third_class_man", "steward", "officer", "second_class_woman",
       "third_class_woman", "girl", "first_class_woman_2", "second_class_woman_2", "third_class_woman_2")
# The same numbers are in person.gdshader.
KINDS = dict(plain=0, skin=1, eyes=2, hair=3, wool=4, linen=5, silk=6, felt=7, straw=8, leather=9)
STUFF = dict(skin="skin", eyes="eyes", hair="hair", moustache="hair", bodice="wool", skirt="wool", overskirt="wool", tunic="wool", jacket="wool",
             lapel="wool", trousers="wool", cap="wool", blouse="linen", front="linen", collar="linen", cuffs="linen", frill="linen", stockings="linen",
             singlet="linen", scarf="linen", apron="linen", sash="silk", tie="silk", ribbon="silk", hatband="silk", bow="silk", felt="felt", hat="straw",
             shoes="leather", belt="leather", peak="leather")
OWN = dict(steward=dict(jacket="linen", lapel="linen"), first_class_woman_2=dict(bow="plain"))


def ungodot(p, rise):
    """Blender's metres to those of the finished model."""
    return [round(float(v), 5) for v in (p[0], p[2] + rise, -p[1])]


def islands(p):
    """Metres to a whole texture width, for each face, one value for each island of the layout."""
    root = list(range(len(p.faces)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    seen = {}
    for f, corners in enumerate(p.uv):
        for c in corners:
            key = (round(c[0], 5), round(c[1], 5))
            if key in seen:
                root[find(f)] = find(seen[key])
            else:
                seen[key] = f
    real, flat = np.zeros(len(p.faces)), np.zeros(len(p.faces))
    for f, (face, corners) in enumerate(zip(p.faces, p.uv)):
        k, co, uv = find(f), p.co[list(face)], np.array(corners)
        for i in range(1, len(face) - 1):
            real[k] += np.linalg.norm(np.cross(co[i] - co[0], co[i + 1] - co[0])) / 2
            a, b = uv[i] - uv[0], uv[i + 1] - uv[0]
            flat[k] += abs(a[0] * b[1] - a[1] * b[0]) / 2
    return [float(np.sqrt(real[find(f)] / max(flat[find(f)], 1e-12))) for f in range(len(p.faces))]


def draw(low):
    """Part number, place and scale for each texel."""
    which = np.zeros((SIZE, SIZE), int)
    where = np.zeros((SIZE, SIZE, 3), np.float32)
    scale = np.zeros((SIZE, SIZE), np.float32)
    for k, p in enumerate(low.values()):
        wide = islands(p)
        for f, (face, corners) in enumerate(zip(p.faces, p.uv)):
            uv, co = np.array(corners) * SIZE - .5, p.co[list(face)]
            for i in range(1, len(face) - 1):
                t, c = uv[[0, i, i + 1]], co[[0, i, i + 1]]
                lo, hi = np.floor(t.min(0)).astype(int).clip(0, SIZE - 1), np.ceil(t.max(0)).astype(int).clip(0, SIZE - 1)
                x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
                a, b = t[1] - t[0], t[2] - t[0]
                area = a[0] * b[1] - a[1] * b[0]
                if abs(area) < 1e-9:
                    continue
                qx, qy = x - t[0][0], y - t[0][1]
                u, v = (qx * b[1] - qy * b[0]) / area, (qy * a[0] - qx * a[1]) / area
                on = (u > -.02) & (v > -.02) & (u + v < 1.02)
                r, s = y[on], x[on]
                which[r, s] = k + 1
                where[r, s] = c[0] + u[on][:, None] * (c[1] - c[0]) + v[on][:, None] * (c[2] - c[0])
                scale[r, s] = wide[f]
    return which, where, scale


def lids(skin, eye, r):
    """Height in degrees of the upper and lower lid's edge, seen from the eye's centre, across the opening."""
    tree, rows = skin.tree(), []
    for az in range(-50, 51, 10):
        shut = []
        for el in range(-60, 61, 2):
            a, e = np.radians(az), np.radians(el)
            way = Vector((np.sin(a) * np.cos(e), np.cos(a) * np.cos(e), np.sin(e)))
            hit = tree.ray_cast(Vector(eye.tolist()) + way * r * .9, way, .012)
            shut.append(hit[0] is not None)
        mid = min((k for k in range(len(shut)) if not shut[k]), key=lambda k: abs(k - 28), default=None)
        if mid is None:
            rows.append((0, 0))
            continue
        hi = next((k for k in range(mid, len(shut)) if shut[k]), len(shut))
        lo = next((k for k in range(mid, -1, -1) if shut[k]), -1)
        rows.append((hi * 2 - 61, lo * 2 - 59))
    return rows


def close(name):
    figure, budget, _ = build_people.figure_of(name)
    parts, marks = figure["parts"], figure["marks"]
    tools = figure.get("tools", {"work": [k for k in parts if k in ("wood", "blade")]})
    held = [k for group in tools.values() for k in group]
    apart = held + [k for group in figure.get("loose", {}).values() for k in group]
    _, low = finish.cut_parts(parts, budget, apart)
    eye = marks["eye"]

    def density(part, at):
        if part == "eyes":
            return 2.6
        if part == "skin":
            return 2.3 if at[2] > eye - .13 else 1.05
        return build_people.DENSITY.get(part, .9)
    finish.unwrap(low, density, 2048)
    finish.same_layout({k: p for k, p in low.items() if k not in held}, os.path.join(finish.OUT, name + ".glb"))

    names = list(low)
    which, where, scale = draw(low)
    out = np.zeros((SIZE, SIZE, 4), np.float32)
    kind = np.array([0] + [KINDS[{**STUFF, **OWN.get(name, {})}.get(n, "plain")] for n in names])
    print(name, "stuff:", {n: int(k) for n, k in zip(names, kind[1:])})
    out[..., 0] = kind[which] * 16 / 255
    out[..., 1] = np.clip(scale / 4, 0, 1)
    for n in ("skin", "hair"):
        on = which == names.index(n) + 1
        p = where[on]
        near = np.zeros(len(p), np.float32)
        head = p[:, 2] > eye - .13
        d = paint.distance(p[head], low["hair" if n == "skin" else "skin"], .02)
        near[head] = np.clip(1 - d / (.016 if n == "skin" else .010), 0, 1)
        out[on, 2] = near
        if n == "skin":
            thin = .85 * paint.smoothstep(.006, .001, paint.distance(p, marks["ears"], .01)) * (np.abs(p[:, 0]) > .055)
            thin = np.maximum(thin, .7 * paint.smoothstep(.034, .010, paint.distance(p, marks["nails"], .04)))
            thin = np.maximum(thin, .35 * paint.smoothstep(.020, .006, np.linalg.norm(p - marks["nose"], axis=1)))
            out[on, 3] = thin
    known = which > 0
    for _ in range(4):       # Over the edges of the islands, whole values only
        for axis, by in ((0, 1), (0, -1), (1, 1), (1, -1)):
            there = np.roll(known, by, axis) & ~known
            out[there] = np.roll(out, by, axis)[there]
            known = known | there
    save(name, out)

    style, rise = paint.STYLE[name], float(figure.get("rise", 0))
    eyes = [np.array(e) for e in marks["eyes"]]
    co = parts["eyes"].co
    r = float(np.median(np.linalg.norm(co[co[:, 0] < 0] - eyes[0], axis=1)))
    rows = lids(parts["skin"], eyes[1], r)
    print(name, "eye radius %.4f painted %.4f" % (r, marks.get("eye_radius", .0147)), "lids", rows)
    lips = marks["lips"].co
    # The edges of the lids as curves across the opening, in radians: a + b * x + c * x * x, x outwards.
    span = [(np.radians(az), hi, lo) for az, (hi, lo) in zip(range(-50, 51, 10), rows) if -40 <= az <= 40 and -14 < hi < 30 and lo > -30]
    fit = [[round(float(v), 4) for v in np.polyfit([q[0] for q in span], np.radians([q[k] for q in span]), 2)[::-1]] for k in (1, 2)]
    face = dict(eyes=[ungodot(e, rise) for e in eyes], radius=round(r, 5), mouth=ungodot((0, lips[:, 1].max(), marks["mouth"]), rise),
                mouth_wide=round(float(np.abs(lips[:, 0]).max()), 5), nose=ungodot(marks["nose"], rise), hair_pole=ungodot(marks["hair_pole"], 0),
                upper=fit[0], lower=fit[1], hair=[round(c / 255, 3) for c in style["hair"]], iris=[round(c / 255, 3) for c in style["iris"]], skin=[round(c / 255, 3) for c in style["skin"]],
                skirt=figure.get("skirt") is not None)
    path = os.path.join(OUT, "faces.json")
    table = json.load(open(path)) if os.path.exists(path) else {}
    table[name] = face
    json.dump(table, open(path, "w"), indent="\t", sort_keys=True)
    open(path, "a").write("\n")


def save(name, rgba):
    img = bpy.data.images.new(name, rgba.shape[1], rgba.shape[0], alpha=True, is_data=True)
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(rgba.astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()


def relief(name, h, strength):
    dx, dy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    lo, hi = np.percentile(h, 1), np.percentile(h, 99)
    save(name, np.stack([(.5 - dx).clip(0, 1), (.5 - dy).clip(0, 1), ((h - lo) / (hi - lo)).clip(0, 1), np.ones_like(h)], -1))


def soft(n, rng, sigma):
    """Noise that repeats at its edges."""
    f = np.fft.fftfreq(n)
    fall = np.exp(-(f[:, None] ** 2 + f[None] ** 2) * sigma ** 2 * 2 * np.pi ** 2)
    h = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * fall).real
    return h / h.std()


def fine():
    n, rng = 256, np.random.default_rng(12)
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    # Skin: pores of uneven size and depth among soft folds.
    h = soft(n, rng, 5) * .30 + soft(n, rng, 2.2) * .22
    for px, py, r, deep in zip(rng.uniform(0, n, 700), rng.uniform(0, n, 700), rng.uniform(1.6, 3.0, 700), rng.uniform(.4, 1.3, 700)):
        dx, dy = (x - px + n / 2) % n - n / 2, (y - py + n / 2) % n - n / 2
        h -= deep * np.exp(-(dx ** 2 + dy ** 2) / r ** 2)
    relief("fine_skin", h, .22)
    # Cloth: a plain weave of uneven threads, with loose fibres.
    k = 20
    wide = 1 + .25 * soft(n, rng, 9)
    u, v = x * k / n + .10 * soft(n, rng, 7), y * k / n + .10 * soft(n, rng, 7)
    warp, weft = np.abs(np.sin(np.pi * u)) ** .7, np.abs(np.sin(np.pi * v)) ** .7
    over = (np.floor(u) + np.floor(v)) % 2
    h = np.where(over > .5, warp * (.55 + .45 * weft), weft * (.55 + .45 * warp)) * wide + .16 * soft(n, rng, 1.2)
    relief("fine_cloth", h, .55)


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    assert mpfb_body.available(), "MPFB is needed. See tools/blender/people/README.md"
    os.makedirs(OUT, exist_ok=True)
    fine()
    for name in words or ALL:
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        close(name)


if __name__ == "__main__":
    main()
