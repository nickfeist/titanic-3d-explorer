"""Poses and loops for any figure, from its own joint positions.

A pose is worked out in the figure's space, with feet and hands placed first and limbs
fitted to them. That is what keeps feet from sliding and hands on the shovel. Each clip
is a function of time that returns {bone: (rotation 3x3 against rest, head position)}.
"""
import math

import numpy as np

TAU = 2 * math.pi
UP = np.array([0., 0, 1])


def rot(x=0., y=0., z=0.):
    """Degrees. +x pitches the front up, +z turns to the figure's left, +y leans to its right."""
    x, y, z = (math.radians(v) for v in (x, y, z))
    rx = np.array([[1, 0, 0], [0, math.cos(x), -math.sin(x)], [0, math.sin(x), math.cos(x)]])
    ry = np.array([[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]])
    rz = np.array([[math.cos(z), -math.sin(z), 0], [math.sin(z), math.cos(z), 0], [0, 0, 1]])
    return rz @ ry @ rx


def about(axis, degrees):
    a = np.asarray(axis, float) / np.linalg.norm(axis)
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + s * k + (1 - c) * k @ k


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def frame(main, side):
    """Columns: main, the part of side at right angles to it, and their cross product."""
    m = unit(main)
    s = unit(np.asarray(side) - m * np.dot(side, m))
    return np.stack([m, s, np.cross(m, s)], 1)


def between(a, b):
    """The shortest turn from direction a to direction b."""
    a, b = unit(a), unit(b)
    v = np.cross(a, b)
    c = float(np.dot(a, b))
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / max(1 + c, 1e-6)


def ease(a, b, x):
    t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)


class Loop:
    """A smooth curve through keys that repeats after `length` seconds."""

    def __init__(self, length, keys):
        self.length = length
        self.t = np.array([k[0] for k in keys])
        self.v = np.array([np.asarray(k[1], float) for k in keys])

    def __call__(self, t):
        n = len(self.t)
        t %= self.length
        i = int(np.searchsorted(self.t, t, "right")) - 1

        def key(k):
            return self.t[k % n] + self.length * (k // n), self.v[k % n]
        (t0, a), (t1, p), (t2, q), (t3, b) = (key(i + d) for d in (-1, 0, 1, 2))
        h = t2 - t1
        m1, m2 = (q - a) / (t2 - t0) * h, (b - p) / (t3 - t1) * h
        u = (t - t1) / h
        return (2 * u ** 3 - 3 * u ** 2 + 1) * p + (u ** 3 - 2 * u ** 2 + u) * m1 + (3 * u ** 2 - 2 * u ** 3) * q + (u ** 3 - u ** 2) * m2


class Rig:
    def __init__(self, figure):
        self.rest = {b: (np.array(h, float), np.array(t, float)) for b, (h, t) in figure["joints"].items()}
        for b in self.rest:   # The soles stand on z = 0.
            if b != "prop":
                self.rest[b] = tuple(p + UP * figure["rise"] for p in self.rest[b])
        self.parents = figure["parents"]
        self.skirt = figure["skirt"]
        self.rise = figure["rise"]
        self.order = []
        todo = list(self.rest)
        while todo:
            for b in list(todo):
                if self.parents[b] is None or self.parents[b] in self.order:
                    self.order.append(b)
                    todo.remove(b)
        self.leg_short = 0.0
        self.arm = sum(np.linalg.norm(self.rest[b][0] - self.rest[a][0]) for a, b in (("upperarm_l", "lowerarm_l"), ("lowerarm_l", "hand_l")))
        self.short = 0.0   # The furthest any limb failed to reach its target
        self.fingers = "thumb_01_l" in self.rest
        self.manner = figure.get("manner", "")     # How this person holds the hands while standing
        self.hand = {s: self._hand_frame(s) for s in "lr"}
        h = {s: self.rest["thigh_" + s][0] for s in "lr"}
        self.hip = (h["l"] + h["r"]) / 2
        self.leg = sum(np.linalg.norm(self.rest[b][0] - self.rest[a][0]) for a, b in (("thigh_l", "calf_l"), ("calf_l", "foot_l")))

        self.k = figure.get("k", 1.0)     # Size against a grown person: shorter steps for a child

    def head(self, bone):
        return self.rest[bone][0]

    def _hand_frame(self, s):
        wrist = self.head("hand_" + s)
        if self.fingers:
            along = self.head("middle_01_" + s) - wrist
            across = self.head("index_01_" + s) - self.head("pinky_01_" + s)
        else:
            along = self.rest["hand_" + s][1] - wrist
            across = np.array([0, 1., 0])
        palm = np.cross(along, across)
        inward = np.array([1. if s == "l" else -1., 0, -1])
        return frame(along, palm if np.dot(palm, inward) > 0 else -palm)

    def solve(self, pelvis, turn, spine, neck, head, feet, hands, curl, clavicle=None, prop=None, elbows=None):
        """pelvis: place of the middle of the hips. turn: its rotation. spine, neck, head: added rotations.
        feet: {side: (ankle, foot rotation, toe pitch)}. hands: {side: (wrist, finger direction, palm direction)}."""
        D, P = {}, {}
        rest = self.rest

        def place(b, local):
            p = self.parents[b]
            D[b] = D[p] @ local
            P[b] = P[p] + D[p] @ (rest[b][0] - rest[p][0])
        D["Root"], P["Root"] = np.eye(3), rest["Root"][0]
        D["pelvis"] = turn
        P["pelvis"] = np.asarray(pelvis) + turn @ (rest["pelvis"][0] - self.hip)
        third = {b: rot(*(np.array(spine) / 3)) for b in ("spine_01", "spine_02", "spine_03")}
        for b in ("spine_01", "spine_02", "spine_03"):
            place(b, third[b])
        place("neck_01", rot(*neck))
        place("head", rot(*head))
        for s in "lr":
            place("clavicle_" + s, rot(*(clavicle or {}).get(s, (0, 0, 0))))
            wrist, along, palm = hands[s]
            sign = -1 if s == "l" else 1
            pole = (elbows or {}).get(s, (sign * .45, -1, -.35))
            self._limb(D, P, "clavicle_" + s, "upperarm_" + s, "lowerarm_" + s, "hand_" + s, np.asarray(wrist, float), np.array(pole, float), None)
            D["hand_" + s] = frame(along, palm) @ self.hand[s].T
            ankle, foot, toe = feet[s]
            fwd = foot @ np.array([sign * .12, 1, 0])
            self._limb(D, P, "pelvis", "thigh_" + s, "calf_" + s, "foot_" + s, np.asarray(ankle, float), fwd, np.array([1., 0, 0]))
            D["foot_" + s] = foot
            if "ball_" + s in rest:
                place("ball_" + s, rot(toe))
            if self.fingers:
                self._curl(place, s, curl[s] if isinstance(curl, dict) else curl)
        if prop is not None:
            D["prop"], P["prop"] = prop
        elif "prop" in rest:
            D["prop"], P["prop"] = np.eye(3), rest["prop"][0]
        return D, P

    def _limb(self, D, P, base, a, b, c, target, pole, hinge):
        """Two bones that reach a target. hinge: the joint's axis at rest, or None to read it from the bend."""
        r = self.rest
        start = P[base] + D[base] @ (r[a][0] - r[base][0])
        u0, l0 = r[b][0] - r[a][0], r[c][0] - r[b][0]
        l1, l2 = np.linalg.norm(u0), np.linalg.norm(l0)
        line = target - start
        dist = np.linalg.norm(line)
        reach = min(dist, (l1 + l2) * .9985)
        if dist - reach > self.short:
            self.short, self.worst = dist - reach, (c, len(D))
        if hinge is not None:
            self.leg_short = max(self.leg_short, dist - reach)
        d = unit(line)
        side = unit(pole - d * np.dot(pole, d))
        along = (l1 * l1 - l2 * l2 + reach * reach) / (2 * reach)
        out = math.sqrt(max(l1 * l1 - along * along, 0))
        joint = start + d * along + side * out
        end = start + d * reach
        axis = unit(np.cross(d, side))
        # At rest the same axis comes from the limb's own bend, or is given.
        rest_axis = unit(np.cross(u0, -l0)) if hinge is None else hinge
        if hinge is not None and np.dot(axis, D[base] @ hinge) < 0:
            axis = -axis
        if hinge is None:
            axis = unit(np.cross(joint - start, -(end - joint)))
        D[a] = frame(joint - start, axis) @ frame(u0, rest_axis).T
        D[b] = frame(end - joint, axis) @ frame(l0, rest_axis).T
        P[a], P[b], P[c] = start, joint, end

    def _curl(self, place, s, curl):
        """curl: (first, middle, last joint, thumb) in degrees towards the palm, and how much
        more each finger closes than the one before it."""
        f = self.hand[s]
        more = curl[4] if len(curl) > 4 else .06
        axis = np.cross(f[:, 0], f[:, 1])   # Turning about this carries the fingers into the palm.
        for k, finger in enumerate(("index", "middle", "ring", "pinky")):
            for i in range(3):
                bone = f"{finger}_0{i + 1}_{s}"
                way = self.rest[bone][1] - self.head(bone)
                turn = about(np.cross(way, f[:, 1]), curl[i] * (1 + more * (k - 1)))
                if i == 0:   # At rest the fingers are spread. Bring them most of the way together.
                    spread = math.degrees(math.atan2(np.dot(way, axis), np.dot(way, f[:, 0])))
                    turn = about(f[:, 1], spread * .75) @ turn
                place(bone, turn)
        line = self.rest[f"thumb_01_{s}"][1] - self.rest[f"thumb_01_{s}"][0]
        thumb = np.cross(line, f[:, 1])
        for i, share in enumerate((.35, .6, .8)):
            place(f"thumb_0{i + 1}_{s}", about(thumb, curl[3] * share))

    # --- Feet ---
    def foot(self, s, x, y, yaw=0., pitch=0., lift=0.):
        """A foot whose flat position is (x, y). Positive pitch lifts the toes about the heel,
        and negative pitch lifts the heel about the ball, while the toes stay on the floor."""
        ankle, ball = self.head("foot_" + s), self.head("ball_" + s)
        sign = -1 if s == "l" else 1
        natural = ball - ankle
        level = rot(z=math.degrees(math.atan2(natural[0], natural[1])) - sign * yaw)
        at = np.array([x, y, ankle[2] + lift])
        turn = level
        toe = 0.
        if pitch > 0:
            pivot = np.array([0, -.045, -ankle[2]])
        else:
            pivot = natural       # The joint itself, so that the toes stay flat and still
            toe = -pitch
        turn = level @ rot(x=pitch)
        at = at + level @ pivot - turn @ pivot
        return at, turn, toe

    # --- Skirt ---
    def hang_skirt(self, D, P):
        """The rings of the skirt at the knees and hem, each stood off the legs as they are now."""
        sk = self.skirt
        n = sk.COUNT
        b = np.arange(n) / n * TAU
        d = np.stack([np.cos(b), np.sin(b)], -1)
        rings = []
        for bone, z in (("calf", sk.knee), ("foot", sk.hem)):
            pts = np.stack([P[bone + "_" + s] for s in "lr"])
            if bone == "calf":
                normal = unit(sum(unit(P["thigh_" + s] - P["calf_" + s]) + unit(P["calf_" + s] - P["foot_" + s]) for s in "lr"))
            else:
                normal = unit(sum(unit(P["calf_" + s] - P["foot_" + s]) for s in "lr"))
                normal = unit(normal + UP)
            tilt = between(UP, normal)
            mid = pts.mean(0)
            # Rest feet are lower than the hem, so measure along the leg.
            if bone == "foot":
                share = (sk.hem + self.rise - self.head("foot_l")[2]) / (self.head("calf_l")[2] - self.head("foot_l")[2])
                pts = np.stack([P["foot_" + s] + (P["calf_" + s] - P["foot_" + s]) * share for s in "lr"])
                mid = pts.mean(0)
            flat = (pts - mid) @ tilt
            # In a long stride the side of the hem reaches from one foot to the other. Spread that over more of it.
            apart = np.linalg.norm(flat[0, :2] - flat[1, :2]) / 2
            centres, _ = sk.around_legs(flat[:, :2], b, min(26., 2.2 / max(apart, .01)))
            ring = np.column_stack([centres + d * sk.flare(z), np.zeros(n)])
            ring[:, 1] -= .012
            if bone == "foot":   # Cloth hangs in behind, instead of standing off the raised heel.
                ring[:, 1] = np.where(ring[:, 1] < 0, ring[:, 1] * .80, ring[:, 1])
            rings.append(mid + ring @ tilt.T)
        return rings

    def place_skirt(self, D, P, rings):
        for k in range(self.skirt.COUNT):
            a, b = f"skirt_a{k:02d}", f"skirt_b{k:02d}"
            P[a] = P["pelvis"] + D["pelvis"] @ (self.head(a) - self.head("pelvis"))
            D[a] = between(D["pelvis"] @ (self.rest[a][1] - self.head(a)), rings[0][k] - P[a]) @ D["pelvis"]
            P[b] = rings[0][k]
            # A child's short skirt folds right back under the knees, where the shortest turn from the
            # upper bone could go either way from one frame to the next. Turn from the hips instead.
            base = D["pelvis"] if self.k < 1 else D[a]
            D[b] = between(base @ (self.rest[b][1] - self.head(b)), rings[1][k] - P[b]) @ base

    def grip(self, s, point, along, palm, reach=.080, depth=.024):
        """The wrist position that brings the hollow of the hand to a point."""
        return np.asarray(point) - unit(along) * reach - unit(np.asarray(palm) - unit(along) * np.dot(palm, unit(along))) * depth


RELAXED = (22, 28, 18, 14)
WALKING = (28, 42, 28, 34, .13)   # A loosely closed hand: open fingers look stiff on a swinging arm


def hanging(rig, s, w, sway=0., out=.070, forward=.040):
    """A hand that hangs beside the coat, a little in front of the hip."""
    sg = -1 if s == "l" else 1
    sh = rig.head("upperarm_" + s)
    at = (sh[0] + sg * out + .010 * sway, sh[1] + forward + .006 * math.sin(w + .5), sh[2] - .955 * rig.arm)
    return at, (-sg * .06, .20, -1), (-sg, .10, 0)


def idle(rig, w, sway, breath):
    """Hands of a man in a coat: behind the back, or one at the lapel."""
    if rig.manner == "behind":
        z, y = rig.head("spine_01")[2] - .035, rig.hip[1] - .185
        hands = {"l": ((-.075 + .010 * sway, y, z + .004 * breath), (.90, -.10, -.42), (.10, -.97, .10)),
                 "r": ((.070 + .010 * sway, y - .034, z + .020 + .004 * breath), (-.90, -.10, -.42), (-.10, -.97, .10))}
        return hands, {"l": (-1, -.50, -.10), "r": (1, -.50, -.10)}, {"l": (26, 34, 22, 12), "r": (34, 44, 28, 20)}
    side = {s: hanging(rig, s, w, sway) for s in "lr"}
    curl = {"l": WALKING, "r": WALKING}
    if rig.manner == "lapel":
        side["l"] = ((-.105 + .010 * sway, rig.head("spine_03")[1] + .205, rig.head("spine_03")[2] + .010 + .004 * breath), (.52, -.05, .85), (.55, -.80, -.25))
        curl["l"] = (40, 58, 36, 18)
    return side, {"r": (.35, -1, -.1), "l": (-.9, -.6, -.6) if rig.manner == "lapel" else (-.35, -1, -.1)}, curl


# --- Clips. Each returns (seconds, function of time, metres travelled per second) ---
def stand(rig, lady):
    length = 8.0
    base = rig.head("foot_l")[2] + rig.leg * .992

    def at(t):
        w = TAU * t / length
        sway, breath = math.sin(w), math.sin(3 * w)
        look = 9 * math.sin(w + .6) + 4 * math.sin(2 * w + 2.1)
        half = (.072 if lady else .125) * rig.k
        feet = {s: rig.foot(s, sg * half, .02 if s == "l" else -.015, yaw=14 if lady else 16) for s, sg in (("l", -1), ("r", 1))}
        hips = np.array([.013 * sway, rig.hip[1] + (0 if lady else -.005), base - (.004 if lady else .010) - .003 * sway ** 2])
        turn = rot(y=-1.6 * sway, z=1.2 * math.sin(w + 1))
        chest = np.array([1.0 + .7 * breath, 1.8 * sway, .6 * math.sin(w + 2)])
        if lady:
            # Hands folded lightly in front, the right over the left.
            z = rig.head("spine_02")[2] - .035 + .003 * breath
            y = rig.head("spine_02")[1] + .200 * rig.k
            hands = {"l": ((-.060 * rig.k, y - .010, z - .008), (.93, .30, -.20), (.15, -.95, .10)),
                     "r": ((.055 * rig.k, y + .022, z + .010), (-.93, .22, -.28), (-.15, -.95, .05))}
            elbows = {"l": (-1, -.55, -.35), "r": (1, -.55, -.35)}
            curl = {"l": (26, 30, 18, 12), "r": (24, 34, 22, 10)}
        elif rig.manner:
            hands, elbows, curl = idle(rig, w, sway, breath)
        else:
            # One thumb on the belt, the other arm hanging.
            sh = rig.head("upperarm_r")
            hands = {"r": ((sh[0] + .055 + .010 * sway, sh[1] + .045 + .006 * math.sin(w + .5), sh[2] - .505), (-.02, .22, -1), (-1, .10, 0)),
                     "l": ((-.190 + .010 * sway, rig.hip[1] + .085, rig.head("spine_01")[2] + .004), (.60, .55, -.55), (.62, -.70, -.05))}
            elbows = {"r": (.35, -1, -.1), "l": (-1, -.55, -.1)}
            curl = {"r": RELAXED, "l": (38, 40, 25, 5)}
        D, P = rig.solve(hips, turn, chest, (-2, 0, look * .3), (1.5 * math.sin(w + 2) - (2 if lady else 4), 1.2 * math.sin(w), look * .7), feet, hands, curl,
                         {"l": (0, 0, 0), "r": (0, 0, 0)}, None, elbows)
        return D, P
    return length, at, 0.0


def walk(rig, lady):
    speed, length = (.92, 1.10) if lady else (1.10, 1.08)
    if rig.k < 1:       # Short legs take short, quick steps
        speed, length = round(speed * rig.k ** .3, 2), round(length * rig.k ** .7 * 30) / 30
    stance = .62
    track = (.045 if lady else .080) * rig.k
    strike = .5 * speed * length * stance - .030 * rig.k     # Ahead of the hips when the heel lands
    toe_off, heel_on = (-38, 13) if lady else (-46, 20)

    def foot(s, sg, u):
        """u from 0 at heel strike to 1 at the next."""
        x = sg * track
        yaw = 5 if lady else 8
        if u < stance:
            y = strike - speed * length * u
            pitch = heel_on * (1 - ease(0, .11, u)) + toe_off * ease(.34, stance, u) ** 1.25
            return rig.foot(s, x, y, yaw, pitch)
        v = (u - stance) / (1 - stance)
        a, b = strike - speed * length * stance, strike
        m = -speed * length * (1 - stance)
        h = (2 * v ** 3 - 3 * v ** 2 + 1) * a + (v ** 3 - 2 * v ** 2 + v) * m + (3 * v ** 2 - 2 * v ** 3) * b + (v ** 3 - v ** 2) * m
        pitch = toe_off * (1 - ease(0, .75, v)) + heel_on * ease(.55, 1, v)
        lift = (.028 if lady else .038) * math.sin(math.pi * v) ** .9
        # The lift about the ball fades out as the foot swings, so that it does not jump to the heel.
        return rig.foot(s, x, h, yaw, pitch, lift)

    def step(t):
        u = (t / length) % 1
        w = TAU * u
        feet = {"l": foot("l", -1, u), "r": foot("r", 1, (u + .5) % 1)}
        shift = (.014 if lady else .020) * math.sin(w - .1)
        yaw = (4.5 if lady else 6) * math.cos(w)
        turn = rot(-1.5, -(2.4 if lady else 2.0) * math.sin(w - .2), -yaw)
        return w, feet, shift, yaw, turn

    def ceiling(t):
        """The greatest height of the hips at which both feet can still be reached."""
        _, feet, shift, _, turn = step(t)
        out = 9.
        for s in "lr":
            joint = np.array([-shift, rig.hip[1] + .012, 0]) + turn @ (rig.head("thigh_" + s) - rig.hip)
            away = feet[s][0] - joint
            out = min(out, feet[s][0][2] + math.sqrt((rig.leg * .996) ** 2 - away[0] ** 2 - away[1] ** 2) - joint[2])
        return out
    # The hips rise over the straight leg and sink as the weight changes feet, like a real
    # walk. The curve is as high as the legs allow, so knees bend no more than they must.
    ts = np.arange(48) / 48 * length
    top = np.array([ceiling(t) for t in ts])
    wave = np.exp(-2j * TAU * ts / length)
    part = 2 * np.mean(top * wave)
    size, turn_at = min(abs(part), .018 * rig.leg / .85), np.angle(part)
    curve = lambda t: size * math.cos(2 * TAU * t / length + turn_at)
    base = min(z - curve(t) for z, t in zip(top, ts)) - .001
    straight = rig.head("foot_l")[2] + rig.leg

    def body(t):
        w, feet, shift, yaw, turn = step(t)
        height = base + curve(t)
        lower = straight - height
        hips = np.array([-shift, rig.hip[1] + .012, height])
        chest = (-1.5 if lady else -2.0, 1.6 * math.sin(w - .2), yaw * 1.9)
        hands = {}
        for s, sg, ph in (("l", -1, 0), ("r", 1, math.pi)):
            sh = rig.head("upperarm_" + s)
            swing = -math.cos(w + ph - .15)      # Against the leg of the same side
            fwd = .055 + (.125 if lady else .190) * swing
            down = math.sqrt((rig.arm * (.975 - .035 * max(swing, 0))) ** 2 - fwd ** 2 - .003)
            hands[s] = ((sh[0] + sg * (.075 if lady else .060) - sg * .03 * max(swing, 0) - shift, sh[1] + fwd, sh[2] - lower - down),
                        (-sg * .10, .16 + .24 * swing, -1), (-sg, -.18, 0))
        elbows = {"l": (-.35, -1, -.1), "r": (.35, -1, -.1)}
        return rig.solve(hips, turn, chest, (1.5, 0, -yaw * .5), (1.0, -.8 * math.sin(w - .2), -yaw * .4), feet, hands, WALKING, None, None, elbows)
    print(f"walk: hips {(straight - base) * 1000:.0f} mm below straight legs, rising and falling {size * 2000:.0f} mm, {speed} m/s")
    return length, body, speed


SEAT = .455


def sit(rig, lady):
    """Seated with the hips over the origin, on a chair whose cushion is SEAT above the floor."""
    length = 8.0
    calf = np.linalg.norm(rig.head("foot_l") - rig.head("calf_l"))
    thigh = np.linalg.norm(rig.head("calf_l") - rig.head("thigh_l"))

    if not lady:
        return sit_man(rig, length)
    if rig.k < 1:
        return sit_child(rig, length)

    def at(t):
        w = TAU * t / length
        breath = math.sin(3 * w)
        hips = np.array([0, -.02, SEAT + .088])
        turn = rot(9 + .5 * breath, 0, 1.0 * math.sin(w))
        knee_y = hips[1] + thigh * .985
        feet = {"l": rig.foot("l", -.065, knee_y - .02, 8), "r": rig.foot("r", .070, knee_y - .10, 8, -16)}
        z = SEAT + .088 + .118
        hands = {"l": ((-.085, hips[1] + .235, z), (.90, .42, -.10), (.05, -.15, -1)),
                 "r": ((.075, hips[1] + .262, z + .028 + .002 * breath), (-.92, .36, -.16), (-.05, -.10, -1))}
        look = 7 * math.sin(w + .4) + 3 * math.sin(2 * w + 1)
        chest = np.array([-5 + .9 * breath, .8 * math.sin(w), .8 * math.sin(w + 1)])
        return rig.solve(hips, turn, chest, (-3, 0, look * .3), (-5 + 2 * math.sin(w + 1.7), 1.5 * math.sin(w + .8), look * .7), feet, hands,
                         {"l": (18, 26, 16, 10), "r": (20, 30, 20, 8)}, None, None, {"l": (-1, -.8, -.5), "r": (1, -.8, -.5)})
    assert calf > 0
    return length, at, 0.0


def seated(rig, w, apart=.115, tuck=.07):
    """Hips and feet of a man on a chair."""
    thigh = np.linalg.norm(rig.head("calf_l") - rig.head("thigh_l"))
    hips = np.array([0, -.02, SEAT + .092])
    knee = hips[1] + thigh * .985
    feet = {"l": rig.foot("l", -apart, knee - .01, 12), "r": rig.foot("r", apart + .01, knee - tuck, 14)}
    return hips, rot(10 + .5 * math.sin(3 * w), 0, 1.0 * math.sin(w)), feet, thigh


def sit_man(rig, length):
    def at(t):
        w = TAU * t / length
        breath = math.sin(3 * w)
        hips, turn, feet, thigh = seated(rig, w)
        z = hips[2] + .098
        hands = {"l": ((-.125, hips[1] + thigh * .50, z), (.30, .93, -.20), (.10, -.18, -1)),
                 "r": ((.120, hips[1] + thigh * .56, z + .002 * breath), (-.34, .92, -.20), (-.10, -.18, -1))}
        look = 8 * math.sin(w + .4) + 3 * math.sin(2 * w + 1)
        return rig.solve(hips, turn, (-7 + .9 * breath, .8 * math.sin(w), .8 * math.sin(w + 1)), (-2, 0, look * .3),
                         (-3 + 2 * math.sin(w + 1.7), 1.5 * math.sin(w + .8), look * .7), feet, hands, {"l": (16, 24, 16, 10), "r": (20, 28, 18, 10)},
                         None, None, {"l": (-1, -.7, -.2), "r": (1, -.7, -.2)})
    return length, at, 0.0


def perched(rig, w):
    """Hips and feet of a child on a grown-up's chair, sitting forward, with feet that swing a little off the floor."""
    hips = np.array([0, .02, SEAT + .088 * rig.k])
    thigh = np.linalg.norm(rig.head("calf_l") - rig.head("thigh_l"))
    calf = np.linalg.norm(rig.head("foot_l") - rig.head("calf_l"))
    knee = hips[1] + thigh * .97
    feet = {}
    for s, sg, ph in (("l", -1, 0.), ("r", 1, 2.4)):
        swing = .030 * math.sin(2 * w + ph)
        ankle, turn, toe = rig.foot(s, sg * .055, knee + .015 + swing, 6, 0, 0)
        ankle[2] = max(hips[2] - .02 - calf * .985, rig.head("foot_l")[2])
        feet[s] = (ankle, turn @ rot(x=-12 + 120 * swing), toe)
    return hips, feet


def sit_child(rig, length):
    def at(t):
        w = TAU * t / length
        breath = math.sin(3 * w)
        hips, feet = perched(rig, w)
        z = hips[2] + .078
        hands = {"l": ((-.055, hips[1] + .165, z), (.80, .55, -.15), (.05, -.15, -1)), "r": ((.050, hips[1] + .185, z + .020), (-.84, .50, -.16), (-.05, -.10, -1))}
        look = 13 * math.sin(w + .4) + 6 * math.sin(2 * w + 1)
        return rig.solve(hips, rot(7 + .5 * breath, 0, 1.2 * math.sin(w)), (-6 + .9 * breath, .8 * math.sin(w), 1.2 * math.sin(w + 1)), (-3, 0, look * .3),
                         (1 + 4 * math.sin(w + 1.7), 2.5 * math.sin(w + .8), look * .7), feet, hands, {"l": (18, 26, 16, 10), "r": (20, 30, 20, 8)},
                         None, None, {"l": (-1, -.8, -.5), "r": (1, -.8, -.5)})
    return length, at, 0.0


def sit_read(rig, lady):
    """Seated with an open book held over the lap, the eyes moving along the lines."""
    length = 10.0

    def at(t):
        w = TAU * t / length
        breath = math.sin(3 * w)
        hips, turn, feet, _ = seated(rig, w, .070 if lady else .115, .10 if lady else .07)
        if rig.k < 1:
            hips, feet = perched(rig, w)
        elif lady:
            feet["r"] = rig.foot("r", .070, feet["r"][0][1], 8, -16)
        tilt = rot(x=48)                 # The page leans back towards the face
        book = np.array([.004 * math.sin(w), hips[1] + .335 * rig.k ** .7, SEAT + .325 * rig.k ** .6 + .003 * breath])
        across, up, face = tilt[:, 0], tilt[:, 1], tilt[:, 2]
        facing = np.stack([-across, up, np.cross(-across, up)], 1)
        if facing[:, 2] @ np.array([0, -1, .5]) < 0:
            facing = np.stack([-across, -tilt[:, 2], tilt[:, 1]], 1)
        shaft, normal = facing[:, 1], facing[:, 2]
        hands = {}
        for s, sg in (("l", -1), ("r", 1)):
            along = unit(np.array([-sg * .42, .30, .60]) * .6 + shaft * .75)
            palm = unit(normal * .75 + np.array([-sg * .60, 0, 0]))
            hold = book + np.array([sg * .112, 0, 0]) - shaft * .040 - normal * .010
            hands[s] = (rig.grip(s, hold, along, palm, .092 * rig.k ** .5, .016), along, palm)
        lines = 3.0 * (2 * ((t * .5) % 1) - 1) * (1 - ease(.86, 1, (t * .5) % 1) * 2)     # A slow sweep, then back
        nod = -23 + 2.0 * math.sin(w)
        curl = (16, 30, 22, 26)
        return rig.solve(hips, turn, (-9 + .8 * breath, .5 * math.sin(w), .5 * math.sin(w + 1)), (nod * .35, 0, lines * .3), (nod * .75, 0, lines * .7), feet, hands, curl,
                         None, (facing, book), {"l": (-.8, -.5, -.9), "r": (.8, -.5, -.9)})
    return length, at, 0.0


def talk(rig, lady):
    """Standing in conversation: one hand speaks, the head nods, and the weight shifts."""
    length = 10.0
    base = rig.head("foot_l")[2] + rig.leg * .991
    sh, k = rig.head("upperarm_r"), rig.arm / .50
    # Time, right wrist from its shoulder (outwards, forwards, up), way of the fingers, way of the palm
    rest = ((.055, .045, -.480), (-.06, .20, -1), (-1, .10, 0)) if not lady else ((-.125, .205, -.375), (-.93, .22, -.28), (-.15, -.95, .05))
    keys = [(0.0, *rest), (1.0, *rest),
            (1.9, (.020, .270, -.290), (-.25, .92, .22), (-.55, .05, .85)), (2.6, (.060, .290, -.270), (-.05, .95, .20), (-.40, .0, .92)),
            (3.3, (.015, .265, -.305), (-.30, .90, .10), (-.60, .05, .80)), (4.1, (.050, .285, -.275), (-.10, .95, .20), (-.45, 0, .90)),
            (5.2, *rest), (6.6, *rest),
            (7.4, (-.030, .250, -.270), (-.45, .85, .30), (-.75, -.20, .60)), (8.2, (.030, .275, -.290), (-.20, .93, .15), (-.55, .0, .84)), (9.2, *rest)]
    curves = [Loop(length, [(q[0], q[i]) for q in keys]) for i in (1, 2, 3)]

    def at(t):
        w = TAU * t / length
        sway, breath = math.sin(w), math.sin(4 * w)
        half = (.072 if lady else .120) * rig.k
        feet = {s: rig.foot(s, sg * half, .03 if s == "l" else -.02, yaw=14 if lady else 17) for s, sg in (("l", -1), ("r", 1))}
        hips = np.array([.016 * sway, rig.hip[1], base - (.005 if lady else .010) - .003 * sway ** 2])
        at_r, along, palm = (c(t) for c in curves)
        busy = ease(1.0, 1.9, t) * (1 - ease(4.3, 5.2, t)) + ease(6.6, 7.4, t) * (1 - ease(8.4, 9.2, t))
        beat = busy * math.sin(TAU * t * 1.2) * .012
        hands = {"r": (sh + at_r * k + np.array([.010 * sway, 0, beat]), along, palm)}
        if lady:
            y = rig.head("spine_02")[1] + .190 * rig.k
            hands["l"] = ((-.060 * rig.k, y, rig.head("spine_02")[2] - .040 + .003 * breath), (.93, .30, -.20), (.15, -.95, .10))
            left, bend = (26, 30, 18, 12), (-1, -.55, -.35)
        else:
            hands["l"] = hanging(rig, "l", w, sway)
            left, bend = WALKING, (-.35, -1, -.1)
        nod = busy * 2.2 * math.sin(TAU * t * .7) + 1.6 * math.sin(3 * w + 1) * (1 - busy)
        look = 6 * math.sin(w + .8) + 3 * math.sin(3 * w)
        rest_curl, open_curl = np.array([26, 36, 24, 14.]), np.array([14, 20, 14, 6.])
        return rig.solve(hips, rot(y=-1.8 * sway, z=2 * math.sin(w + 1)), (.8 + .7 * breath + busy, 2.0 * sway, 2.5 * math.sin(w + 2) - 2 * busy), (-1 + nod * .4, 0, look * .3),
                         (nod - 1, 1.8 * math.sin(2 * w), look * .7), feet, hands, {"r": tuple(rest_curl * (1 - busy) + open_curl * busy), "l": left}, None, None,
                         {"r": (.55, -1, -.55), "l": bend})
    return length, at, 0.0


# The ship's teak handrails stand .93 to 1.00 m above the deck, and mostly .98.
RAIL, RAIL_AHEAD = .98, .40


def lean_rail(rig, lady):
    """Looking out to sea with both hands on a rail whose top is RAIL high, RAIL_AHEAD in front of the feet's origin."""
    length = 10.0

    def at(t, lean):
        w = TAU * t / length
        sway, breath = math.sin(w), math.sin(3 * w)
        half = (.070 if lady else .115) * rig.k
        feet = {"l": rig.foot("l", -half, -.02, 10), "r": rig.foot("r", half, -.15, 14, -9 if lady else -8)}
        hips = np.array([.012 * sway, rig.hip[1] - .055, rig.head("foot_l")[2] + rig.leg * .985 - .014])
        hands = {}
        for s, sg, wide in (("l", -1, .200), ("r", 1, .215)):
            along, palm = unit((-sg * .30, .90, -.22)), unit((0, -.22, -1))
            hold = np.array([sg * wide * (.88 if lady else 1), RAIL_AHEAD, RAIL + .004])
            hands[s] = (rig.grip(s, hold, along, palm, .078, .020), along, palm)
        look = 16 * math.sin(w + .5) + 6 * math.sin(2 * w + 1.2)
        return rig.solve(hips, rot(-lean * .4, -1.0 * sway, 0), (-lean * .6 + .6 * breath, 1.0 * sway, 1.5 * math.sin(w + .8)), (lean * .25, 0, look * .3),
                         (lean * .45 + 2 * math.sin(w + 2), 1.5 * math.sin(w), look * .7), feet, hands, {"l": (34, 44, 26, 8), "r": (34, 44, 26, 8)},
                         None, None, {"l": (-1, -.75, -.25), "r": (1, -.75, -.25)})
    # Tall people lean further, until both hands reach.
    for lean in range(13, 30):
        rig.short = 0
        for k in range(20):
            at(k * length / 20, lean)
        if rig.short < .002:
            break
    print(f"lean_rail: leaning {lean} degrees")
    return length, lambda t: at(t, lean), 0.0


def serve(rig, lady):
    """A steward who stands ready with a tray on his left hand, the right steadying its edge."""
    length = 8.0
    base = rig.head("foot_l")[2] + rig.leg * .992

    def at(t):
        w = TAU * t / length
        sway, breath = math.sin(w), math.sin(3 * w)
        feet = {s: rig.foot(s, sg * .100, .02 if s == "l" else -.015, yaw=16) for s, sg in (("l", -1), ("r", 1))}
        hips = np.array([.010 * sway, rig.hip[1], base - .009])
        tray = np.array([-.075 + .008 * sway, rig.hip[1] + .345, rig.head("spine_03")[2] - .125 + .003 * breath])
        level = rot(x=.6 * math.sin(w + 1), y=.6 * sway)
        hands = {}
        along, palm = unit((.30, .92, .02)), np.array([0, 0, 1.])
        hands["l"] = (rig.grip("l", tray - (0, 0, .012), along, palm, .085, .022), along, palm)
        along, palm = unit((-.62, .70, .10)), unit((-.70, -.45, .30))
        hands["r"] = (rig.grip("r", tray + (.150, -.060, -.004), along, palm, .090, .014), along, palm)
        look = 9 * math.sin(w + .6) + 4 * math.sin(2 * w + 2.1)
        return rig.solve(hips, rot(y=-1.4 * sway), (1.5 + .7 * breath, 1.5 * sway, 0), (-2, 0, look * .3), (-2 + 1.5 * math.sin(w + 2), 0, look * .7), feet, hands,
                         {"l": (6, 10, 8, 2), "r": (26, 34, 22, 26)}, None, (level, tray), {"l": (-.5, -1, -.8), "r": (.8, -.8, -.6)})
    return length, at, 0.0


def work(rig, lady):
    """A fireman's stroke: push the shovel under the coal, lift, and throw it into the furnace ahead."""
    if rig.manner == "behind":
        return serve(rig, lady)
    length = 4.4
    # Time, handle, direction of the blade, roll, hips (x, y, lowered), lean forward, turn of the chest
    keys = [
        (0.00, (.13, .24, .88), (.12, .76, -.62), 0, (.02, .00, .12), 34, -14),
        (0.45, (.12, .28, .82), (.11, .74, -.64), 0, (.02, .04, .18), 44, -14),
        (0.90, (.11, .40, .70), (.09, .86, -.50), 0, (.02, .11, .23), 54, -12),
        (1.35, (.13, .28, .78), (.09, .95, -.32), 0, (.02, .05, .15), 38, -14),
        (1.95, (.19, .10, .93), (.12, 1, -.16), 0, (.03, -.05, .06), 14, -24),
        (2.30, (.18, .12, .97), (.05, 1, -.08), 0, (.02, -.02, .06), 12, -20),
        (2.65, (.04, .36, 1.00), (-.10, 1, .04), 12, (-.02, .10, .08), 22, 8),
        (3.00, (.03, .35, .99), (-.11, 1, -.04), 34, (-.02, .10, .08), 22, 8),
        (3.65, (.10, .20, .94), (.04, .9, -.38), 8, (.0, .02, .08), 20, -6),
    ]
    curves = [Loop(length, [(k[0], k[i]) for k in keys]) for i in range(1, 7)]
    base = rig.head("foot_l")[2] + rig.leg * .985

    def at(t):
        grip, blade, roll, hips, lean, yaw = (c(t) for c in curves)
        d = unit(blade)
        f = frame(d, UP)          # Along the shaft, up from it, and across
        shovel = np.stack([np.cross(f[:, 0], f[:, 1]), f[:, 0], f[:, 1]], 1) @ rot(y=float(roll))
        feet = {"l": rig.foot("l", -.145, .20, 12, 0), "r": rig.foot("r", .185, -.17, 30, -10 * ease(1.9, 2.7, t) * (1 - ease(3.0, 3.8, t)))}
        across, _, lift = shovel[:, 0], shovel[:, 1], shovel[:, 2]
        lean, yaw = float(lean), float(yaw)
        turn = rot(-lean * .45, 0, yaw * .45)
        place = np.array([hips[0], rig.hip[1] + hips[1], base - hips[2]])
        ra, rp = unit(d * .75 - lift * .65), unit(-lift * .75 - d * .65)
        la, lp = unit(across * .92 + d * .30), lift
        # Bring the shovel within reach of both arms, instead of stretching them.
        for _ in range(12):
            hands = {"r": (rig.grip("r", grip, ra, rp), ra, rp), "l": (rig.grip("l", grip + d * .36, la, lp, .088, .030), la, lp)}
            rig.short = 0
            D, P = rig.solve(place, turn, (-lean * .62, 0, yaw * .6), (lean * .10 - 2, 0, -yaw * .3), (lean * .16 - 5, 0, -yaw * .4), feet, hands,
                             {"r": (58, 60, 36, 34), "l": (62, 66, 40, 40)}, {"l": (0, 0, -6), "r": (0, 0, 4)}, (shovel, grip), {"l": (-1, -.15, -.75), "r": (.8, -1, .15)})
            miss = sum(P["hand_" + s] - hands[s][0] for s in "lr")
            if np.linalg.norm(miss) < .0015:
                break
            grip = grip + miss
        return D, P
    return length, at, 0.0


CLIPS = dict(stand=stand, talk=talk, walk=walk, sit=sit, sit_read=sit_read, lean_rail=lean_rail, work=work)


def sample(rig, name, lady, fps=30):
    """Every frame of a clip, with the skirt trailing a little behind the legs."""
    length, at, speed = CLIPS[name](rig, lady)
    count = round(length * fps)
    rig.short = 0
    frames = []
    for k in range(count):
        before = rig.short
        frames.append(at(k / count * length))
        if rig.short > max(before, .005):
            print(f"  {name} at {k / fps:.2f} s: {rig.worst[0]} is {rig.short * 1000:.0f} mm short")
    print(f"{name}: {count} frames, limbs short of their targets by {rig.short * 1000:.1f} mm at most")
    if rig.skirt is not None:
        rings = np.array([rig.hang_skirt(D, P) for D, P in frames])   # frame, ring, bone, xyz
        for ring, lag in ((0, .035), (1, .085)):
            keep = math.exp(-1 / (lag * fps))
            out = rings[:, ring].copy()
            now = out[-1]
            for _ in range(3):      # Round the loop until it repeats
                for k in range(count):
                    now = now * keep + rings[k, ring] * (1 - keep)
                    out[k] = now
            rings[:, ring] = out
        for (D, P), r in zip(frames, rings):
            rig.place_skirt(D, P, r)
    return frames, count, speed
