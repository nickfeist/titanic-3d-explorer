"""Men's and women's tailored clothes, collars, ties, buttons and hats, cut over a body. Each returns a fine Part.

Figures face +Y and their own left is -X (see part.py).
"""
import math

import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import garments as g
from part import Part, borrow_weights, bump, drape, join, loft, noise, rigid, smoothstep

TAU = 2 * math.pi


class Cutter:
    """The body as a tailor needs it: a finer body stocking, landmarks and measurements."""

    def __init__(self, body):
        whole, m, self.j = body.whole, body.masks, body.joints
        self.whole, self.masks = whole, m
        self.skin = whole.subset("skin", m["body"])
        self.eyes = whole.subset("eyes", m["helper-l-eye"] | m["helper-r-eye"])
        self.tights = whole.subset("tights", m["helper-tights"])
        self.fine = self.tights.subdivide(1)
        self.tree = self.skin.tree()
        self.eye = self.eyes.co[:, 2].mean()
        self.ear = whole.subset("ears", m["ears"]).co
        self.neck = self.j["neck_01"][0]
        self.shoulder = self.j["upperarm_l"][0]
        self.wrists = [self.j["hand_" + s][0] for s in "lr"]
        self.size = self.skin.co[:, 2].max() / 1.75
        co = self.fine.co
        self.arm = self.arms(self.fine)
        middle = co[(np.abs(co[:, 0]) < .014 * self.size) & (co[:, 2] > self.j["calf_l"][0][2])]
        self.crotch = middle[:, 2].min()
        self.waist = self.j["spine_01"][0][2] + .005
        # Neck axis: its middle, front to back, just above the shoulders.
        near = self.skin.co[(np.abs(self.skin.co[:, 2] - self.neck[2] - .03 * self.size) < .012) & (np.abs(self.skin.co[:, 0]) < .08)]
        self.neck_y = (near[:, 1].min() + near[:, 1].max()) / 2

    @staticmethod
    def arms(part):
        return sum(part.weights[k] for k in part.weights if k[:-2] in ("upperarm", "lowerarm", "hand"))

    def wrist(self, co):
        """Metres along the forearm towards the hand, past the wrist joint, for the nearer arm."""
        out = np.full(len(co), -9.)
        for s in "lr":
            a, b = self.j["lowerarm_" + s][0], self.j["hand_" + s][0]
            d = (b - a) / np.linalg.norm(b - a)
            mine = (np.sign(co[:, 0]) == np.sign(b[0])) & (np.linalg.norm(co - b, axis=1) < .26 * self.size)
            out = np.where(mine, (co - b) @ d, out)
        return out

    def outline(self, z, angles, cloud=None):
        cloud = self.fine.co[self.arm < .30] if cloud is None else cloud
        return g.body_ring(cloud, z, angles, .02)


def on_front(tree, x, z, lift, back=False):
    """Points on the outermost surface in front of the figure (or behind) at each x, z, raised by `lift`."""
    s = -1 if back else 1
    out = []
    last = None
    for a, b in zip(np.ravel(x), np.ravel(z)):
        at, normal, _, _ = tree.ray_cast(Vector((a, s * .8, b)), Vector((0, -s, 0)))
        if at is None:
            at, normal = last if last else (Vector((a, 0, b)), Vector((0, s, 0)))
        if normal.y * s < 0:
            normal = -normal
        last = (at, normal)
        out.append(at + normal * lift)
    return np.array([tuple(p) for p in out])


def slab(name, top, under, rows, cols):
    """A thin sheet from two grids of points (rows x cols), closed round its edge."""
    n = rows * cols
    faces = []
    for face in (0, 1):
        for i in range(rows - 1):
            for k in range(cols - 1):
                q = tuple(face * n + v for v in (i * cols + k, i * cols + k + 1, (i + 1) * cols + k + 1, (i + 1) * cols + k))
                faces.append(q if face == 0 else q[::-1])
    rim = ([i * cols for i in range(rows)] + [(rows - 1) * cols + k for k in range(1, cols)]
           + [i * cols + cols - 1 for i in range(rows - 2, -1, -1)] + [k for k in range(cols - 2, 0, -1)])
    for a, b in zip(rim, rim[1:] + rim[:1]):
        faces.append((a, n + a, n + b, b))
    return Part(name, np.vstack([top, under]), faces).outward()


# --- Trousers and boots ---
def trousers(c, ease=.012, flare=.015, hem=.030, break_=.030, slack=.05, shaft=.16, heel=.022, sole=.007, folds=.3):
    """Legs that hang from the hip and break over the boot. Returns trousers, boots and the rise."""
    q, j, ankle = c.fine.co, c.j, c.j["foot_l"][0][2]
    keep = (q[:, 2] < c.waist + .05) & (q[:, 2] > ankle + .035) & (c.arm < .1)
    down = smoothstep(j["thigh_l"][0][2], ankle, q[:, 2])
    seat = bump(q[:, 2] - j["thigh_l"][0][2] - .02, .10)
    p = g.wrap("trousers", c.fine, keep, ease + flare * down + .008 * seat, c.tree, relax=24, gap=.008)
    borrow_weights(p, c.whole, smooth=6)
    pin = np.maximum(smoothstep(c.waist, c.waist + .025, p.co[:, 2]), .012)
    p = drape(p, [c.skin], pin, frames=28, slack=slack, stiffness=11, bend=folds, gravity=.9)
    p.smooth_rim(20)
    p = p.subdivide(1)
    p.keep_outside(c.tree, .004)
    boots, rise = [], 0
    for s in "lr":
        b, rise = g.boot("shoes", c.tights, j, s, shaft, heel=heel, sole=sole, ease=.008, toe=.016)
        boots.append(b.outward())
        level_hem(p, c, s, hem, break_)
        p.keep_outside(b.tree(), .005)
    p.relax(2, .3)
    p.hem(.007)
    share_legs(p, c.crotch, .05, .05)
    return p, join("shoes", boots), rise


def share_legs(p, crotch, low, wide):
    """Cloth across the middle belongs to both legs. Without this one side follows each leg, and they cross.
    low: how far below the crotch it still counts. wide: half the width over which one leg hands over to the other."""
    x, z = p.co[:, 0], p.co[:, 2]
    near = smoothstep(crotch - low, crotch - low * .4, z)
    right = smoothstep(-wide, wide, x)
    for bone in ("thigh", "calf"):
        l, r = p.weights.get(bone + "_l"), p.weights.get(bone + "_r")
        if l is None or r is None:
            continue
        both = l + r
        p.weights[bone + "_l"] = l * (1 - near) + both * (1 - right) * near
        p.weights[bone + "_r"] = r * (1 - near) + both * right * near
    return p


def level_hem(p, c, s, hem, break_):
    ankle = c.j["foot_l"][0][2]
    rim = np.unique(p.boundary())
    mine = np.sign(p.co[:, 0]) == np.sign(c.j["foot_" + s][0][0])
    rim = rim[mine[rim] & (p.co[rim][:, 2] < ankle + .15)]
    mid = p.co[rim].mean(0)
    at = np.arctan2(p.co[:, 1] - mid[1], p.co[:, 0] - mid[0])
    order = rim[np.argsort(at[rim])]
    old = np.interp(at, at[order], p.co[order, 2], period=TAU)
    new = hem + break_ * (np.sin(at) + 1) / 2      # Lower behind the heel, higher over the instep
    top = ankle + .20
    t = ((p.co[:, 2] - old) / (top - old)).clip(0, 1)
    p.co[:, 2] = np.where(mine & (p.co[:, 2] < top), new + (top - new) * t, p.co[:, 2])


# --- Coats ---
def coat(c, under, button, neckline, length=.035, ease=.015, sleeve=.012, cuff=-.012, shape=.35, padding=.006,
         gap=.0, cutaway=.0, last=-.10, name="jacket", smooth=26):
    """A tailored jacket. under: what hangs below it, which its tail follows.

    button: height of the top button, where the opening starts. neckline: half width of the
    opening at the shoulders. length: how far the tail reaches below the crotch.
    last: the lowest button from the waist, below which the fronts curve away by `cutaway`."""
    q, w = c.fine.co, c.size
    away = c.wrist(q)
    keep = (q[:, 2] > c.crotch + .012) & (away < .01) & (q[:, 2] < c.neck[2] + .06)
    pad = padding * bump(np.linalg.norm(np.abs(q) * (1, 0, 1) - np.abs(c.shoulder) * (1, 0, 1), axis=1), .07)
    p = g.wrap(name, c.fine, keep, (ease * (1 - c.arm) + sleeve * c.arm) + pad * (q[:, 2] > c.shoulder[2]), c.tree, relax=smooth, gap=.009)
    borrow_weights(p, c.whole, smooth=5)
    # Below the arms a jacket is a smooth barrel, which spans hollows instead of following them.
    arm = c.arms(p)
    pit = c.shoulder[2] - .085 * w
    b = np.arange(96) / 96 * TAU
    cloud = c.fine.co[c.arm < .30]
    zs = np.arange(c.crotch - .02, pit + .02, .012)
    rings, mids = [], []
    for z in zs:
        r, mid = c.outline(max(z, c.crotch + .025), b, cloud)
        if under is not None:
            near = under.co[np.abs(under.co[:, 2] - z) < .02]
            if len(near) > 8:
                r = np.maximum(r, g.hull_radius(near[:, :2] - mid, b) - ease + .004)
        rings.append(r)
        mids.append(mid[1])
    rings, mids = np.array(rings), np.array(mids)
    chest, hip = rings[-4:].mean(0), rings[:6].mean(0)
    line = smoothstep(zs[0], zs[-1], zs)[:, None]
    straight = np.maximum(rings, hip + (chest - hip) * line)
    rings = rings * shape + straight * (1 - shape)
    for _ in range(5):
        rings[1:-1] = .25 * rings[:-2] + .5 * rings[1:-1] + .25 * rings[2:]
    mids = np.convolve(np.pad(mids, 4, "edge"), np.ones(9) / 9, "valid")
    z = p.co[:, 2]
    i = ((z - zs[0]) / (zs[1] - zs[0])).clip(0, len(zs) - 1.001)
    k = i.astype(int)
    f = i - k
    cy = mids[k] * (1 - f) + mids[k + 1] * f
    a = np.arctan2(p.co[:, 1] - cy, p.co[:, 0]) % TAU
    at = a / TAU * 96
    m = at.astype(int) % 96
    n = (m + 1) % 96
    h = at % 1
    r = (rings[k, m] * (1 - h) + rings[k, n] * h) * (1 - f) + (rings[k + 1, m] * (1 - h) + rings[k + 1, n] * h) * f + ease
    now = np.hypot(p.co[:, 0], p.co[:, 1] - cy)
    much = smoothstep(pit, pit - .07 * w, z) * (arm < .12)
    p.co[:, 0] *= 1 + much * (r / now.clip(1e-4) - 1)
    p.co[:, 1] = cy + (p.co[:, 1] - cy) * (1 + much * (r / now.clip(1e-4) - 1))
    # The tail reaches below the crotch, so stretch it from the waist down.
    foot = p.co[:, 2].min()
    t = smoothstep(c.waist, foot, p.co[:, 2])
    p.co[:, 2] -= t * (length * w + .012)
    p.co[:, 1] = np.where(p.co[:, 1] < cy, p.co[:, 1] - .006 * t, p.co[:, 1])
    p.relax(4, .4, only=much)
    p.smooth_rim(20)
    if under is not None:
        p.keep_outside(under.tree(), .006)
    # Only the sleeves are left free to fold.
    arm = c.arms(p)
    pin = np.maximum(1 - smoothstep(.25, .8, arm), smoothstep(-.03, -.01, c.wrist(p.co)))
    p = drape(p, [c.skin], np.maximum(pin, .015), frames=22, slack=.045, stiffness=11, bend=.35, gravity=.6)
    p = p.subdivide(1)
    p.keep_outside(c.tree, .004)
    x, y, z = p.co.T
    ax = np.abs(x)
    front = y > c.neck_y - .005
    # The opening: an upright V from the top button to the sides of the neck.
    up = ((z - button) / (c.neck[2] + .01 - button)).clip(0, None)
    half = np.where(z > button, .010 * w + (neckline - .010 * w) * up.clip(0, 1.6) ** .92, gap)
    field = np.where(front & (z > button - .02) & (ax < .16 * w), ax - half, .05)
    # Cut round the neck, above the shoulders.
    ring = np.hypot(x / (neckline * 1.04), (y - c.neck_y + .004) / (.074 * w)) - 1
    field = np.where(z > c.neck[2] - .055 * w, np.minimum(field, ring * .07), field)
    field = np.minimum(field, c.neck[2] + (.018 - .10 * (y - c.neck_y).clip(-.06, .06)) * w - z)
    if cutaway:
        low = (c.waist + last - z).clip(0)
        field = np.where(front & (ax < .2), np.minimum(field, ax - cutaway * (low / .12) ** 1.7 - .0005 + .02 * (low <= 0)), field)
    field = np.minimum(field, np.where(arm_of(c, p) > .5, cuff - c.wrist(p.co), 9.))
    closed = p.tree()
    p = p.cut(field)
    if under is not None:      # The tail goes where the hips and legs take whatever is beneath it
        own = p.copy()
        borrow_weights(own, under, smooth=10)
        t = smoothstep(c.waist + .03, c.waist - .06, p.co[:, 2]) * (c.arms(p) < .3)
        names = set(p.weights) | set(own.weights)
        p.weights = {n: p.weights.get(n, 0) * (1 - t) + own.weights.get(n, 0) * t for n in names}
        if not any(n.startswith("skirt") for n in names):
            share_legs(p, c.crotch, .30, .11)
    p.closed = closed      # The same surface without its openings, to lay lapels on
    return p


def arm_of(c, p):
    return c.arms(p) if p.weights else np.zeros(len(p.co))


def lapels(c, jacket, button, neckline, width=.074, notch=.80, peak=0., lift=.0045, name="lapel"):
    """Both lapels and the collar that joins them behind the neck, laid on the jacket."""
    tree, w = jacket.closed, c.size
    top = c.neck[2] + .004 * w
    pieces = []
    rows, cols = 22, 8
    wide = width * w
    for s in (-1, 1):
        x, z = [], []
        for i in range(rows):
            t = i / (rows - 1) * notch
            zz = button + (top - button) * t
            edge = .010 * w + (neckline - .010 * w) * t ** .92
            reach = wide * np.interp(t, [0, .12, .45, notch - .06, notch], [.02, .32, .82, 1.0, .97 + peak])
            for k in range(cols):
                u = k / (cols - 1)
                x.append(s * (edge - .004 + reach * u))
                z.append(zz + (peak * .42 - .026) * u * (t / notch) ** 2 * w - .010 * u * (1 - t))
        grid = np.arange(rows * cols).reshape(rows, cols)
        u = np.tile(np.arange(cols) / (cols - 1), rows)
        roll = lift + .0045 * np.sin(u * math.pi) + .004 * (1 - u)
        flat = on_front(tree, x, z, 0)
        nrm = on_front(tree, x, z, 1) - flat
        del grid
        pieces.append(slab(name, flat + nrm * roll[:, None], flat + nrm * (roll - .0028)[:, None], rows, cols))
    # Collar: from notch to notch round the back of the neck.
    m, cols = 49, 6
    top_pts, low_pts = [], []
    path, ways, falls, backs = [], [], [], []
    for i in range(m):
        v = i / (m - 1) * 2 - 1        # -1 at the left notch, 1 at the right
        s = math.copysign(1, v)
        a = abs(v)
        if a > .66:                      # Down the front, beside the neck
            t = 1 - (a - .66) / .34 * (1 - notch - .015)
            e = .010 * w + (neckline - .010 * w) * t ** .92
            path.append(on_front(tree, [s * e], [button + (top - button) * t], 0)[0])
            ways.append((s, 0, .10))
        else:
            ang = -math.pi / 2 + v / .66 * math.pi / 2
            at = tree.find_nearest(Vector((neckline * 1.03 * math.cos(ang), c.neck_y - .004 + .076 * w * math.sin(ang), c.neck[2] + .012 * w)))[0]
            path.append(np.array(at))
            ways.append((math.cos(ang), math.sin(ang), -.25))
        falls.append((.034 + .016 * smoothstep(.75, 1.0, a)) * w)
        backs.append(1 - smoothstep(.40, .78, a))
    path, ways = np.array(path), np.array(ways, float)
    for _ in range(8):
        path[1:-1] = .25 * path[:-2] + .5 * path[1:-1] + .25 * path[2:]
        ways[1:-1] = .25 * ways[:-2] + .5 * ways[1:-1] + .25 * ways[2:]
    ways /= np.linalg.norm(ways, axis=1, keepdims=True)
    for p0, out, fall, back in zip(path, ways, falls, backs):
        for k in range(cols):
            u = k / (cols - 1)
            at, normal, _, _ = tree.find_nearest(Vector(p0 + out * fall * u))
            normal, base = np.array(normal), np.array(at)
            if normal @ (base - (0, c.neck_y, c.neck[2] - .10)) < 0:
                normal = -normal
            high = .005 + .0045 * math.sin(u * math.pi) + .003 * back
            stand = np.array([0, 0, .016 * w * back * (1 - u) ** 1.3])
            top_pts.append(base + normal * high + stand)
            low_pts.append(base + normal * (high - .003) + stand)
    pieces.append(slab(name, np.array(top_pts), np.array(low_pts), m, cols))
    p = join(name, pieces)
    return borrow_weights(p, jacket, smooth=2)


def front(c, name, low, half, ease=.006, top=.02, relax=16):
    """What shows in the opening of a coat: the shirt and waistcoat, painted in paint.py."""
    q = c.fine.co
    keep = (q[:, 2] > low - .02) & (np.abs(q[:, 0]) < half + .02) & (q[:, 1] > c.neck_y - .03) & (c.arm < .3) & (q[:, 2] < c.neck[2] + top + .02)
    p = g.wrap(name, c.fine, keep, ease, c.tree, relax=relax, gap=.004)
    p = p.subdivide(1)
    borrow_weights(p, c.whole, smooth=4)
    return p


def in_opening(c, p, button, neckline, spare=.018):
    """Trim a shirt front to the opening of its coat, so that it cannot come through the cloth beside it."""
    x, _, z = p.co.T
    w = c.size
    up = ((z - button) / (c.neck[2] + .01 - button)).clip(0, 1.6)
    return p.cut(.010 * w + (neckline - .010 * w) * up ** .92 + spare - np.abs(x))


def neck_ring(c, z, angles):
    cloud = c.skin.co[(np.abs(c.skin.co[:, 0]) < .078 * c.size)]
    near = cloud[np.abs(cloud[:, 2] - z) < .010]
    mid = np.array([0, c.neck_y])
    return g.hull_radius(near[:, :2] - mid, angles), mid


def collar(c, height=.046, low=.004, ease=.007, fold=0., name="collar", dip=.016, thick=.0022):
    """A stiff collar round the neck. fold: length of a turned-down leaf, or 0 for an upright one."""
    n = 96
    b = np.arange(n) / n * TAU
    w = c.size
    facing = np.sin(b)
    base = c.neck[2] + low * w
    r, mid = zip(*[neck_ring(c, base + h * w, b) for h in (.012, .022, .032, .042)])
    r, mid = np.min(r, 0), mid[0]
    for _ in range(6):
        r = (np.roll(r, 1) + 2 * r + np.roll(r, -1)) / 4
    r = r + ease
    # The neck leans forward as it rises, and the collar with it.
    line = c.skin.co[np.abs(c.skin.co[:, 0]) < .012]

    def ends(z):
        y = line[np.abs(line[:, 2] - z) < .008][:, 1]
        return np.array([y.min() - ease, y.max() + ease])
    e0, e1 = ends(base - .012 * w), ends(base + .012 * w)
    e1[1] = min(e1[1], e0[1] + .009 * w)      # Up the throat, but not out under the chin
    # It sits lower in front and the points of an upright collar part a little.
    level = lambda h: base + h * w - dip * w * (facing + .2) * 1.15

    def ring(rr, z, along=0.):
        t = ((z - base + .012 * w) / (.024 * w)).clip(0, 1.7)
        lo, hi = (e0[k] + (e1[k] - e0[k]) * t for k in (0, 1))
        half = (hi - lo) / 2 * rr / r
        return np.column_stack([mid[0] + rr * np.cos(b), (lo + hi) / 2 + half * np.sin(b), z])
    rows = [ring(r + .001, level(0)), ring(r, level(height * .5)), ring(r - .001, level(height))]
    if fold:
        lean = .010 * w
        tips = 1 + .55 * bump((b - math.pi / 2 + math.pi) % TAU - math.pi, .30)      # Longer points in front
        rows += [ring(r + thick * 1.6, level(height + .002)), ring(r + thick * 2 + lean * .4, level(height) - fold * w * .45 * tips),
                 ring(r + thick * 2 + lean, level(height) - fold * w * tips), ring(r + thick + lean, level(height) - fold * w * tips + .001)]
    else:
        rows += [ring(r + thick, level(height)), ring(r + thick + .001, level(height * .5)), ring(r + thick + .002, level(0))]
    p = loft(name, rows[::-1])      # From the outer wall inwards, so that both face the right way
    p.uv = None
    # The inner wall clears the throat, and the outer wall clears the inner one.
    layer = np.repeat([.003 + thick * (1.6 if fold else 1)] * (len(rows) - 3) + [.003] * 3, n)
    p.keep_outside(c.skin.tree(), layer)
    return borrow_weights(p, c.whole, smooth=10, bones=("neck_01", "spine_03", "head"))


def tie(c, tree, top, bottom, wide=.040, knot=.017, lift=.004, name="tie"):
    """A long tie with its knot in the opening of the collar."""
    rows, cols = 16, 7
    w = c.size
    x, z = [], []
    for i in range(rows):
        t = i / (rows - 1)
        half = np.interp(t, [0, .10, 1], [.007, .012, wide / 2]) * w
        for k in range(cols):
            x.append(half * (k / (cols - 1) * 2 - 1))
            z.append(top + (bottom - top) * t)
    u = np.tile(np.arange(cols) / (cols - 1), rows)
    flat = on_front(tree, x, z, 0)
    nrm = on_front(tree, x, z, 1) - flat
    high = lift + .004 * np.sin(u * math.pi)
    body = slab(name, flat + nrm * high[:, None], flat + nrm * (high - .003)[:, None], rows, cols)
    at = on_front(tree, [0], [top], .003)[0]
    k = g.ellipsoid(name, at, np.array([knot * .80, .009, knot * .85]) * w, None, 16, 8,
                    lambda q: 1 - .22 * (q[:, 2] < 0) * np.abs(q[:, 2]) * np.abs(q[:, 0]) * 2)
    p = join(name, [body, k])
    p.uv = None
    return borrow_weights(p, c.whole, smooth=3)


def buttons(tree, places, radius=.0085, thick=.0045, name="buttons", source=None, back=False):
    """Small domed discs. places: (x, z) on the front."""
    made = []
    a = np.arange(10) / 10 * TAU
    for x, z in places:
        at = on_front(tree, [x], [z], 0, back)[0]
        n = on_front(tree, [x], [z], 1, back)[0] - at
        s = np.cross([0, 0, 1.], n)
        s /= np.linalg.norm(s)
        t = np.cross(n, s)
        ring = lambda r, h: at + n * h + np.cos(a)[:, None] * s * r + np.sin(a)[:, None] * t * r
        made.append(loft(name, [ring(radius, -.001), ring(radius, thick * .6), ring(radius * .6, thick)], close_end=True))
    p = join(name, made)
    p.uv = None
    return borrow_weights(p, source, smooth=0, near=3) if source is not None else p


def cuffs(c, low=-.035, high=.010, ease=.006, name="cuffs"):
    """The ends of the shirt sleeves."""
    q = c.fine.co
    away = c.wrist(q)
    p = g.wrap(name, c.fine, (away > low - .02) & (away < high + .02) & (c.arm > .5), ease, c.tree, relax=10, gap=.004)
    p = p.subdivide(1)
    p = p.cut(np.minimum(c.wrist(p.co) - low, high - c.wrist(p.co)))
    borrow_weights(p, c.whole, smooth=2, bones=("lowerarm_l", "lowerarm_r", "hand_l", "hand_r"))
    return p.hem(.003)


# --- Hair and hats ---
def crop(c, thick=.010, brow=.064, side=.026, nape=.088, sweep=0., parting=0., back=(0, -.60, .80), wave=.0025, ragged=.05, around=132, temple=.0):
    """A man's short hair. sweep lifts the front, parting (metres to the left) divides it."""
    skin, w, eye, ear = c.skin, c.size, c.eye, c.ear
    k = w * 1.0
    tip = lambda q, end: getattr(skin.co[(np.abs(skin.co[:, 0]) < .012) & (np.abs(skin.co[:, 2] - q) < .008)][:, 1], end)()
    ear_top, ear_y = ear[:, 2].max(), ear[:, 1].mean()
    wide = np.abs(skin.co[skin.co[:, 2] > eye][:, 0]).max() - .012
    top = eye + brow * k
    line = [(0, tip(top, "max"), top)]
    for s in (-1, 1):
        line += [(s * .034 * k, tip(top, "max") - .010, top + temple * .6), (s * .056 * k, ear_y + .062 * k - temple, eye + .046 * k + temple * .4),
                 (s * .068 * k, ear_y + .036 * k - temple * .4, eye + .012), (s * wide, ear_y + .028, eye - side), (s * wide, ear_y + .020, eye - side - .002),
                 (s * wide, ear_y + .014, ear_top - .008), (s * wide, ear_y - .014, ear_top - .014),
                 (s * .066 * k, ear_y - .032 * k, ear[:, 2].min() + .010), (s * .032 * k, tip(eye - nape * .97 * k, "min") + .006, eye - nape * k)]
    line.append((0, tip(eye - nape * .97 * k, "min"), eye - nape * k - .004))
    centre = np.array([0, ear_y + .012, eye + .02])
    scalp = g.Scalp(skin, centre, back, line)

    def full(s, b, d):
        body = thick + wave * noise(d * 14, 1.0, 4) + sweep * smoothstep(.1, .8, d[:, 1]) * smoothstep(.2, .7, d[:, 2])
        body = body * (1 - .45 * smoothstep(.55, .95, np.abs(d[:, 0])) * smoothstep(.45, .0, d[:, 2]))
        if parting:
            across = d[:, 0] * .1 + parting
            body = body - .0045 * np.exp(-(across / .0035) ** 2) * (d[:, 2] > .3) * (d[:, 1] > -.3)
        return body * smoothstep(1.0, .84, s) - .002 * smoothstep(.93, 1, s)
    return scalp.shell(full, around=around, along=36, ragged=ragged), scalp, centre


def updo(skin, eye, ear, knot=1.0, full=1.0, rise=0., nape=1.0, pole=(0, -.96, -.20), parting=0., wave=0.):
    """A woman's hair, swept up and back over the ears. knot: size of the knot, or 0. full: how far it puffs out.
    pole: where the knot sits. parting: depth of a middle parting, 0 to 1. wave: metres."""
    front = lambda z: skin.co[(np.abs(skin.co[:, 0]) < .012) & (np.abs(skin.co[:, 2] - z) < .008)][:, 1].max()
    back = lambda z: skin.co[(np.abs(skin.co[:, 0]) < .012) & (np.abs(skin.co[:, 2] - z) < .008)][:, 1].min()
    ear_top, ear_y = ear[:, 2].max(), ear[:, 1].mean()
    wide = np.abs(skin.co[skin.co[:, 2] > eye][:, 0]).max() - .012
    brow = eye + .058 + rise
    line = [(0, front(brow), brow)]
    for s in (-1, 1):
        line += [(s * .030, front(brow) - .008, brow - .002), (s * .052, ear_y + .058, eye + .040),
                 (s * .064, ear_y + .032, eye + .008), (s * wide, ear_y + .012, ear_top - .012),
                 (s * wide, ear_y - .012, ear_top - .018), (s * .060, ear_y - .030, ear[:, 2].min() + .012),
                 (s * .030, back(eye - .080 * nape) + .008, eye - .088 * nape)]
    line.append((0, back(eye - .085 * nape), eye - .092 * nape))
    centre = np.array([0, ear_y + .012, eye + .018])
    scalp = g.Scalp(skin, centre, pole, line)

    def puff(s, b, d):
        sides = np.abs(d[:, 0])
        deep = .016 + .016 * sides ** 1.5 + .010 * smoothstep(.3, .9, d[:, 1])
        deep = deep * full
        if parting:
            deep = deep * (1 - parting * np.exp(-(d[:, 0] / .055) ** 2) * smoothstep(-.1, .25, d[:, 1]))
        if wave:
            deep = deep + wave * np.sin(s * 24 + 2.2 * np.sin(b * 2)) * smoothstep(.1, .35, s) * smoothstep(.98, .85, s)
        t = deep * smoothstep(1.0, .80, s) ** .7 * smoothstep(-.1, .35, s)
        strand = .0014 * np.sin(b * 38 + 5 * noise(d * 5, 1.0, 2)) + .0012 * np.sin(b * 71)
        return t + strand * smoothstep(1, .85, s) - .003 * smoothstep(.9, 1, s)
    hair = scalp.shell(puff, around=168, along=40, ragged=.03)
    knot_at = centre + scalp.p * (scalp.skin(scalp.p) + .018)
    turn = np.stack([scalp.u, scalp.v, scalp.p], 1)
    coil = g.ellipsoid("hair", knot_at, np.array([.047, .043, .030]) * (knot or 1), turn, 72, 30,
                       lambda q: 1 + .035 * np.sin(3 * np.arctan2(q[:, 1], q[:, 0]) + 9 * q[:, 2]) + .012 * np.sin(14 * np.arctan2(q[:, 1], q[:, 0]) + 22 * q[:, 2]))
    if knot:
        hair = join("hair", [hair, rigid(coil, "head")])
    return hair, scalp, centre, knot_at


def hair_without_hat(low, free, scalp, knot_at, around=168, along=40):
    """Whole hair for a woman whose finished figure wears a hat, painted by the figure's own texture.

    The texture has no hair under the hat. The hair below the level of the pole is all there, and its strands
    run to the same pole, so the upper half is a mirrored copy of the lower one, laid on the unpressed hair.
    low: the finished hair with its layout. free: the hair from updo(), before a hat pressed it."""
    group = list(range(len(low.co)))
    spots = {}

    def root(v):
        while group[v] != v:
            group[v] = group[group[v]]
            v = group[v]
        return v
    for v, q in enumerate(np.round(low.co, 5)):      # The layout may have split the seams
        group[v] = spots.setdefault(tuple(q), v)
    for f in low.faces:
        for v in f[1:]:
            group[root(v)] = root(f[0])
    label = np.array([root(v) for v in range(len(low.co))])
    coil = np.isin(label, [k for k in np.unique(label) if np.linalg.norm(low.co[label == k] - knot_at, axis=1).max() < .066])
    grid = free.co[:around * (along + 1)].reshape(along + 1, around, 3)[::-1]       # From the pole to the hairline
    steps = np.array([max(.02, 1 - (1 - k / along) ** 1.35) for k in range(along + 1)])
    rim = grid[-1] - scalp.c
    even = np.mean([np.roll(grid, k, 1) for k in range(-3, 4)], 0)       # Few triangles would turn fine strands to spikes
    grid = np.concatenate([even[:-3], grid[-3:]])
    edge = np.arccos(np.clip(rim @ scalp.p / np.linalg.norm(rim, axis=1), -1, 1))
    turn = np.arange(around + 1) / around * g.TAU

    def place(s, b):
        k = np.interp(s.clip(steps[0], 1), steps, np.arange(along + 1))
        i, u = np.minimum(k.astype(int), along - 1), (k % 1)[:, None]
        u = np.where(k[:, None] >= along, 1, u)
        c = (b % g.TAU) / g.TAU * around
        j, v = c.astype(int) % around, (c % 1)[:, None]
        n = (j + 1) % around
        return (grid[i, j] * (1 - v) + grid[i, n] * v) * (1 - u) + (grid[i + 1, j] * (1 - v) + grid[i + 1, n] * v) * u

    def polar(co):
        d = co - scalp.c
        b = np.arctan2(d @ scalp.v, d @ scalp.u)
        a = np.arccos(np.clip(d @ scalp.p / np.linalg.norm(d, axis=1), -1, 1))
        return a / np.interp(b % g.TAU, turn, np.r_[edge, edge[0]]), b
    co, faces, uv = list(low.co), [], []
    side = (low.co - scalp.c) @ scalp.v       # Below zero is the half that is kept
    side[np.abs(side) < 1e-5] = 0
    made = {}
    for f, layout in zip(low.faces, low.uv):
        if coil[f[0]]:
            faces.append(tuple(f))
            uv.append([tuple(c) for c in layout])
            continue
        out, there = [], []
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            if side[a] <= 0:
                out.append(a)
                there.append(np.array(layout[i]))
            if side[a] * side[b] < 0:
                t = side[a] / (side[a] - side[b])
                key = (min(a, b), max(a, b))
                if key not in made:
                    made[key] = len(co)
                    co.append(low.co[a] * (1 - t) + low.co[b] * t)
                out.append(made[key])
                there.append(np.array(layout[i]) * (1 - t) + np.array(layout[(i + 1) % len(f)]) * t)
        if len(out) > 2:
            faces.append(tuple(out))
            uv.append([tuple(c) for c in there])
    co = np.array(co)
    height = (co - scalp.c) @ scalp.v
    twin, more, kept = {}, [], len(faces)
    s, b = polar(co)
    # The knot and the collar hide some of the lower half, which the finished model therefore lacks. Above, nothing
    # hides it, so what there is spreads from the pole to the hairline, but keeps its place where the halves meet.
    shell = [f for f in faces[:kept] if not (f[0] < len(coil) and coil[f[0]])]
    flat = BVHTree.FromPolygons([(x * np.cos(t), x * np.sin(t), 0) for x, t in zip(s, b)], shell)
    ways, at = np.linspace(-math.pi, 0, 361)[1:-1], np.linspace(.02, 1, 99)
    there = np.array([[flat.ray_cast(Vector((x * math.cos(t), x * math.sin(t), 1)), Vector((0, 0, -1)))[0] is not None for x in at] for t in ways])
    mid = 60
    low_end = np.array([at[mid - np.argmin(np.r_[row[mid::-1], False])] if not row[:mid].all() else at[0] for row in there])
    high_end = np.array([at[mid + np.argmin(np.r_[row[mid:], False]) - 1] for row in there])
    wide = lambda v, pick: np.convolve(np.pad([pick(v[max(0, i - 15):i + 16]) for i in range(len(v))], 15, "edge"), np.ones(31) / 31, "valid")
    low_end, high_end = wide(low_end, max), wide(high_end, min)
    print(f"hair: the lower half is seen from {low_end.max():.2f} to {high_end.min():.2f} of the way to the hairline")

    def lifted(co):
        """The place in the upper half that answers to each point of the lower."""
        s, b = polar(co)
        share = smoothstep(0, .35, np.abs(np.sin(b)))
        first, last = share * np.interp(b, ways, low_end), 1 - share + share * np.interp(b, ways, high_end)
        return place(((s - first) / (last - first)).clip(0, 1), -b)
    # Halve the long edges, which would otherwise cut the corner through the head.
    level = np.abs(height) < 2e-5
    tris = [(tuple(f[k] for k in (0, i, i + 1)), [layout[k] for k in (0, i, i + 1)]) for f, layout in zip(faces[:kept], uv[:kept])
            if not (f[0] < len(coil) and coil[f[0]]) for i in range(1, len(f) - 1)]
    for _ in range(2):
        up = np.where(level[:, None], co, lifted(co))
        mids, extra, out = {}, [], []
        for f, layout in tris:
            loop = []
            for i in range(3):
                a, b = f[i], f[(i + 1) % 3]
                loop.append((a, layout[i], False))
                if np.linalg.norm(up[a] - up[b]) > .034 and not (level[a] and level[b]):
                    key = (min(a, b), max(a, b))
                    if key not in mids:
                        mids[key] = len(co) + len(extra)
                        extra.append((co[a] + co[b]) / 2)
                    loop.append((mids[key], tuple((np.array(layout[i]) + layout[(i + 1) % 3]) / 2), True))
            while len(loop) > 3:       # Cut off a corner between two new points, or else fan from a new point
                k = next((k for k in range(len(loop)) if not loop[k][2] and loop[k - 1][2] and loop[(k + 1) % len(loop)][2]), None)
                if k is None:
                    k = (next(k for k in range(len(loop)) if loop[k][2]) + 1) % len(loop)
                trio = [loop[k - 1], loop[k], loop[(k + 1) % len(loop)]]
                out.append((tuple(q[0] for q in trio), [q[1] for q in trio]))
                loop.pop(k)
            out.append((tuple(q[0] for q in loop), [q[1] for q in loop]))
        co = np.vstack([co, *extra]) if extra else co
        level = np.r_[level, np.zeros(len(extra), bool)]
        tris = out
    up = lifted(co)
    for f, layout in tris:
        for v in f:
            if v not in twin:
                twin[v] = v if level[v] else len(co) + len(more)
                if not level[v]:
                    more.append(up[v])
        faces.append(tuple(twin[v] for v in f[::-1]))
        uv.append(layout[::-1])
    whole = np.vstack([co, more])
    return rigid(Part("hair", whole, faces, uv, {"head": np.ones(len(whole))}).of_faces("hair", range(len(faces))), "head")


def head_ring(c, hair, height=.055, ease=.003):
    top = hair.co[np.abs(hair.co[:, 2] - c.eye - height * c.size) < .014]
    return np.array([0, (top[:, 1].max() + top[:, 1].min()) / 2, c.eye + height * c.size]), \
        (np.abs(top[:, 0]).max() + ease, (top[:, 1].max() - top[:, 1].min()) / 2 + ease)


def crown_height(hair, centre, tilt=0):
    return (hair.co[:, 2] - centre[2]).max()


def round_hat(centre, ring, crown, brim=.048, tilt=0, curl=.014, dome=1.0, dent=0., band=.030, name="hat", trim="ribbon", n=96, taper=1.04):
    """A bowler (dome 1), a soft felt hat (dent) or a straw hat (dome 0). crown: height over the band."""
    turn = np.array(Matrix.Rotation(math.radians(tilt), 3, "X"))
    b = np.arange(n) / n * TAU
    d = np.stack([np.cos(b), np.sin(b)], -1)
    oval = np.sqrt((np.cos(b) * ring[0]) ** 2 + (np.sin(b) * ring[1]) ** 2)
    sides = np.cos(b) ** 2

    def at(r, z):
        return np.column_stack([d * np.reshape(r, (-1, 1)), np.broadcast_to(z, n)]) @ turn.T + centre
    lift = lambda t: curl * sides * t ** 2 - .006 * (1 - sides) * t ** 2
    rows = [at(oval * .97, .003)]
    rows += [at(oval + brim * t, .002 + lift(t)) for t in np.linspace(.12, 1, 7)]
    rows += [at(oval + brim * 1.03, .006 + lift(1))]
    rows += [at(oval + brim * t, .008 + lift(t)) for t in np.linspace(.97, .08, 7)]
    for k in range(12):
        u = k / 11
        if dome:
            a = u * math.pi / 2
            r, z = math.cos(a) ** .62, .010 + (crown - .006) * math.sin(a) ** .92
            r *= 1 + (taper - 1) * math.sin(a * 2)
        else:
            r, z = (1 - .03 * u, .010 + (crown - .010) * min(u / .72, 1)) if u < .75 else (1 - .03 - (u - .72) / .28 * .92, crown)
        if r < .06:
            break
        drop = dent * u ** 3 * bump(np.cos(b), .45) if dent else 0
        rows.append(at(oval * r, z - drop))
    hat = loft(name, rows, close_end=True)
    grip = lambda z: 1.0 if not dome else math.cos(math.asin(min((z / crown), 1) ** (1 / .92))) ** .62
    ribbon = loft(trim, [at(oval * grip(z) * 1.01 + e, z) for z, e in ((.008, .002), (.012, .0035), (band - .002, .0035), (band, .001))])
    bow = g.ellipsoid(trim, np.array([-(ring[0] * 1.03), 0, band * .55]) @ turn.T + centre, np.array([.005, .020, band * .42]), turn, 12, 8,
                      lambda q: .75 + .35 * np.abs(q[:, 1]))
    return rigid(hat, "head"), rigid(join(trim, [ribbon, bow]), "head"), (centre, turn, ring)


def peaked_cap(centre, ring, tilt=-4, rise=.060, spread=1.20, name="cap"):
    """A ship officer's cap: upright band, wide flat crown, shiny peak and a badge."""
    turn = np.array(Matrix.Rotation(math.radians(tilt), 3, "X"))
    n = 96
    b = np.arange(n) / n * TAU
    d = np.stack([np.cos(b), np.sin(b)], -1)
    oval = np.sqrt((np.cos(b) * ring[0]) ** 2 + (np.sin(b) * ring[1]) ** 2)
    fore = np.sin(b)

    def at(r, z):
        return np.column_stack([d * np.reshape(r, (-1, 1)), np.broadcast_to(z, n)]) @ turn.T + centre
    rows = [at(oval * .97, -.004), at(oval * 1.0, -.004), at(oval * 1.015, .001), at(oval * 1.015, .036), at(oval * 1.02, .038)]
    for t in np.linspace(.15, 1, 6):
        rows.append(at(oval * (1.02 + (spread - 1.02) * t), .038 + (rise - .038) * t ** .8 + .010 * fore * t))
    rows.append(at(oval * spread, rise + .006 + .010 * fore))
    for t in (.9, .7, .45, .2):
        rows.append(at(oval * spread * t, rise + .010 + .010 * fore * t + .004 * noise(np.column_stack([d * t * 3, np.zeros(n)]), 1., 5)))
    crown = loft(name, rows, close_end=True)
    m, k = 31, 6
    a = np.linspace(math.radians(26), math.radians(154), m)
    base = np.sqrt((np.cos(a) * ring[0]) ** 2 + (np.sin(a) * ring[1]) ** 2) * 1.005
    reach = .050 * np.sin((a - a[0]) / (a[-1] - a[0]) * math.pi).clip(0) ** .6
    grids = []
    for under in (0, 1):
        g0 = [np.column_stack([np.cos(a) * (base + reach * t), np.sin(a) * (base + reach * t), .005 - .022 * t ** 1.1 - .008 * np.cos(a) ** 2 * t - under * .003])
              for t in np.linspace(0, 1, k)]
        grids.append(np.vstack(g0) @ turn.T + centre)
    peak = slab("peak", grids[0], grids[1], k, m)
    badge = g.ellipsoid("badge", np.array([0, ring[1] * 1.03 + .004, .024]) @ turn.T + centre, np.array([.020, .004, .021]), turn, 20, 10,
                        lambda q: .82 + .18 * np.abs(np.cos(3 * np.arctan2(q[:, 2], q[:, 0]))))
    strap = loft("peak", [at(oval * 1.025, .002), at(oval * 1.035, .004), at(oval * 1.035, .012), at(oval * 1.02, .014)])
    strap = strap.of_faces("peak", [i for i, f in enumerate(strap.faces) if (((strap.co[list(f)] - centre) @ turn)[:, 1] > .02).all()])
    for p in (crown, peak, badge, strap):
        p.uv = None
    return rigid(crown, "head"), rigid(join("peak", [peak, strap]), "head"), rigid(badge, "head"), (centre, turn, ring)
