"""Paint for the cast that is not the first woman or the fireman: tailored cloth, linen, uniform and hats.

A figure's style (in men.py and women.py) names its colours. Colours are 0 to 255, as on screen.
"""
import math

import numpy as np

import paint
from paint import Painter, distance, mix, rgb, tone
from part import fbm, noise, smoothstep

ZERO = lambda p: np.zeros(len(p), np.float32)


class CastPainter(Painter):
    def cloth(self, p, colour, weave="serge", seed=0):
        """Wool cloth: serge, tweed, stripe or check. Woven detail stays coarse enough to see at a metre."""
        c = np.tile(rgb(*colour), (len(p), 1)) * tone(p, .08, .05, 101 + seed)[:, None]
        h = .00016 * noise(p, (.0018, .0018, .0030), 103)
        if weave == "tweed":
            fleck = noise(p, .0020, 104 + seed)
            c = c * (.80 + .40 * fleck)[:, None]
            c = mix(c, c * rgb(1.32, 1.12, .82), smoothstep(.72, .86, noise(p, .0038, 105)) * .8)
            h = h + .0003 * fleck
        elif weave == "stripe":
            a = np.arctan2(p[:, 1] - self.m["neck"][1], p[:, 0])
            run = np.where(np.abs(p[:, 0]) > .19, p[:, 1], a * .15)
            knees = np.array(self.m["knees"])
            leg = knees[(p[:, 0] > 0).astype(int)]
            run = np.where(seed == 3, np.arctan2(p[:, 1] - leg[:, 1], (p[:, 0] - leg[:, 0])) * .080, run)      # Down each leg
            c = mix(c, c * 1.55 + 14, smoothstep(.0011, .0004, np.abs((run + .006) % .012 - .006)) * .55)
        elif weave == "check":
            line = lambda v, gap: smoothstep(.0040, .0028, np.abs((v + gap / 2) % gap - gap / 2))
            c = mix(c, c * 1.35 + 10, line(p[:, 2], .034) * .45)
            c = mix(c, c * 1.35 + 10, line(p[:, 0] + p[:, 1] * .7, .034) * .45)
            c = c * tone(p, .0022, .09, 106, 2)[:, None]
        else:
            c = c * tone(p, .0022, .06, 107, 2)[:, None]
        if self.s.get("worn"):
            c = mix(c, c * .72 + rgb(24, 20, 16), smoothstep(.52, .74, fbm(p, (.07, .07, .10), 3, 108)) * self.s["worn"])
        return c, np.full(len(p), self.s.get("rough_cloth", .88), np.float32), h

    @staticmethod
    def line(d, wide):
        return smoothstep(wide, wide * .35, np.abs(d))

    def seam(self, c, h, d, where=1., wide=.0016, dark=.62, deep=.0006):
        s = self.line(d, wide) * where
        return mix(c, c * dark, s), h - deep * s

    # --- Coats ---
    def jacket(self, p, n):
        m, s = self.m, self.s
        c, rough, h = self.cloth(p, s["cloth"], s.get("weave", "serge"))
        x, y, z = p.T
        body = (np.abs(x) < .24 * m["size"]) & (m["sleeve"](p) < -.20)
        fore = (y > m["neck"][1]) & body
        c, h = self.seam(c, h, x - m["edge"], fore * (z < m["button"] + .01), .0032, .50, .0010)      # The front edge
        w = m["size"]
        for side in (-1, 1):       # Hip pockets with flaps, and one breast pocket on the figure's left
            u, v = x * side, z - m["waist"] + .045 * w
            inside = (u > .070 * w) * (u < .185 * w)
            if s.get("pockets", True):
                c, h = self.seam(c, h, v, fore * inside, .0018, .50, .0012)
                c, h = self.seam(c, h, v + .046 * w, fore * inside, .0016, .60, .0012)
                for e in (.070 * w, .185 * w):
                    c, h = self.seam(c, h, u - e, fore * (v < 0) * (v > -.046 * w), .0014, .66)
        if s.get("breast", True):
            u, v = -x, z - (m["neck"][2] - .165 * w) - .10 * (-x - .10)
            c, h = self.seam(c, h, v, fore * (u > .070 * w) * (u < .150 * w), .0020, .52, .0010)
            c, h = self.seam(c, h, v + .018 * w, fore * (u > .070 * w) * (u < .150 * w), .0014, .66)
        c, h = self.seam(c, h, x, (y < m["neck"][1]) * body, .0014, .70)                                  # Back seam
        away = m["sleeve"](p)
        on = away > -.25
        c, h = self.seam(c, h, away + .10 * w, on, .0013, .72)
        if "lace" in s:           # Stripes of rank round the cuff
            for k in range(s.get("stripes", 1)):
                band = smoothstep(.0068, .0060, np.abs(away + .085 * w + .020 * k)) * on
                c = mix(c, rgb(*s["lace"]) * (.9 + .2 * noise(p, .0016, 111))[:, None], band)
                rough = rough + (s.get("lace_rough", .45) - rough) * band
                h = h + .0010 * band
        return c, rough, h, ZERO(p)

    def lapel(self, p, n):
        c, rough, h = self.cloth(p, self.s.get("lapel", self.s["cloth"]), self.s.get("weave", "serge"), 7)
        return c, rough, h, ZERO(p)

    def front(self, p, n):
        """Shirt, and the waistcoat that shows below the tie."""
        m, s = self.m, self.s
        x, y, z = p.T
        c = np.tile(rgb(*s["shirt"]), (len(p), 1)) * tone(p, .03, .03, 121)[:, None]
        h = .0001 * noise(p, .0012, 122)
        if s.get("shirt_stripe"):
            c = mix(c, rgb(*s["shirt_stripe"]), smoothstep(.0016, .0008, np.abs((x + .005) % .010 - .005)) * .7)
        c, h = self.seam(c, h, np.abs(x) - .013, 1., .0010, .80)
        rough = np.full(len(p), .74, np.float32)
        if s.get("waistcoat"):
            edge = m["vest"] + 1.55 * np.abs(x)
            on = smoothstep(.001, -.001, z - edge)
            v, r2, h2 = self.cloth(p, s["waistcoat"], s.get("vest_weave", s.get("weave", "serge")), 11)
            v, h2 = self.seam(v, h2, z - edge + .004, 1., .0014, .70)
            v, h2 = self.seam(v, h2, x - .012, 1., .0018, .50, .0010)
            gap = .046 * m["size"]
            k = np.round((z - m["vest"] + .022) / gap)
            r = np.hypot(x, z - m["vest"] + .022 - k * gap)
            button = smoothstep(.0062, .0054, r) * (k <= 0)
            v = mix(v, rgb(*s.get("vest_button", (30, 26, 24))), button)
            h2 = h2 + .0016 * button
            c, rough, h = mix(c, v, on), rough * (1 - on) + r2 * on, h * (1 - on) + h2 * on
        return c, rough, h, ZERO(p)

    def linen(self, p, colour):
        c = np.tile(rgb(*colour), (len(p), 1)) * tone(p, .02, .025, 125)[:, None]
        return c, np.full(len(p), .50, np.float32), .00006 * noise(p, .0012, 126), ZERO(p)

    def collar(self, p, n):
        if self.s.get("yoke") == "lace":
            c, thread = self.lace(p, np.arctan2(p[:, 1] - self.m["neck"][1], p[:, 0]) * .062, p[:, 2])
            return c, np.full(len(p), .85, np.float32), .0003 * thread, ZERO(p)
        return self.linen(p, self.s.get("collar", (232, 229, 220)))

    def cuffs(self, p, n):
        return self.linen(p, self.s.get("cuff", self.s.get("collar", (228, 225, 216))))

    def tie(self, p, n):
        s = self.s
        c = np.tile(rgb(*s["tie"]), (len(p), 1)) * tone(p, .010, .10, 131)[:, None]
        if s.get("tie_stripe"):
            c = mix(c, rgb(*s["tie_stripe"]), smoothstep(.0026, .0018, np.abs((p[:, 0] + p[:, 2] + .008) % .016 - .008)) * .8)
        return c, np.full(len(p), .50, np.float32), .0004 * noise(p, (.003, .003, .010), 132), ZERO(p)

    def buttons(self, p, n):
        s = self.s
        c = np.tile(rgb(*s.get("buttons", (34, 28, 25))), (len(p), 1)) * tone(p, .004, .12, 133)[:, None]
        return c, np.full(len(p), s.get("button_rough", .40), np.float32), ZERO(p), ZERO(p)

    def trousers(self, p, n):
        m, s = self.m, self.s
        c, rough, h = self.cloth(p, s.get("trouser", s["cloth"]), s.get("trouser_weave", s.get("weave", "serge")), 3)
        x, y, z = p.T
        knee = m["knees"][0]
        if s.get("crease", True):   # A pressed fold down the front of each leg
            mid = np.minimum(np.abs(x - m["knees"][0][0]), np.abs(x - m["knees"][1][0]))
            press = np.exp(-(mid / .0040) ** 2) * (z < m["waist"] - .16) * (np.abs(n[:, 1]) > .5)
            c, h = mix(c, c * 1.18, press * .5), h + .0016 * press
        c, h = self.seam(c, h, y - knee[1] + .02, np.abs(n[:, 0]) > .75, .0014, .68)
        c, h = self.seam(c, h, x - .010, (z < m["waist"]) * (z > m["waist"] - .16) * (n[:, 1] > .2), .0014, .60)
        c = mix(c, c * .80, smoothstep(m["ankle"] + .03, m["ankle"] - .05, z) * .5)
        return c, rough, h, ZERO(p)

    # --- Women's and children's clothes ---
    def blouse(self, p, n):
        m, s = self.m, self.s
        c, rough, h = self.cloth(p, s["dress"], "check" if s.get("pattern") == "check" else "serge", 31)
        x, y, z = p.T
        w = m["size"]
        if s.get("pattern") == "stripe":
            run = np.where(np.abs(x) > .17 * w, y, x)
            c = mix(c, rgb(*s["line"]), smoothstep(.0017, .0009, np.abs((run + .007) % .014 - .007)) * .55)
        fore = y > m["neck"][1]
        if s.get("yoke"):       # A pale yoke with a braided edge
            edge = (z - (m["neck"][2] - .085 * w)) * .9
            on = smoothstep(-.0005, .0008, edge) * (np.abs(x) < .115 * w)
            pale = self.lace(p, np.where(np.abs(n[:, 0]) > .7, y, x), z)[0] if s["yoke"] == "lace" else rgb(*s["collar"]) * tone(p, .003, .04, 32, 2)[:, None]
            c = mix(c, pale, on)
            c, h = self.seam(c, h, edge, np.abs(x) < .118 * w, .0040, .55, -.0008)
        else:
            c, h = self.seam(c, h, np.abs(x) - .013, fore, .0012, .74)
            gap = .050 * w
            k = np.round((z - m["waist"]) / gap)
            r = np.hypot(x, z - m["waist"] - k * gap)
            button = smoothstep(.0052, .0046, r) * fore
            c, h = mix(c, rgb(214, 206, 190), button), h + .0014 * button
        away = m["sleeve"](p)
        cuff = smoothstep(-.052 * w, -.050 * w, away)
        c = mix(c, rgb(*s["collar"]) * tone(p, .01, .03, 33)[:, None] if s.get("yoke") else c * 1.03, cuff)
        c, h = self.seam(c, h, away + .052 * w, away > -.2, .0016, .60, .0009)
        return c, rough, h, ZERO(p)

    def skirt(self, p, n):
        m, s = self.m, self.s
        c, rough, h = self.cloth(p, s["skirt"], s.get("skirt_weave", "serge"), 41)
        for k in range(2):
            c, h = self.seam(c, h, p[:, 2] - m["hem"] - .030 - .012 * k, 1., .0016, .66)
        c = mix(c, c * rgb(.84, .82, .80), smoothstep(m["hem"] + .05, m["hem"], p[:, 2]) * .5)
        if "apron" in s:       # A plain apron, tied at the waist
            x, away = np.abs(p[:, 0]), m["hem"] + .10
            on = smoothstep(.001, -.001, np.maximum(x - .170 - .05 * (m["waist"] - p[:, 2]), away - p[:, 2])) * (p[:, 1] > m["neck"][1] + .02)
            linen = np.tile(rgb(*s["apron"]), (len(p), 1)) * tone(p, .05, .05, 45)[:, None] * tone(p, .0022, .05, 46, 2)[:, None]
            linen, _ = self.seam(linen, h, p[:, 2] - away - .022, 1., .0016, .72)
            c, h = mix(c, linen, on), h + .0012 * on
        return c, rough, h, ZERO(p)

    def tunic(self, p, n):
        """The upper skirt, with a border worked in silk along its hem."""
        c, rough, h = self.cloth(p, self.s["tunic"], "serge", 47)
        up = p[:, 2] - self.m["tunic"]
        run = np.arctan2(p[:, 1] - self.m["neck"][1], p[:, 0]) * .19
        stem = np.abs(up - .032 - .009 * np.sin(run * math.pi / .028)) < .0022
        leaf = np.hypot((run + .014) % .028 - .014, (up - .032) * .8) < .0052
        on = np.maximum.reduce([stem * 1., leaf * 1., self.line(up - .012, .0030), self.line(up - .052, .0030)])
        return mix(c, rgb(*self.s["border"]), on * .9), rough - .25 * on, h + .0006 * on, ZERO(p)

    def belt(self, p, n):
        c = np.tile(rgb(*self.s["belt"]), (len(p), 1)) * tone(p, .02, .12, 42)[:, None]
        x, z = np.abs(p[:, 0]), np.abs(p[:, 2] - self.m["waist"])
        if not self.s.get("buckle", True):
            return c, np.full(len(p), .60, np.float32), .0010 * noise(p, (.09, .09, .0055), 48), ZERO(p)
        box = np.maximum(x / .019, z / .0150)
        on = smoothstep(1.02, .98, box) * smoothstep(.68, .74, box) * (n[:, 1] > .3)
        return mix(c, rgb(156, 140, 104), on), .50 - .2 * on, .0012 * on, ZERO(p)

    def bow(self, p, n):
        c = np.tile(rgb(*self.s["bow"]), (len(p), 1)) * tone(p, .012, .08, 43)[:, None]
        return c, np.full(len(p), .50, np.float32), .0004 * noise(p, (.003, .003, .012), 44), ZERO(p)

    def stockings(self, p, n):
        rib = .5 + .5 * np.sin(np.arctan2(p[:, 1], np.abs(p[:, 0]) - abs(self.m["knees"][0][0])) * 60)
        c = np.tile(rgb(*self.s["stocking"]), (len(p), 1)) * (.88 + .16 * rib)[:, None]
        return c, np.full(len(p), .90, np.float32), .0002 * rib, ZERO(p)

    # --- Hats ---
    def felt(self, p, n):
        c = np.tile(rgb(*self.s["hat"]), (len(p), 1)) * tone(p, .0024, .07, 141, 2)[:, None] * tone(p, .05, .05, 142)[:, None]
        return c, np.full(len(p), self.s.get("hat_rough", .74), np.float32), .00010 * noise(p, .0016, 143), ZERO(p)

    def straw(self, p, n):
        """Plaited straw, sewn in rounds."""
        centre, turn, _ = self.m["hat"]
        q = (p - centre) @ turn
        r = np.hypot(q[:, 0], q[:, 1])
        run = np.where((q[:, 2] > .02) & (r < .125), q[:, 2] + (.13 - r) * .8, r)
        braid = np.abs(np.sin(run * math.pi / .0060)) ** .6
        plait = .5 + .5 * np.sin(np.arctan2(q[:, 1], q[:, 0]) * 240 + np.floor(run / .0060) * math.pi)
        c = np.tile(rgb(*self.s["hat"]), (len(p), 1)) * (.70 + .30 * braid + .12 * plait)[:, None] * tone(p, .05, .06, 144)[:, None]
        return c, np.full(len(p), .62, np.float32), .0009 * braid + .0002 * plait, ZERO(p)

    def hatband(self, p, n):
        c = np.tile(rgb(*self.s.get("band", (24, 22, 22))), (len(p), 1)) * tone(p, .012, .10, 145)[:, None]
        rib = .5 + .5 * np.sin(p[:, 2] * math.pi * 2 / .0030)
        return c * (.94 + .10 * rib)[:, None], np.full(len(p), .46, np.float32), .00012 * rib, ZERO(p)

    def cap(self, p, n):
        s = self.s
        if s.get("uniform"):
            c, rough, h = self.cloth(p, s["hat"], "serge", 21)
            return c, rough, h, ZERO(p)
        c, rough, h = self.cloth(p, s["hat"], s.get("hat_weave", "tweed"), 21)
        return c, np.full(len(p), .92, np.float32), h, ZERO(p)

    def peak(self, p, n):
        c = np.tile(rgb(20, 20, 22), (len(p), 1)) * tone(p, .02, .1, 146)[:, None]
        return c, np.full(len(p), .22, np.float32), ZERO(p), ZERO(p)

    def badge(self, p, n):
        """A gold wreath round a red pennant, too small to read as a real crest."""
        centre, turn, ring = self.m["hat"]
        q = (p - centre) @ turn
        x, z = q[:, 0], q[:, 2] - .024
        r, a = np.hypot(x, z), np.arctan2(z, x)
        leaf = .5 + .5 * np.sin(a * 16)
        c = np.tile(rgb(176, 138, 62), (len(p), 1)) * (.72 + .45 * leaf)[:, None]
        c = mix(c, rgb(26, 28, 40), smoothstep(.0125, .0115, r))
        c = mix(c, rgb(150, 34, 32), smoothstep(.0008, 0., np.maximum(np.abs(z) - .0058, np.abs(x) - .0082)))
        c = mix(c, rgb(214, 210, 200), smoothstep(.0026, .0018, r))
        return c, np.full(len(p), .42, np.float32), .0008 * leaf * (r > .012), ZERO(p)

    def scarf(self, p, n):
        s = self.s
        c = np.tile(rgb(*s.get("scarf", (96, 98, 104))), (len(p), 1)) * tone(p, .02, .10, 151)[:, None] * tone(p, .003, .10, 152, 2)[:, None]
        if s.get("spots"):
            cell = .017
            u = np.stack([p[:, 0] + .5 * p[:, 1], p[:, 2]], -1) / cell
            r = np.linalg.norm(u - np.round(u), axis=1) * cell
            c = mix(c, rgb(*s["spots"]), smoothstep(.0030, .0022, r) * .85)
        return c, np.full(len(p), .86, np.float32), .0011 * noise(p, (.014, .014, .006), 153), ZERO(p)

    # --- Things in the hands ---
    def tray(self, p, n):
        """A plated tray with a white cloth, a pot and a cup."""
        r = np.hypot(p[:, 0], p[:, 1])
        c = np.tile(rgb(172, 170, 164), (len(p), 1)) * tone(p, .02, .06, 171)[:, None]
        rough = np.full(len(p), .24, np.float32)
        linen = (r < .128) * (p[:, 2] < .0060) * (n[:, 2] > .5)
        c = mix(c, rgb(232, 229, 220), linen * 1.)
        china = p[:, 2] > .0066
        c = mix(c, rgb(236, 233, 224), china * 1.)
        c = mix(c, rgb(54, 66, 112), china * smoothstep(.0014, .0008, np.minimum(np.abs(p[:, 2] - .048), np.abs(p[:, 2] - .078))))
        return c, np.where(linen, .85, np.where(china, .20, rough)).astype(np.float32), ZERO(p), ZERO(p)


paint.CastPainter = CastPainter
