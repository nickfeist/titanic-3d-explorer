"""What hangs on the two masts: cargo derricks, yards, masthead lights, the bands and screws of
the standing rigging, the ladder, and the stiffening of the Crow's Nest. Dimensions in metres.

gear() returns one mesh for each mast, in ship coordinates. align_exterior_model.py takes the
source's plain versions away and places these. build_ship_detail.py draws the wires, from
SHROUDS() and AERIALS(), so that each wire ends in its own fitting.

Kept from the model replaced: which way each derrick points and where its head stands, how far
its hook hangs down, and the places of the yards and lights. No drawing of these parts was used.
Every section, band, block, bolt and bracket is an estimate from the common practice of the time.
"""
import math

from mathutils import Vector

from deck_machinery import Machine, sheave
from deck_seats import curve, flat, oval, round_bar

TAU = math.tau
UP = Vector((0, 1, 0))
LEAN = .0341                # Metres aft for each metre up


class Mast:
    """Measured on the model: a height, the middle's z there, and the radius there."""

    def __init__(self, y, z, r, thinner):
        self.y, self.z, self.r, self.thinner = y, z, r, thinner
        self.axis = Vector((0, 1, LEAN)).normalized()

    def middle(self, y):
        return Vector((0, y, self.z + (y - self.y) * LEAN))

    def radius(self, y):
        return self.r - (y - self.y) * self.thinner


FORE, MAIN = Mast(13.46, -90.43, .492, .00723), Mast(12.78, 95.57, .492, .0075)
# Side (1 is starboard), and the head's height and z, of each derrick. Its heel, and its topping lift's band.
DERRICKS = {"Fore": [(1, 20.21, -97.75), (-1, 19.71, -82.72)], "Main": [(1, 19.53, 88.25), (-1, 19.02, 103.24)]}
HEEL = {"Fore": 14.96, "Main": 14.28}
TOPPING = {"Fore": 26.55, "Main": 26.3}
OUT = .70                   # From the ship's middle line to a derrick's heel, clear of the cranes' jibs
HEAD_OUT = .10              # And to its head, which is swung in over the hatch
HOOK_DROP = 2.70
YARD = {"Fore": 50.10, "Main": 47.43}
LIGHT = {"Fore": 48.62, "Main": 45.94}
YARD_AHEAD = .37            # The yard is slung before the mast
AERIAL_X = (2.9, .96)


def yard_middle(name):
    y = YARD[name]
    return (FORE if name == "Fore" else MAIN).middle(y) - Vector((0, 0, YARD_AHEAD))


def SHROUDS(name, s):
    """The wires that stand on one side of a mast: (on the mast, at the deck, sag, radius)."""
    mast, foot, x, y = (FORE, -91, 8.5, 10.48) if name == "Fore" else (MAIN, 94, 12, 9.8)
    wires = []
    for j in range(4):
        h = 44 - j * 1.4
        b = Vector((s * x, y - .14, foot + j * 1.38))
        wires.append((lug(mast, h, b), b, .12, .025))
    b = Vector((s * 6.36, 20.92, -71)) if name == "Fore" else Vector((s * 8, 17.85, 74.55))
    wires.append((lug(mast, 47.2 if name == "Fore" else 46.85, b), b, .38, .029))
    return wires


def lug(mast, y, towards):
    """Where a wire is shackled: 11 cm off the mast, on the side it goes to."""
    middle = mast.middle(y)
    way = towards - middle
    way.y = 0
    return middle + way.normalized() * (mast.radius(y) + .11)


def topping_lug(name, mast, s, head_z):
    """Where a derrick's topping lift is shackled: off to its side, clear of the ladder."""
    at = mast.middle(TOPPING[name])
    return lug(mast, at.y, at + Vector((s, 0, math.copysign(1, head_z - at.z))))


def AERIALS(s):
    """The four wires of the aerial, from insulator to insulator."""
    a, b = yard_middle("Fore"), yard_middle("Main")
    return [(Vector((s * x, a.y - .02, a.z + .62)), Vector((s * x, b.y - .02, b.z - .62))) for x in AERIAL_X]


# ---- Small parts -----------------------------------------------------------------------------
def band(m, mat, mast, y, high=.10, thick=.022, n=48):
    """A forged hoop, driven on the mast."""
    r, h = mast.radius(y), high / 2
    m.lathe(mat, mast.middle(y), mast.axis, [(r - .02, -h), (r + thick - .005, -h), (r + thick, -h + .005), (r + thick, h - .005), (r + thick - .005, h), (r - .02, h)], n)


def eye(m, mat, at, way, r=.035, thick=.012):
    """A ring that a wire is shackled to, seen flat from the side."""
    side = way.cross(UP).normalized() if abs(way.y) < .95 else Vector((1, 0, 0))
    up = side.cross(way).normalized()
    m.sweep(mat, [at + way * (r * math.cos(TAU * i / 16)) + up * (r * math.sin(TAU * i / 16)) for i in range(16)], round_bar(thick, 8), side=side, closed=True)


def shackle(m, mat, at, way, r=.030):
    """A bow and its pin. `at` is on the pin, and the bow reaches along `way`."""
    side = way.cross(UP).normalized() if abs(way.y) < .95 else Vector((1, 0, 0))
    across = side.cross(way).normalized()
    m.sweep(mat, [at + side * r] + [at + way * (.045 + r * math.sin(a)) + side * r * math.cos(a) for a in [math.pi * i / 10 for i in range(11)]] + [at - side * r],
            round_bar(.009, 8), side=across)
    m.lathe(mat, at, side, [(0, -r - .022), (.014, -r - .022), (.014, -r - .008), (.009, -r - .006), (.009, r + .006), (.016, r + .008), (.016, r + .020), (0, r + .022)], 10)


def socket(m, mat, at, way, wire):
    """The cone that a wire's end is run into with zinc."""
    m.lathe(mat, at, way, [(0, .0), (.017, .0), (.021, .02), (wire + .022, .05), (wire + .024, .13), (wire + .006, .24), (wire - .003, .245)], 16)


def screw(m, mat, at, way, wire):
    """A rigging screw: a long eye bolt out of the deck, the barrel, and the wire's socket."""
    m.lathe(mat, at, way, [(0, -.03), (.021, -.03), (.021, .36), (.034, .362), (.034, .392), (.021, .394), (.021, .43), (.040, .432), (.044, .45), (.044, .50), (.036, .52), (.036, .80),
                           (.044, .82), (.044, .87), (.040, .888), (.021, .89), (.021, .93), (.034, .932), (.034, .962), (.021, .964), (.021, 1.05), (wire + .020, 1.08), (wire + .022, 1.17),
                           (wire + .005, 1.30), (wire - .003, 1.305)], 18)
    m.lathe(mat, at + way * .66, way.orthogonal(), [(0, -.037), (.013, -.037), (.013, .037), (0, .037)], 10)


def block(m, wood, iron, at, axle, hang, r=.11):
    """A pulley block of two cheeks. `hang` points to what holds it."""
    axle, hang = axle.normalized(), hang.normalized()
    along = axle.cross(hang).normalized()
    outline = [at + along * (1.02 * r * math.cos(TAU * i / 28)) + hang * (1.36 * r * math.sin(TAU * i / 28)) for i in range(28)]
    for s in (-1, 1):
        verts, faces = [], []
        for k, (size, d) in enumerate(((.93, .024), (1.0, .030), (1.0, .046), (.90, .058))):
            verts += [at + (p - at) * size + axle * (s * d) for p in outline]
            faces += [((k - 1) * 28 + i, (k - 1) * 28 + (i + 1) % 28, k * 28 + (i + 1) % 28, k * 28 + i) for i in range(28)] if k else []
        faces += [tuple(range(28)), tuple(range(84, 112))]
        m.add(wood, verts, faces, [[(verts[i].dot(hang) / 2.3, verts[i].dot(along) / 1.16) for i in f] for f in faces])
        m.bar(iron, at - hang * 1.40 * r + axle * s * .061, at + hang * 1.62 * r + axle * s * .061, .034, .008, along)
    m.lathe(iron, at, axle, [(0, -.080), (.021, -.080), (.021, -.066), (.012, -.064), (.012, .064), (.021, .066), (.021, .080), (0, .080)], 14)
    m.lathe(iron, at, axle, [(.018, -.018), (.80 * r, -.018), (.90 * r, -.018), (.78 * r, -.006), (.78 * r, .006), (.90 * r, .018), (.80 * r, .018), (.018, .018)], 28)
    m.lathe(iron, at + hang * 1.62 * r, axle, [(0, -.070), (.014, -.070), (.014, .070), (0, .070)], 10)


def wire(m, iron, points, r, n=10):
    points = [Vector(p) for p in points]
    way = (points[-1] - points[0]).normalized()
    m.sweep(iron, points, round_bar(r, n), side=Vector((1, 0, 0)) if abs(way.x) < .8 else UP)


def hook(m, iron, at):
    """A ball weight, a swivel and a hook on the end of a fall, as on the cranes."""
    low = at - UP * .70
    ball = [(.105 * math.sin(math.radians(a)), .105 * math.cos(math.radians(a)) - .32) for a in range(18, 171, 12)]
    m.lathe(iron, at, UP, [(0, .0), (.016, .0), (.024, -.05), (.026, -.17), (.026, -.215), *ball, (.022, -.43), (.022, -.445), (.030, -.455), (.030, -.50), (0, -.505)], 28)
    line = curve([low + Vector(p) for p in ((0, .21, 0), (0, .115, 0), (0, .066, .048), (0, 0, .072), (0, -.052, .050), (0, -.072, 0), (0, -.052, -.050), (0, 0, -.073), (0, .046, -.084))], 5)
    last = len(line) - 1
    size = lambda i: .014 + .011 * math.sin(math.pi * min(1, i / last * 1.05)) - .008 * max(0, i / last - .8) / .2
    m.sweep(iron, line, lambda i: round_bar(size(i), 12), side=(1, 0, 0))


# ---- The large parts -------------------------------------------------------------------------
def derrick(m, buff, iron, wood, name, mast, s, head_y, head_z):
    heel_y = HEEL[name]
    pin, head = Vector((s * OUT, heel_y, mast.middle(heel_y).z)), Vector((s * HEAD_OUT, head_y, head_z))
    run = head - pin
    long, ahead = run.length, run.normalized()
    level = Vector((ahead.x, 0, ahead.z)).normalized()
    side = UP.cross(level)
    side = side if side.x > 0 else -side
    up = side.cross(ahead)
    up = up if up.y > 0 else -up

    # Bracket on the mast: two shelves with a gudgeon pin through them
    inner = s * (mast.radius(heel_y) - .06)
    for dy in (-.15, .15):
        shape = [(inner, -.21), (s * (OUT - .02), -.085)] + [(s * (OUT + .085 * math.sin(a)), -.085 * math.cos(a)) for a in [math.pi * i / 10 for i in range(1, 10)]] + [(s * (OUT - .02), .085), (inner, .21)]
        m.prism(buff, [(x, heel_y + dy, pin.z + z) for x, z in shape], (0, .034, 0))
        web = [(inner, dy), (s * (OUT - .10), dy), (inner, dy + math.copysign(.24, dy))]
        m.prism(buff, [(x, heel_y + y, pin.z) for x, y in web], (0, 0, .024))
    m.lathe(iron, pin, UP, [(0, -.225), (.026, -.225), (.050, -.215), (.050, -.170), (.034, -.168), (.034, .168), (.056, .170), (.056, .205), (.030, .222), (0, .225)], 24)
    # Gooseneck: a boss on the pin, and a fork that holds the heel on a level bolt
    m.lathe(iron, pin, UP, [(.034, -.115), (.078, -.115), (.084, -.105), (.084, .105), (.078, .115), (.034, .115)], 28)
    knuckle = pin + ahead * .26
    m.sweep(iron, [pin + ahead * .05, pin + ahead * .16, knuckle], flat(.075, .13, .012), side=side)
    m.lathe(iron, knuckle, side, [(0, -.105), (.036, -.105), (.036, -.082), (.024, -.080), (.024, .080), (.036, .082), (.036, .105), (0, .105)], 18)
    for k in (-1, 1):
        m.bar(iron, knuckle - ahead * .055 + side * k * .056, knuckle + ahead * .36 + side * k * .056, .11, .026, up, .005)
    # The spar, thickest a little below its middle
    start, end = .34, long - .02
    fat = lambda t: .088 + .062 * math.sin(math.pi * min(1, t ** .85)) ** .75
    m.lathe(buff, pin, ahead, [(0, start)] + [(fat(i / 28), start + (end - start) * i / 28) for i in range(29)] + [(0, end)], 32)
    for at, wide in ((start + .035, .07), (start + .33, .045), (long * .36, .05), (long * .68, .05), (end - .52, .045)):
        r = fat((at - start) / (end - start))
        m.lathe(iron if wide > .06 or at > long * .9 else buff, pin + ahead * at, ahead, [(r - .01, -wide / 2), (r + .010, -wide / 2), (r + .013, -wide / 2 + .004), (r + .013, wide / 2 - .004), (r + .010, wide / 2), (r - .01, wide / 2)], 32)
    # Head band with four eyes
    r = fat(1.0) + .016
    m.lathe(iron, pin + ahead * (end - .10), ahead, [(r - .03, -.055), (r, -.055), (r + .003, -.050), (r + .003, .050), (r, .055), (r - .03, .055)], 32)
    m.lathe(iron, pin + ahead * end, ahead, [(r - .012, -.03), (r - .012, .006), (r - .030, .020), (0, .028)], 32)
    for way in (up, -up, side, -side):
        eye(m, iron, pin + ahead * (end - .10) + way * (r + .030), way, .030, .011)

    # Topping lift, from the head to its own band under the nest
    top = topping_lug(name, mast, s, head_z)
    a = pin + ahead * (end - .10) + up * (r + .062)
    way = (top - a).normalized()
    shackle(m, iron, a, way)
    socket(m, iron, a + way * .085, way, .013)
    wire(m, iron, [a + way * .25, top - way * .33], .013)
    socket(m, iron, top - way * .10, -way, .013)
    shackle(m, iron, top, -way)

    # Fall: hook, wire over the head block, down along the spar, round the heel block to a cleat
    b = pin + ahead * (end - .10) - up * (r + .060)
    shackle(m, iron, b, -UP)
    middle = b - UP * .275
    block(m, wood, iron, middle, side, UP)
    q = .094
    out = math.copysign(1, ahead.z)
    hang = middle + level * q
    lead = pin + ahead * .75 - up * .27
    down = (lead - middle).normalized()
    turn = [middle + (UP * math.sin(t) + level * math.cos(t)) * q for t in [math.radians(d) for d in range(0, 126, 14)]]
    low = Vector((hang.x, head.y - HOOK_DROP + .72, hang.z))
    wire(m, iron, [low, hang] + turn[1:] + [lead + UP * q * .8 - down * .02], .010)
    hook(m, iron, low + UP * .02)
    block(m, wood, iron, lead, side, (pin + ahead * .75 - lead).normalized(), .10)
    eye(m, iron, pin + ahead * .75 - up * (fat(.05) + .022), -up, .024, .009)
    m.lathe(iron, pin + ahead * .75, ahead, [(fat(.05) - .01, -.03), (fat(.05) + .012, -.03), (fat(.05) + .012, .03), (fat(.05) - .01, .03)], 32)
    # Belaying cleat on the mast, high enough to clear a visitor's head
    y = heel_y - .95
    foot = mast.middle(y) + Vector((s * mast.radius(y), 0, 0))
    m.sweep(iron, [foot + Vector((s * .055, d, 0)) for d in (-.17, -.10, .10, .17)], lambda i: round_bar(.012 if i in (0, 3) else .021, 12), side=(0, 0, 1))
    for d in (-.05, .05):
        m.lathe(iron, foot + UP * d, (s, 0, 0), [(.030, -.03), (.030, .006), (.018, .014), (.017, .06)], 14)
    wire(m, iron, [lead - UP * .08 + Vector((0, 0, -out * .05)), foot + Vector((s * .075, .12, 0)), foot + Vector((s * .080, -.10, 0))], .010)
    for i in range(4):          # Turns of the fall on the cleat
        lean = .06 if i % 2 else -.06
        ring = [foot + Vector((s * (.055 + .034 * math.cos(t)), lean * math.sin(t) + (i - 1.5) * .024, .034 * math.sin(t))) for t in [TAU * k / 16 for k in range(16)]]
        m.sweep(iron, ring, round_bar(.010, 8), side=UP, closed=True)


def yard(m, buff, iron, white, name, mast):
    middle = yard_middle(name)
    side = Vector((1, 0, 0))
    half = 3.2
    rows = [(0, -half)] + [(.105 - .048 * abs(2 * i / 24 - 1) ** 1.8, half * (2 * i / 24 - 1)) for i in range(25)] + [(0, half)]
    m.lathe(buff, middle, side, rows, 28)
    # Sling: a band on the mast, a crutch, and a hoop round the yard
    band(m, buff, mast, middle.y, .20, .024)
    m.lathe(iron, middle, side, [(.10, -.07), (.120, -.07), (.123, -.065), (.123, .065), (.120, .07), (.10, .07)], 28)
    back = mast.middle(middle.y) - Vector((0, 0, mast.radius(middle.y)))
    m.sweep(iron, [middle + Vector((0, 0, .10)), back + Vector((0, 0, .03))], flat(.10, .11, .012), side=side)
    top = mast.middle(middle.y + 1.9 if name == "Fore" else middle.y + 1.75)
    r = mast.radius(top.y)
    band(m, buff, mast, top.y, .11)
    for s in (-1, 1):
        end = middle + side * s * (half - .10)
        m.lathe(iron, end, side, [(.05, -.035), (.075, -.035), (.077, -.03), (.077, .03), (.075, .035), (.05, .035)], 24)
        a, b = end + UP * .10, top + Vector((s * (r + .055), 0, -.02))
        eye(m, iron, end + UP * .092, UP, .022, .008)
        eye(m, iron, b, Vector((s, 0, 0)), .028, .010)
        way = (b - a).normalized()
        socket(m, iron, a + way * .03, way, .008)
        socket(m, iron, b - way * .03, -way, .008)
        wire(m, iron, [a + way * .2, b - way * .2], .008, 8)
        # Aerial: a hoop on the yard, a strop and three porcelain insulators, out to the wire
        for k, x in enumerate(AERIAL_X):
            size = .105 - .048 * (x / half) ** 1.8
            spot = middle + side * s * x
            m.lathe(iron, spot, side, [(size - .01, -.022), (size + .010, -.022), (size + .010, .022), (size - .01, .022)], 24)
            wire_a, wire_b = AERIALS(s)[k]
            to = wire_a if name == "Fore" else wire_b
            out = Vector((0, 0, 1 if name == "Fore" else -1))
            root = spot + out * (size + .025)
            eye(m, iron, root, out, .022, .008)
            way = (to - root).normalized()
            gap = (to - root).length
            m.lathe(iron, root, way, [(.007, .01), (.007, gap + .02), (0, gap + .02)], 8)
            for j in range(3):
                m.lathe(white, root + way * (.12 + j * .125), way, [(.007, -.045), (.020, -.045), (.026, -.036), (.024, -.018), (.040, -.010), (.044, 0), (.040, .010), (.024, .018), (.026, .036), (.020, .045), (.007, .045)], 20)


def light(m, buff, iron, brass, glow, name, mast):
    """A masthead lantern on a shelf before the mast. It shows ahead only: see deck_lamps.gd."""
    y = LIGHT[name]
    r = mast.radius(y)
    at = mast.middle(y) - Vector((0, 0, r + .23))
    foot = y - .20
    # Shelf with a rounded front, a lip, and two brackets under it
    back = mast.middle(foot).z - r + .05
    shape = [(-.19, back), (-.19, at.z)] + [(.19 * -math.cos(a), at.z - .19 * math.sin(a)) for a in [math.pi * i / 16 for i in range(1, 16)]] + [(.19, at.z), (.19, back)]
    m.prism(buff, [(x, foot - .012, z) for x, z in shape], (0, .020, 0))
    m.sweep(buff, [(x, foot + .002, z) for x, z in shape], flat(.034, .010, .003), side=UP)
    for x in (-.11, .11):
        m.prism(buff, [(x, foot - .02, back), (x, foot - .02, at.z - .10), (x, foot - .05, at.z - .10), (x, foot - .34, back + .02)], (.014, 0, 0))
    band(m, buff, mast, foot - .30, .07)
    band(m, buff, mast, y + .17, .07)
    # Lantern: base with a bayonet ring, ribbed glass, guard rods, and a hood with its chimney
    base = Vector((at.x, foot, at.z))
    m.lathe(brass, base, UP, [(0, -.002), (.128, -.002), (.132, .004), (.132, .030), (.124, .038), (.124, .058), (.134, .062), (.134, .076), (.118, .084), (0, .084)], 40)
    ribs = [(.092, .080)]
    for i in range(9):
        h = .084 + i * .0265
        ribs += [(.099, h), (.107 + .006 * math.sin(math.pi * (i + .5) / 9), h + .013)]
    m.lathe(glow, base, UP, ribs + [(.099, .3225), (.092, .326)], 40)
    m.lathe(brass, base, UP, [(0, .320), (.120, .320), (.136, .326), (.136, .340), (.124, .346), (.118, .372), (.078, .408), (.056, .414), (.056, .452), (.082, .456), (.086, .462), (.060, .484), (.020, .496), (0, .498)], 40)
    for i in range(6):
        a = TAU * (i + .5) / 6
        x, z = .127 * math.cos(a), .127 * math.sin(a)
        m.sweep(brass, [base + Vector((x, .070, z)), base + Vector((x, .332, z))], round_bar(.0048, 8), side=(1, 0, 0))
    m.sweep(brass, [base + Vector((.075 * math.cos(a), .455 + .115 * math.sin(a), 0)) for a in [math.pi * i / 14 for i in range(15)]], round_bar(.0055, 8), side=(0, 0, 1))
    # Boards on both sides keep the light off the mast and the deck astern
    for s in (-1, 1):
        m.prism(iron, [(s * .175, foot, back + .02), (s * .175, foot, at.z + .02), (s * .175, foot + .36, at.z + .02), (s * .175, foot + .40, back + .02)], (.008, 0, 0))
    # Its electric cable, in a pipe down the mast
    pipe = [Vector((.07, foot - .012, back - .06)), Vector((.07, foot - .10, back - .045))]
    pipe += [mast.middle(h) - Vector((-.07, 0, mast.radius(h) + .016)) for h in (foot - .42, foot - 2.4, foot - 4.6)]
    m.sweep(iron, curve(pipe, 4), round_bar(.013, 10), side=(1, 0, 0))
    for h in (foot - .9, foot - 2.1, foot - 3.3, foot - 4.5):
        c = mast.middle(h) - Vector((-.07, 0, mast.radius(h) + .012))
        m.sweep(iron, [c + Vector((x, 0, z)) for x, z in ((-.045, .012), (-.018, .010), (-.014, -.010), (0, -.020), (.014, -.010), (.018, .010), (.045, .012))], flat(.028, .005, .001), side=UP)


def rigging(m, buff, iron, name, mast):
    """A band for each pair of wires, and what joins the wires to the mast and the deck."""
    for s in (-1, 1):
        for a, b, sag, r in SHROUDS(name, s):
            if s > 0:
                band(m, buff, mast, a.y, .13, .026)
            root = mast.middle(a.y)
            out = Vector((a.x - root.x, 0, a.z - root.z)).normalized()
            m.sweep(buff, [a - out * .16, a + out * .012], oval(.085, .024, .010), side=UP)
            # The wire hangs a little, so it leaves both ends at a slant of its own.
            way = (b - a - UP * 4 * sag).normalized()
            shackle(m, iron, a, way, .024)
            socket(m, iron, a + way * .07, way, r)
            if sag < .2:
                back = (a - b - UP * 4 * sag).normalized()
                screw(m, iron, b + back * .17, back, r)
                m.lathe(iron, b + UP * .14, UP, [(.09, -.04), (.09, .012), (.082, .020), (.034, .024), (.030, .07)], 24)


def ladder(m, iron, mast, foot, top):
    """Up the after side of the foremast to the nest. Flat stiles, and round rungs riveted in."""
    low, high = Vector(foot), Vector(top)
    way = (high - low).normalized()
    for s in (-1, 1):
        x = Vector((s * .19, 0, 0))
        m.sweep(iron, [low + x, high + x], flat(.052, .012, .003), side=(0, 0, 1))
    count = int((high - low).length / .305)
    for i in range(1, count):
        at = low + way * (.305 * i)
        m.lathe(iron, at, (1, 0, 0), [(0, -.205), (.012, -.203), (.015, -.197), (.0105, -.196), (.0105, .196), (.015, .197), (.012, .203), (0, .205)], 12)
    stands = 9
    for i in range(stands):
        at = low.lerp(high, (i + .35) / stands)
        middle = mast.middle(at.y)
        r = mast.radius(at.y)
        band(m, buff_of[m], mast, at.y, .055, .012)
        for s in (-1, 1):
            back = math.sqrt(r * r - .19 ** 2)
            m.sweep(iron, [(s * .19, at.y, middle.z + back - .02), (s * .19, at.y, at.z - .02)], flat(.045, .014, .003), side=UP)
            m.dome(iron, Vector((s * .196, at.y, at.z)), (s, 0, 0), .012, .008)


buff_of = {}
NEST_Y0, NEST_Y1, NEST_R = 27.63, 29.55, .981


def nest(m, buff, iron, white, mast):
    """Outside the Crow's Nest: angle bars and rivets on its plates, and the brackets that carry it."""
    middle = lambda y: Vector((0, y, -89.945 + (y - 27.6) * .0175))
    lean = Vector((0, 1, .0175)).normalized()
    around = lambda y, r, a: middle(y) + Vector((r * math.sin(a), 0, -r * math.cos(a)))
    for y, high in ((27.70, .07), (28.42, .055), (29.44, .055)):
        h = high / 2
        m.lathe(white, middle(y), lean, [(NEST_R - .012, -h), (NEST_R + .009, -h), (NEST_R + .012, -h + .003), (NEST_R + .012, h - .003), (NEST_R + .009, h), (NEST_R - .012, h)], 72)
        for i in range(48):
            a = TAU * (i + .5) / 48
            m.dome(white, around(y, NEST_R + .012, a), Vector((math.sin(a), 0, -math.cos(a))), .010, .007, 8)
    # Butt straps where the plates meet, clear of the bell's bracket
    for a in [math.radians(d) for d in (0, 120, 240)]:
        out = Vector((math.sin(a), 0, -math.cos(a)))
        side = Vector((math.cos(a), 0, math.sin(a)))
        m.sweep(white, [around(y, NEST_R + .002, a) for y in (27.735, 29.41)], flat(.10, .014, .003), side=side)
        for i in range(14):
            for s in (-1, 1):
                m.dome(white, around(27.80 + i * .12, NEST_R + .008, a) + side * s * .030, out, .009, .006, 8)
    # Knees from a clamp on the mast to the floor. The ladder comes up between two of them.
    clamp = 27.02
    band(m, buff, mast, clamp, .20, .026)
    root = mast.middle(clamp)
    for i in range(6):
        a = math.radians(30 + 60 * i)
        out, side = Vector((math.sin(a), 0, -math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
        r = mast.radius(clamp)
        under = 27.592
        tip = middle(under) + out * .90
        inner = mast.middle(under) + out * (r - .02)
        low = root + out * (r - .01) - UP * .08
        bow = curve([low, low.lerp(tip, .45) + UP * -.035 + out * .04, tip - UP * .05], 7)
        m.prism(white, [Vector((inner.x, under, inner.z)), *reversed([Vector(p) for p in bow]), ] , side * .014)
        m.sweep(white, bow, flat(.062, .010, .002), side=side)
        m.sweep(white, [Vector((inner.x, under - .006, inner.z)), Vector((tip.x, under - .006, tip.z))], flat(.062, .010, .002), side=side)
        for s in (-1, 1):
            m.dome(buff, root + out * (r + .026) + side * s * .055 + UP * .05, out, .014, .010, 6)
            m.dome(buff, root + out * (r + .026) + side * s * .055 - UP * .05, out, .014, .010, 6)
    # The telephone's cable: a small box behind the instrument, and a pipe down to the mast
    a = math.atan2(.940, .342)
    out, side = Vector((math.sin(a), 0, -math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
    box = around(28.86, NEST_R, a)
    rows = [(1.0, -.02), (1.0, .040), (.94, .048), (1.08, .049), (1.08, .058), (1.02, .064)]
    ring = [(x * .052 + .022 * math.cos(math.radians(d)), y * .072 + .022 * math.sin(math.radians(d))) for x, y, d0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)) for d in range(d0, d0 + 91, 18)]
    n = len(ring)
    verts = [box + out * d + side * (u * k) + UP * (v * k) for k, d in rows for u, v in ring]
    faces = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n)] + [tuple(range(n)), tuple(range((len(rows) - 1) * n, len(rows) * n))]
    m.add(white, verts, faces, [[(0, 0)] * len(f) for f in faces])
    for u, v in ((-.054, -.074), (.054, -.074), (-.054, .074), (.054, .074)):
        m.dome(white, box + out * .063 + side * u + UP * v, out, .009, .007, 6)
    m.lathe(white, box + out * .030 - UP * .09, -UP, [(.022, -.01), (.022, .012), (.027, .013), (.027, .032), (.016, .036)], 14)
    r = mast.radius(26.9)
    pipe = [box + out * .030 - UP * .10, box + out * .034 - UP * .55, around(27.74, NEST_R + .046, a), around(27.56, NEST_R + .010, a), around(27.52, .75, a),
            mast.middle(27.40) + out * (mast.radius(27.4) + .10), mast.middle(27.18) + out * (r + .055), mast.middle(26.8) + out * (r + .018), mast.middle(22.0) + out * (mast.radius(22.0) + .016)]
    m.sweep(white, curve(pipe, 6), round_bar(.0125, 12), side=side)


def gear(name, buff, iron, brass, white, glow, wood):
    """Everything on one mast, "Fore" or "Main", in ship coordinates."""
    m = Machine("MastGear" + name)
    buff_of[m] = buff
    mast = FORE if name == "Fore" else MAIN
    heel = HEEL[name]
    band(m, buff, mast, heel, .42, .030, 56)
    for z in (-1, 1):           # The derrick band is in two halves, bolted fore and aft
        for x in (-.045, .045):
            at = mast.middle(heel) + Vector((x, 0, z * (mast.radius(heel) + .045)))
            m.sweep(buff, [at - UP * .20, at + UP * .20], flat(.030, .085, .004), side=(1, 0, 0))
        for dy in (-.14, 0, .14):
            at = mast.middle(heel) + Vector((0, dy, z * (mast.radius(heel) + .062)))
            m.lathe(iron, at, (1, 0, 0), [(0, -.098), (.019, -.098), (.019, -.078), (.011, -.076), (.011, .062), (.019, .062), (.019, .084), (0, .086)], 6)
    band(m, buff, mast, TOPPING[name], .13, .026)
    for s, y, z in DERRICKS[name]:
        derrick(m, buff, iron, wood, name, mast, s, y, z)
        top = topping_lug(name, mast, s, z)
        out = top - mast.middle(TOPPING[name])
        m.sweep(buff, [top - out.normalized() * .16, top + out.normalized() * .012], oval(.085, .024, .010), side=UP)
    yard(m, buff, iron, white, name, mast)
    light(m, buff, iron, brass, glow, name, mast)
    rigging(m, buff, iron, name, mast)
    if name == "Fore":
        nest(m, buff, iron, white, mast)
        ladder(m, iron, mast, (0, 11.58, -89.955), (0, 27.60, -89.41))
    return m.build()
