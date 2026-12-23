"""Build the F02 sample sheet: every shared part and finish, in one 12 x 7 m room.
It is a test fixture. It resembles no room on the ship.

  blender --background --factory-startup --python-exit-code 1 \
      --python tests/fixtures/f02_build_sample_sheet.py [-- --quick]

Forward wall, port to starboard: boiler room, library, General Room. Aft wall:
boiler room, stateroom, third-class cabin. Labelled swatches stand in the middle.
"""
import math
import os
import shutil
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "tools", "blender"))
import interior_light
from interior_kit import UP, Frame, Kit, V
from interior_parts import *

NAME, CEIL = "f02_sample_sheet", 2.6
FINISHES = [["Sycamore", "Mahogany", "Tapestry", "Wilton", "Silk", "Enamel", "Porcelain", "CabinCarpet"],
            ["Floral", "PinePaint", "Dado", "Teak", "PatternTile", "CabinPaint", "SalmonLino", "Blanket"],
            ["BoilerPlate", "Lagging", "ChequerPlate", "Coal", "Ash", "RedLead", "GaugeGlass"]]
k = Kit()
lamps = []


def shell():
    for mat, x0, x1, z0, z1 in (("ChequerPlate", -6, -3.2, -3.5, 3.5), ("Wilton", -3.2, 1.6, -3.5, 0), ("CabinCarpet", -3.2, 1.6, 0, 3.5),
                                ("PatternTile", 1.6, 6, -3.5, 0), ("SalmonLino", 1.6, 6, 0, 3.5)):
        floor(k, "Room_" + mat, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)])
    k.poly("Room_White", [V(-6, CEIL, -3.5), V(6, CEIL, -3.5), V(6, CEIL, 3.5), V(-6, CEIL, 3.5)], -UP)
    # Blockers keep the live sun to the ports and windows.
    m = "Blocker"
    k.box(m, (0, CEIL + .3, 0), (13, .08, 8), 0, layer=k.plain)
    k.box(m, (-6.3, 1.3, 0), (.08, 3, 8), 0, layer=k.plain)
    k.box(m, (0, 1.3, 3.8), (13, 3, .08), 0, layer=k.plain)
    port_blocker(k, Frame((6, 0, -3.5), (0, 0, 1), (-1, 0, 0)), -.4, 7.4, -.2, CEIL + .3, [(.9, 1.5), (2.5, 1.5), (5.9, 1.5)])


def library():
    f = Frame((-3.2, 0, -3.5), (1, 0, 0), (0, 0, 1))
    k.rect("Room_Sycamore", f, 3.0, 4.8, 0, .86)
    wall_with_windows(k, f, 4.8, .86, CEIL, [1.1, 2.1], 1.05, 2.25, .72, "Room_Sycamore", arched=False)
    for u in (1.1, 2.1):
        window(k, f, u, 1.05, 2.25, .72, "Room_Sycamore", arched=False)
    dado(k, f, 0, 3.0, 0, 4, wall=True)
    k.run("RoomV_Sycamore", f, 0, 4.8, CEIL, Kit.CORNICE, up=False)
    curtain(k, f, .64, 1.08, 1.0, 2.36, "Room_Silk", tie=1.45, d=.12)
    curtain(k, f, 2.56, 2.12, 1.0, 2.36, "Room_Silk", tie=1.45, d=.12)
    pilaster(k, f, .22, .98, CEIL - .14, mat="Room_Sycamore")
    pilaster(k, f, 2.92, .98, CEIL - .14, mat="Room_Sycamore")
    door(k, f, 3.9, w=.86, h=2.05, mat="Room_Mahogany", sign="LIBRARY")
    column(k, -2.6, -1.9, 0, CEIL, .12, style="fluted", pedestal=.7)
    column(k, 1.3, -1.9, 0, CEIL, .12, style="ionic")
    beam(k, (-3.2, CEIL, -1.9), (1.6, CEIL, -1.9), .2, .2, "Room_White", "boxed")
    lamps.append((globe_lamp(k, (-.8, CEIL, -1.2)), 34, .03))


def general_room():
    f = Frame((1.6, 0, -3.5), (1, 0, 0), (0, 0, 1))
    boarding(k, f, 0, 4.4, 1.0, CEIL)
    boarding(k, f, 0, 4.4, 0, 1.0, "Room_Dado", .14)
    for u0, u1 in ((0, .23), (1.17, 4.4)):
        k.run("RoomV_Teak", f, u0, u1, .98, [(0, 0), (0, .02), (.02, .035), (.045, .035), (.06, 0)])
    door(k, f, .7, mat="Room_PinePaint", rows=((.07, .30), (.36, .60), (.66, .93)))
    with k.placed((3.6, 0, -3.14), -90):
        settee(k, 0, 0, 1, "Room_Teak", "Room_Tapestry", 1.6)
    s = Frame((6, 0, -3.5), (0, 0, 1), (-1, 0, 0))
    ports = [(.9, 1.5), (2.5, 1.5)]
    boarding(k, s, 0, 3.5, 1.0, CEIL, holes=[port_hole(*p) for p in ports])
    boarding(k, s, 0, 3.5, 0, 1.0, "Room_Dado", .14)
    k.run("RoomV_Teak", s, 0, 3.5, .98, [(0, 0), (0, .02), (.02, .035), (.045, .035), (.06, 0)])
    porthole(k, s, *ports[0], plate="Room_PinePaint", lining="Room_PinePaint")
    porthole(k, s, *ports[1], plate="Room_PinePaint", lining="Room_PinePaint", deadlight=None)
    lamps.append((bulkhead_lamp(k, s, 1.7, 1.75), 9, .02))
    for z in (-2.6, -.9):
        beam(k, (1.6, CEIL, z), (6, CEIL, z), mat="Room_PinePaint")
    column(k, 2.3, -.9, 0, CEIL - .16, .05, "Room_PinePaint", "plain")
    lamps.append((globe_lamp(k, (3.8, CEIL, -1.75), drop=.12), 34, .03))


def cabin():
    a = Frame((6, 0, 3.5), (-1, 0, 0), (0, 0, -1))
    boarding(k, a, 0, 4.4, 0, CEIL, "Room_CabinPaint", .13)
    s = Frame((6, 0, 0), (0, 0, 1), (-1, 0, 0))
    wall_with_ports(k, s, 0, 3.5, 0, CEIL, [(2.4, 1.5)], mat="Room_CabinPaint")
    porthole(k, s, 2.4, 1.5, lining="Room_CabinPaint")
    berth(k, a, .75)
    washbasin(k, a, 3.35, mat="Room_CabinPaint")
    beam(k, (1.6, CEIL, 1.6), (6, CEIL, 1.6), mat="Room_CabinPaint")
    pipe_run(k, [(5.86, .2, .35), (5.86, 2.3, .35), (5.86, 2.3, 3.35)], .032, "Room_CabinPaint", flanges=(1.0,), brackets=(2.9, 4.4), hang=(.14, 0, 0))
    lamps.append((globe_lamp(k, (3.6, CEIL, 1.1), .06), 26, .025))


def stateroom():
    a = Frame((1.6, 0, 3.5), (-1, 0, 0), (0, 0, -1))
    panelling(k, a, 0, 4.8, 0, CEIL, 6, rows=(1, 1.7))
    k.run("RoomV_Enamel", a, 0, 4.8, 0, Kit.SKIRTING, .016)
    berth(k, a, .9, mat="Room_Mahogany", end=berth_end_shaped, blanket="Room_Floral")
    curtain(k, a, 2.95, 3.35, .25, 2.2, "Room_Floral", d=.09)
    washbasin(k, a, 3.9, folding=True)
    lamps.append((bulkhead_lamp(k, a, .45, 1.8), 9, .02))
    lamps.append((globe_lamp(k, (-.8, CEIL, 1.6)), 30, .03))
    beam(k, (-3.2, CEIL, .8), (1.6, CEIL, .8), mat="Room_Enamel")


def boiler_room():
    f = Frame((-6, 0, -3.5), (1, 0, 0), (0, 0, 1))
    a = Frame((-3.2, 0, 3.5), (-1, 0, 0), (0, 0, -1))
    p = Frame((-6, 0, 3.5), (0, 0, -1), (1, 0, 0))
    k.rect("Room_BoilerPlate", f, 0, 2.8, 0, CEIL)
    k.rect("Room_BoilerPlate", a, 0, 2.8, 0, CEIL)
    k.rect("Room_BoilerPlate", p, 0, 7, 0, CEIL)
    for u in range(1, 24):
        for v in (.12, 2.45):
            rivet(k, "RoomV_BoilerPlate", p.at(u * .29, v), p.n, .016)
    pipe_run(k, [(-5.7, 2.25, 3.4), (-5.7, 2.25, -2.9), (-5.7, .3, -2.9)], .085, flanges=(1.6, 4.6), brackets=(.8, 5.4), hang=(0, .35, 0), valves=((3.0, (1, 0, 0)),))
    pipe_run(k, [(-5.8, 1.7, 3.4), (-5.8, 1.7, -2.4), (-3.5, 1.7, -2.4), (-3.5, 1.7, -3.5)], .035, "Room_Iron", flanges=(2.4,), brackets=(1.2, 4.8), hang=(-.2, 0, 0))
    # Gauge, for the glass and red lead finishes.
    k.lathe("RoomV_Brass", p.at(3.6, 1.35), [(.13, 0), (.13, .05), (.12, .06), (.11, .05), (.11, .04)], 36, p.n)
    k.lathe("RoomV_GaugeGlass", p.at(3.6, 1.35, .04), [(.112, 0), (.112, .004), (.004, .005)], 36, p.n)
    k.box("RoomV_RedLead", (-5.9, .75, .9), (.2, .5, .5), .02)
    for mat, x, z in (("RoomV_Coal", -5.2, -1.2), ("RoomV_Ash", -5.2, 1.9)):
        for i in range(170):
            r, t = .75 * math.sqrt(k.rng.random()), k.rng.random() * math.tau
            k.ball(mat, (x + r * math.cos(t), max(.03, .42 * (1 - r / .8)), z + r * math.sin(t)), .05 + .05 * k.rng.random(), 5, tuple(.7 + .6 * k.rng.random() for _ in range(3)))
    lamps.append((globe_lamp(k, (-4.4, CEIL, .2), drop=.2), 34, .03))


def swatches():
    """Stepped stand with a lightmapped tile, a vertex-lit ball and a name for each finish."""
    f = spot(-.8, 0, -.25, 180)
    for j, row in enumerate(FINISHES):
        y, d = .45 + j * .36, .30 - j * .16
        block(k, "RoomV_Ink", f, (-1.35, 1.35), (.0, y), (d - .16, d), .004)
        for i, name in enumerate(row):
            u = -1.15 + i * .328
            g = Frame(f.at(u, y, d - .13), f.u, f.n)
            k.rect("Room_" + name, g, -.15, .15, 0, .31, .012)
            block(k, "RoomV_Ink", g, (-.155, .155), (0, .315), (0, .010), .002)
            k.ball("RoomV_" + name, g.at(.095, .050, .066), .048, 20)
            k.letters("RoomV_China", name, f.at(u, y - .035, d + .001), f.u, UP, .040, .0006)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for build in (shell, library, general_room, cabin, stateroom, boiler_room, swatches):
        build()
    # The room's files belong to the fixture, not to the game's assets.
    work = os.path.join(bpy.app.tempdir, "f02")
    interior_light.ROOT = work
    for sub in ("textures", "models/interiors"):
        os.makedirs(os.path.join(work, sub), exist_ok=True)
    interior_light.finish(k, NAME, {PANE: 9}, (lamps, {GLOBE: 0}), REFLECT, size=1024, scale=(1, .8))
    split_moving(k, NAME)
    shutil.copy(os.path.join(work, "models/interiors", NAME + ".glb"), HERE)
    shutil.copy(os.path.join(work, "textures", NAME + "_light.png"), HERE)


main()
