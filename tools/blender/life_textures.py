"""Patterns and printed matter for the everyday props. build_life_props.py runs this
with "-- --prints". It writes to assets/models/props/life/:

  life_prints.webp   newspaper, letters, playing cards, book pages, labels and toy letters
  life_tartan.webp   a travelling-rug check, not any clan's
  life_hide.webp     relief of grained leather
  life_wear.webp     uneven colour from handling
  life_rope.webp and life_rope_normal.webp   one lay of three-strand rope

Evidence: every pattern and print is a design for this project. The newspaper has general
headings and lines of dashes for text. It has no title of a real paper, no date and no news.
Letters are scribble, and labels only name what is inside.
"""
import math
import os
import random

import bpy
import numpy as np

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models", "props", "life"))
FACES = [("A", "spade"), ("7", "heart"), ("10", "diamond"), ("4", "club"), ("9", "spade"), ("2", "heart"), ("8", "club"), ("5", "diamond"),
         ("3", "spade"), ("6", "heart"), ("7", "club")]
# (left, bottom, right, top) of each piece of the sheet
SHEET = {"front": (0, .26, .5, 1), "inner": (.5, .26, 1, 1), "letter": (0, 0, .17, .26), "envelope": (.17, .13, .36, .26),
         "postcard": (.17, 0, .36, .13), "pages": (.36, 0, .52, .26), "leaves": (.84, .18, .90, .26), "tobacco": (.90, .16, 1, .26),
         "label": (.84, .11, .90, .17), "back": (.77, .11, .82, .18)}
SHEET.update({f"card{i}": (.52 + .05 * (i % 6), .185 - .075 * (i // 6), .57 + .05 * (i % 6), .255 - .075 * (i // 6)) for i in range(11)})
SHEET.update({f"block{c}": (.52 + .062 * i, .035, .58 + .062 * i, .095) for i, c in enumerate("ABCDEF")})
IMPORT = open(os.path.join(OUT, "..", "..", "..", "textures", "linen_normal.png.import")).read()


def save(name, px):
    """px is (height, width, 3), top row last, in the values that the file should hold."""
    h, w = px.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False, is_data=True)
    rgba = np.ones((h, w, 4), np.float32)
    rgba[..., :3] = px.clip(0, 1)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw, img.file_format = os.path.join(OUT, name + ".webp"), "WEBP"
    img.save(quality=92)
    keep_import(name)


def keep_import(name):
    """The settings that the project's other tiling pictures use, with mipmaps."""
    path = os.path.join(OUT, name + ".webp.import")
    if not os.path.exists(path):
        params = IMPORT[IMPORT.index("[params]"):]
        with open(path, "w") as f:
            f.write(f'[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/models/props/life/{name}.webp"\n\n{params}')


def noise(n, low, high, seed, tilt=1.0):
    """Tiling noise with features between `low` and `high` cycles across."""
    rng = np.random.default_rng(seed)
    f = np.fft.fftfreq(n) * n
    r = np.hypot(*np.meshgrid(f, f))
    keep = np.where((r >= low) & (r <= high), 1 / np.maximum(r, 1) ** tilt, 0)
    out = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) * keep).real
    return out / out.std()


def relief(height, depth):
    dx, dy = np.roll(height, -1, 1) - np.roll(height, 1, 1), np.roll(height, -1, 0) - np.roll(height, 1, 0)
    n = np.dstack([-dx * depth, -dy * depth, np.ones_like(height)])
    return n / np.linalg.norm(n, axis=2, keepdims=True) * .5 + .5


def hexed(code):
    return np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def patterns():
    n = 512
    # Grained hide: small cells with soft creases between them.
    rng = np.random.default_rng(5)
    pts = rng.random((900, 2)) * n
    y, x = np.mgrid[0:n, 0:n]
    near = np.full((2, n, n), 1e9)
    for px, py in pts:
        d = np.hypot((x - px + n / 2) % n - n / 2, (y - py + n / 2) % n - n / 2)
        near = np.where(d < near[0], np.stack([d, near[0]]), np.where(d < near[1], np.stack([near[0], d]), near))
    cells = np.clip((near[1] - near[0]) / 7, 0, 1) ** .6
    save("life_hide", relief(cells * 1.6 + .25 * noise(n, 20, 120, 6), .8))
    blotch = .5 * noise(n, 2, 14, 8, .8) + .4 * noise(n, 10, 60, 9, .6) + .3 * noise(n, 60, 200, 10, .2)
    scratch = np.zeros((n, n))
    for _ in range(90):
        a, length, u, v = rng.uniform(-.5, .5) + rng.choice([0, 1.4]), rng.uniform(15, 90), *rng.uniform(0, n, 2)
        t = np.arange(0, length, .5)
        scratch[(v + t * math.sin(a)).astype(int) % n, (u + t * math.cos(a)).astype(int) % n] += rng.uniform(.4, 1.2)
    save("life_wear", np.repeat((.5 + .13 * (blotch + scratch))[..., None], 3, 2))

    # A check of green, navy and two fine lines, woven in twill.
    c = np.arange(n) / n
    sett = np.array([hexed("26392c")] * n)
    for a, b, code in ((.10, .32, "1c2436"), (.18, .24, "26392c"), (.50, .515, "b9a25a"), (.60, .82, "1c2436"), (.69, .705, "8d2c24"), (.725, .74, "8d2c24")):
        sett[(c >= a) & (c < b)] = hexed(code)
    twill = ((x + y) // 3 % 2)[..., None]
    cloth = np.where(twill == 0, sett[None], sett[:, None]) * (1 + .09 * noise(n, 40, 250, 11, 0))[..., None]
    save("life_tartan", cloth)

    # One lay of rope: u runs along it, v goes round. Three strands cross the tile.
    n = 256
    y, x = np.mgrid[0:n, 0:n] / n
    strand = (3 * y + 3 * x) % 1
    height = np.sqrt(np.clip(1 - (2 * strand - 1) ** 2, 0, 1))
    yarn = np.sin(math.tau * (strand * 5 - 6 * x + 3 * y))
    save("life_rope_normal", relief(height * 13 + .55 * yarn, .35))
    tone = (.42 + .58 * height ** .7) * (1 + .10 * yarn + .07 * noise(n, 8, 100, 12, .3))
    save("life_rope", tone[..., None] * hexed("c8ad7c"))


def prints():
    """Draw the sheet as flat shapes and render it straight down."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc, mats, level, rng = bpy.context.scene, {}, [0.0], random.Random(1912)

    def show(data, code):
        if code not in mats:
            m = mats[code] = bpy.data.materials.new(code)
            m.use_nodes = True
            m.node_tree.nodes.clear()
            e, out = m.node_tree.nodes.new("ShaderNodeEmission"), m.node_tree.nodes.new("ShaderNodeOutputMaterial")
            e.inputs[0].default_value = (*[c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in hexed(code)], 1)
            m.node_tree.links.new(e.outputs[0], out.inputs[0])
        level[0] += .0002
        data.materials.append(mats[code])
        obj = bpy.data.objects.new("Ink", data)
        obj.location.z = level[0]
        sc.collection.objects.link(obj)
        return obj

    class Page:
        """Draws in a page of width 1 from its lower left."""

        def __init__(self, key, paper):
            u0, v0, u1, v1 = SHEET[key]
            self.x, self.y, self.w, self.h = u0 * 2, v0 * 2, (u1 - u0) * 2, (v1 - v0) / (u1 - u0)
            self.bars(paper, [(0, 0, 1, self.h)])

        def shapes(self, code, outlines):
            verts, faces = [], []
            for pts in outlines:
                faces.append(tuple(range(len(verts), len(verts) + len(pts))))
                verts += [(self.x + a * self.w, self.y + b * self.w, 0) for a, b in pts]
            mesh = bpy.data.meshes.new("Shapes")
            mesh.from_pydata(verts, [], faces)
            show(mesh, code)

        def bars(self, code, boxes):
            self.shapes(code, [((a, b), (c, b), (c, d), (a, d)) for a, b, c, d in boxes])

        def disc(self, code, a, b, r, n=36):
            self.shapes(code, [[(a + r * math.cos(i * math.tau / n), b + r * math.sin(i * math.tau / n)) for i in range(n)]])

        def text(self, code, body, a, b, size, weight=0.0, turn=0.0):
            c = bpy.data.curves.new("Text", "FONT")
            c.body, c.align_x, c.align_y, c.size, c.offset = body, "CENTER", "CENTER", size * self.w, weight * self.w
            obj = show(c, code)
            obj.location.x, obj.location.y, obj.rotation_euler.z = self.x + a * self.w, self.y + b * self.w, turn

        def stroke(self, code, lines, w):
            quads = []
            for pts in lines:
                for (a, b), (c, d) in zip(pts, pts[1:]):
                    n = math.hypot(c - a, d - b) or 1
                    s, t = -(d - b) / n * w / 2, (c - a) / n * w / 2
                    quads.append(((a - s, b - t), (c - s, d - t), (c + s, d + t), (a + s, b + t)))
            self.shapes(code, quads)

        def words(self, code, a, b, c, d, size, gap=1.75, last=.6):
            """Set text: dashes as long as words, in justified lines from d down to b."""
            out, y, line = [], d - size, 0
            end = rng.randint(4, 11)
            while y > b:
                stop, x = c, a
                line += 1
                if line == end:
                    stop, line, end = a + (c - a) * rng.uniform(.3, last + .2), 0, rng.randint(4, 11)
                if line == 1:
                    x += size * 1.4
                while x < stop - size:
                    w = min(size * rng.uniform(.8, 4.2), stop - x)
                    out.append((x, y, x + w, y + size * .58))
                    x += w + size * .45
                y -= size * gap
            self.bars(code, out)

        def hand(self, code, a, b, length, size):
            """A line of writing that means nothing: loops of uneven height in words."""
            x, lines = a, []
            while x < a + length:
                word, pts, tall = min(rng.uniform(1.5, 6.5) * size, a + length - x), [], rng.random()
                for i in range(int(word / size * 14)):
                    t = i / 14
                    k = 1 + (.9 if math.sin(t * 2.3 + tall * 9) > .82 else 0) - (.0 if math.sin(t * 1.7 + tall * 5) < .88 else 1.9)
                    pts.append((x + size * (t + .20 * math.sin(t * math.tau * 1.3)), b + size * .33 * k * (1 + math.sin(t * math.tau * 1.3 + 1))
                                + size * .05 * math.sin(x * 40)))
                lines.append(pts)
                x += word + size * .8
            self.stroke(code, lines, size * .115)

    black, grey, buff = "2b2620", "5d564a", "d9d1ba"
    p = Page("front", buff)
    p.text(black, "THE NEWS", .5, p.h - .110, .125, .003)
    p.bars(black, [(.04, p.h - .200, .96, p.h - .196), (.04, p.h - .240, .96, p.h - .237)])
    p.text(grey, "MORNING  EDITION", .5, p.h - .219, .022)
    cols, top = 6, p.h - .262
    wide = .92 / cols
    heads = {0: "SHIPPING", 1: "WEATHER", 2: "PARLIAMENT", 3: "TRADE", 4: "SPORT", 5: "LETTERS"}
    p.bars(grey, [(.04 + wide * i - .0007, .03, .04 + wide * i + .0007, top) for i in range(1, cols)])
    for i in range(cols):
        a, b = .04 + wide * i + .007, .04 + wide * (i + 1) - .007
        y = top
        while y > .12:
            tall = rng.uniform(.26, .55)
            low = max(.03, y - tall)
            if y == top:
                p.text(black, heads[i], (a + b) / 2, y - .016, .023, .0004)
            else:
                p.words(black, a + .012, y - .024, b - .012, y - .002, .0085, 1.4)
            p.words(grey, a, low + .02, b, y - .036, .0056)
            p.bars(grey, [((a + b) / 2 - .02, low + .008, (a + b) / 2 + .02, low + .0095)])
            y = low
    # Inside: small advertisements in boxes, with a plain drawing in some.
    p = Page("inner", buff)
    p.text(black, "NOTICES  AND  ADVERTISEMENTS", .5, p.h - .035, .030, .0004)
    p.bars(black, [(.04, p.h - .058, .96, p.h - .056)])
    names = ["TEA", "SOAP", "HATS", "BOOTS", "COCOA", "PIANOS", "TRUNKS", "GLOVES", "TO LET", "WANTED", "LAMPS", "SEEDS", "UMBRELLAS", "TOBACCO", "TOYS", "RUGS"]
    for i in range(4):
        y, a, b = p.h - .066, .04 + .23 * i, .04 + .23 * (i + 1)
        while y > .10:
            low = max(.03, y - rng.uniform(.13, .30))
            p.bars(black, [(a + .004, low, b - .004, low + .0012), (a + .004, y - .0012, b - .004, y), (a + .004, low, a + .0052, y), (b - .0052, low, b - .004, y)])
            p.text(black, names.pop() if names else "FOR SALE", (a + b) / 2, y - .026, .030, .0006)
            p.words(grey, a + .014, low + .008, b - .014, y - .048, .0062)
            y = low - .006

    p = Page("letter", "e4dcc6")
    ink = "27304a"
    p.hand(ink, .58, p.h - .13, .32, .042)
    p.hand(ink, .08, p.h - .24, .34, .042)
    for i in range(12):
        p.hand(ink, .08 + (.08 if i == 0 else 0), p.h - .34 - i * .083, .80 if i % 5 != 4 else .45, .038)
    p.hand(ink, .52, .10, .34, .048)
    p = Page("envelope", "ddd2b6")
    for i, (a, w) in enumerate(((.26, .44), (.32, .40), (.40, .30))):
        p.hand(ink, a, .40 - i * .105, w, .060)
    p.bars("7d3030", [(.84, .48, .94, .62)])      # A stamp with no country or portrait
    p.bars("c9a79a", [(.852, .494, .928, .606)])
    p.disc("7d3030", .89, .55, .034)
    p.stroke("3a3733", [[(.80 + .055 * math.cos(t), .53 + .055 * math.sin(t)) for t in [i * math.tau / 30 for i in range(31)]],
                        *[[(.62 + .02 * i, .50 + .02 * j + .006 * math.sin(i * 2)) for i in range(8)] for j in range(3)]], .004)

    # A headland and a sailing boat, of nowhere in particular.
    p = Page("postcard", "e6dec9")
    p.bars("a9bcb8", [(.03, .33, .97, p.h - .03)])
    p.bars("d8cfae", [(.03, .33, .97, .43)])
    p.shapes("6d7f78", [[(.03, .33), (.55, .33), (.40, .40), (.30, .47), (.18, .52), (.03, .55)]])
    p.bars("47676b", [(.03, .03, .97, .335)])
    p.bars("7f9a98", [(.05 + .31 * (i % 3), .06 + .027 * i, .27 + .33 * (i % 3), .065 + .027 * i) for i in range(9)])
    p.shapes("33302b", [[(.62, .22), (.82, .22), (.85, .26), (.59, .26)]])
    p.shapes("ece5d2", [[(.715, .27), (.83, .28), (.715, .54)], [(.700, .27), (.700, .50), (.61, .28)]])

    p = Page("pages", "e2dac4")
    for row in range(2):              # The two pages of an open book, one above the other
        y = row * p.h / 2
        p.words("4b453c", .12, y + .09, .88, y + p.h / 2 - .09, .0165, 1.95)
        p.text("4b453c", str(116 + row), .5, y + .05, .028)
    p = Page("leaves", "d2c6a6")
    p.bars("ad9f80", [(0, y, 1, y + .008) for y in [i * p.h / 44 + rng.uniform(0, .015) for i in range(44)]])

    red, ivory = "9c2b22", "e9e3d2"
    pips = {"A": [(.5, .5)], "2": [(.5, .2), (.5, .8)], "3": [(.5, .2), (.5, .5), (.5, .8)]}
    four = [(.3, .2), (.7, .2), (.3, .8), (.7, .8)]
    six = four + [(.3, .5), (.7, .5)]
    nine = [(a, b) for a in (.3, .7) for b in (.2, .4, .6, .8)]
    pips.update({"4": four, "5": four + [(.5, .5)], "6": six, "7": six + [(.5, .65)], "8": six + [(.5, .65), (.5, .35)],
                 "9": nine + [(.5, .5)], "10": nine + [(.5, .7), (.5, .3)]})

    def suit(p, kind, a, b, r, up=1):
        code = red if kind in ("heart", "diamond") else "24211e"
        if kind == "diamond":
            p.shapes(code, [[(a - r * .78, b), (a, b - r), (a + r * .78, b), (a, b + r)]])
            return
        if kind == "club":
            for dx, dy in ((0, .45), (-.48, -.22), (.48, -.22)):
                p.disc(code, a + dx * r, b + dy * r * up, r * .46, 20)
        else:
            flip = up if kind == "heart" else -up
            p.shapes(code, [[(a + r * .058 * 16 * math.sin(t) ** 3, b + r * .062 * flip * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)))
                             for t in [i * math.tau / 40 for i in range(40)]]])
        if kind != "heart":
            p.shapes(code, [[(a - r * .30, b - r * up), (a + r * .30, b - r * up), (a, b + r * .2 * up)][::up]])

    for i, (rank, kind) in enumerate(FACES):
        p = Page(f"card{i}", ivory)
        code = red if kind in ("heart", "diamond") else "24211e"
        for a, b in pips[rank]:
            suit(p, kind, a, b * p.h, .22 if rank == "A" else .092, 1 if b >= .5 else -1)
        for a, b, turn in ((.12, p.h - .12, 0), (.88, .12, math.pi)):
            p.text(code, rank, a, b, .17, .002, turn)
            suit(p, kind, a, b + (-.15 if not turn else .15), .055, -1 if turn else 1)
    p = Page("back", ivory)
    p.bars("7c2a26", [(.08, .08, .92, p.h - .08)])
    p.stroke(ivory, [[(.08 + .84 * t, .08 + (p.h - .16) * s) for t, s in ((max(0, k), max(0, -k)), (min(1, 1 + k), min(1, 1 - k)))] for k in [i / 9 for i in range(-8, 9)]], .011)
    p.stroke(ivory, [[(.92 - .84 * t, .08 + (p.h - .16) * s) for t, s in ((max(0, k), max(0, -k)), (min(1, 1 + k), min(1, 1 - k)))] for k in [i / 9 for i in range(-8, 9)]], .011)

    p = Page("tobacco", "2f4a37")
    for r, code in ((.49, "c7a55a"), (.46, "2f4a37"), (.33, "c7a55a"), (.31, "e3d8b8")):
        p.disc(code, .5, .5, r, 60)
    p.text("2b2620", "TOBACCO", .5, .5, .112, .003)
    p = Page("label", "e0d6bb")
    p.bars("7c2a26", [(.05, .05, .95, .09), (.05, p.h - .09, .95, p.h - .05), (.05, .05, .09, p.h - .05), (.91, .05, .95, p.h - .05)])
    p.text("2b2620", "CABIN", .5, .5, .24, .006)
    for c, code in zip("ABCDEF", ("8c2f25", "2d4f77", "37603a", "b0842c", "8c2f25", "2d4f77")):
        p = Page("block" + c, "d8c296")
        p.bars(code, [(.06, .06, .94, .10), (.06, .90, .94, .94), (.06, .06, .10, .94), (.90, .06, .94, .94)])
        p.text(code, c, .5, .49, .78, .012)

    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    cam.data.type, cam.data.ortho_scale, cam.location = "ORTHO", 2.0, (1, 1, 5)
    sc.collection.objects.link(cam)
    sc.camera, sc.render.engine = cam, "CYCLES"
    sc.cycles.device, sc.cycles.samples, sc.cycles.use_denoising = "CPU", 16, False
    sc.render.resolution_x = sc.render.resolution_y = 2048
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode, sc.render.image_settings.quality = "WEBP", "RGB", 88
    sc.render.filepath = os.path.join(OUT, "life_prints.webp")
    bpy.ops.render.render(write_still=True)
    keep_import("life_prints")


def draw():
    patterns()
    prints()
    print("[life_textures] Done", flush=True)
