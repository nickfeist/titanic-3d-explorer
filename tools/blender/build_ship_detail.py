"""Batch fine detail for the aligned KantLex exterior. All lengths are in metres.

Run in Blender after align_exterior_model.py. Keep the source hull unmodified
and the swappable exterior, its trim and rigging together in ExteriorVisualSlot.
"""
from math import ceil, cos, sin, tau
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, roughness=0.46, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = (*color, 1)
    shader.inputs['Metallic'].default_value = metallic
    shader.inputs['Roughness'].default_value = roughness
    return mat


ivory = material("Ivory enamel", (0.77, 0.74, 0.65))
dark = material("Graphite", (0.021, 0.028, 0.036), 0.46, 0.3)
wood = material("Teak rail", (0.16, 0.059, 0.024))
brass = material("Brass", (0.72, 0.43, 0.12), 0.28, 0.84)
canvas = material("BoatCanvas", (.63,.56,.434), .86)
seam = material("BoundCanvas", (.41,.325,.216), .84)
rope = material("Hemp", (0.31, 0.22, 0.14), 0.8)
lamp = material("Nightglow deck light", (0.86, 0.77, 0.59))
planks = material("deck_planks", (0.39, 0.24, 0.14), 0.56)
buoy_red = material("Detail_BuoyRed", (0.49, 0.025, 0.013), 0.55)
batches = {}


def emit(mat, verts, faces):
    points, polys = batches.setdefault(mat, ([], []))
    base = len(points)
    points.extend((x, -z, y) for x, y, z in verts)
    polys.extend(tuple(i + base for i in face) for face in faces)


def flush(name, bevel=0):
    for mat, (verts, faces) in batches.items():
        mesh = bpy.data.meshes.new(name + '_' + mat.name)
        mesh.from_pydata(verts, [], faces)
        mesh.materials.append(mat)
        obj = bpy.data.objects.new(mesh.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        if bevel:
            mod = obj.modifiers.new('Edge highlights', 'BEVEL')
            mod.width = bevel
            mod.segments = 2
            mod.angle_limit = 0.85
    batches.clear()


def box(mat, center, size):
    x, y, z = center
    w, h, d = size
    emit(mat, [(x + i*w/2, y + j*h/2, z + k*d/2)
               for k in (-1, 1) for j in (-1, 1) for i in (-1, 1)],
         [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3),
          (0, 4, 6, 2), (1, 3, 7, 5)])


def tube(mat, a, b, radius, n=8):
    axis = (Vector(b) - Vector(a)).normalized()
    u = axis.orthogonal().normalized() * radius
    v = axis.cross(u)
    ring = [u*cos(i*tau/n) + v*sin(i*tau/n) for i in range(n)]
    faces = [(i, (i+1) % n, (i+1) % n + n, i+n) for i in range(n)]
    emit(mat, [Vector(c) + p for c in (a, b) for p in ring],
         faces + [tuple(reversed(range(n))), tuple(range(n, 2*n))])


def stay(a, b, sag, radius=0.029, mat=dark, steps=12):
    prev = Vector(a)
    for i in range(1, steps + 1):
        t = i/steps
        cur = Vector(a).lerp(Vector(b), t)
        cur.y -= 4*t*(1-t)*sag
        tube(mat, prev, cur, radius, 6)
        prev = cur


# Deck-edge stations (Z, half beam, height) sampled on the aligned deck plates.
boat = [(-76.5,11.46,18.46), (-71.65,11.96,18.31), (-65.67,12.51,18.14),
        (-59.7,12.97,18), (-53.72,13.36,17.88), (-47.74,13.66,17.79),
        (-41.77,13.89,17.73), (-35.79,14.03,17.69), (-30,14.07,17.68),
        (53,14.07,17.68), (65.8,14.04,17.75), (75.77,13.86,17.86)]
bow = [(-133.55,.44,15.93), (-129.65,1.75,15.64), (-123.78,3.36,15.23),
       (-115.97,5.19,14.72), (-109.13,6.59,14.31), (-103.27,7.68,13.99), (-96.43,8.82,13.64)]
stern = [(102.53,12.09,12.78), (111.51,10.79,13.06), (117.5,9.6,13.26),
         (121.49,8.58,13.41), (125.49,7.29,13.57), (129.48,5.56,13.74),
         (131.48,4.37,13.82), (133.47,2.59,13.91), (134.38,0,13.95)]


def deck(z):
    return np.interp(z, *np.array(boat).T[[0, 2]])


def rail(points):
    prev = None
    for x, y, z in points:
        tube(ivory, (x,y-.02,z), (x,y+1,z), .025)
        tube(ivory, (x,y,z), (x,y+.095,z), .048)
        if prev:
            for dy in (.25, .50, .75, 1.0):
                off = Vector((0,dy,0))
                tube(wood if dy == 1 else ivory, prev + off, Vector((x,y,z)) + off,
                     .042 if dy == 1 else .015, 6)
        prev = Vector((x,y,z))


def guardrails(s):
    for stations in (boat, bow, stern):
        zs, xs, ys = np.array(stations).T
        samples = np.linspace(zs[0], zs[-1], ceil((zs[-1]-zs[0])/1.65) + 1)
        rail([(s*max(0,x-.115), y, z) for x,y,z in zip(np.interp(samples,zs,xs),
                                                       np.interp(samples,zs,ys), samples)])
    # Open A-Deck Promenade guardrail spanning the entire open section (Z = -19.5 .. 74.27)
    bzs, bxs, bys = np.array(boat).T
    a_samples = np.linspace(-19.5, 74.27, ceil((74.27 - (-19.5)) / 1.65) + 1)
    rail([(s*(np.interp(z, bzs, bxs) - 0.115), a_deck_y(z), z) for z in a_samples])
    rail([(s*6.54, deck(z)+2.75, z) for z in np.linspace(-72.1,-54.1,13)])
    # Forward A-Deck Brow side rails (Z=-80.70..-77.53)
    rail([(s*x, y, z) for z, x, y in [(-80.70, 10.88, 15.72), (-79.10, 11.12, 15.66), (-77.55, 11.34, 15.60)]])
    # Aft A-Deck Terrace side rails (Z=74.27..86.82)
    aft_zs = np.linspace(74.27, 86.82, 9)
    rail([(s*(np.interp(z, [74.27, 86.87], [13.92, 13.43]) - 0.115),
           np.interp(z, [74.27, 86.87], [14.94, 15.15]), z) for z in aft_zs])


def rigging(s):
    # Mast stays and shrouds, four-wire wireless aerial and downleads.
    z = -131 if s == 1 else -115
    stay((0,52.6,-89), (0,deck_height(z),z), .39)
    for top, base, x, y in [(-89,-91,8.5,10.48),(97,94,12,9.8)]:
        for j in range(4):
            stay((s*.15, 44-j*1.4, top-.31), (s*x,y-.14,base+j*1.38), .12, .025)
        stay((s*.12,49,top), (s*6.5,20.92,-71) if top < 0 else (s*8,17.85,75), .38)
    stay((0,50,97), (s*2,13.94,133), .48)
    for x in (s*2.9,s*.96):
        stay((x,50.1,-89.18), (x,47.42,96.75), 1.94, .025, steps=30)
        stay((x,48.2,-56), (s*1.3,20.9,-52), .24, .018)
    # Guys anchored at the black/buff bands.
    for z in (-58.6,-23.86,11.8,47.0):
        for dz in (-1,1):
            for j in range(3):
                end = z + dz*(5.0 + j*3.1)
                x = 6.53 if end < -54 else 9.61
                y = deck(end) + (2.73 if end < -54 else 0)
                stay((s*(2.75-.38*j),36.3,z+dz*(1+j*.77)), (s*x,y,end), .08, .026, steps=4)
                tube(dark,(s*x,y,end),(s*x,y+.17,end),.075)


def deck_height(z):
    return np.interp(z, *np.array(bow).T[[0,2]])


def wheelhouse(s):
    # The original model has its panel detail on the inside face.
    x, y, z = s*3.53,18.36,-73.17
    for k in (-1,1):
        box(wood,(x,y+1.06,z+k*.438),(.123,2.19,.095))
        for h in (.52,1.54):
            box(wood,(x,y+h,z+k*.31),(.044,.79,.042))
            box(wood,(x,y+h+k*.395,z),(.044,.04,.659))
    box(wood,(x,y+2.14,z),(.156,.13,1.05))
    box(ivory,(x,y+2.242,z),(.258,.065,1.17))
    box(brass,(x,y+.092,z),(.04,.153,.765))
    box(brass,(x,y+1.045,z+.319),(.072,.19,.06))
    tube(brass,(x+s*.065,y+1.06,z+.32),(x+s*.065,y+1.06,z+.171),.019)
    tube(brass,(x+s*.065,y+1.06,z+.32),(x,y+1.06,z+.32),.023)
    for h in (.26,1.0,1.84):
        tube(brass,(x+s*.051,y+h,z-.41),(x+s*.051,y+h+.124,z-.41),.018)
    # Cap and skirting return along the wheelhouse and bridge wings.
    for z0,z1 in [(-75.67,-73.68),(-72.67,-72.11)]:
        box(dark,(s*3.54,y+.039,(z0+z1)*.5),(.102,.194,z1-z0))
        tube(wood,(s*3.6,y+1,z0),(s*3.6,y+1,z1),.042,12)
        for d in (z0+.09,z1-.09):
            tube(brass,(s*3.49,y+1,d),(s*3.607,y+1,d),.028)
    for i in range(7):
        box(ivory,(s*(4.13+i*1.08),19.089,-76.46),(.068,1.27,.102))
    # Raised frames and mullions on the aft face of the bridge wing.
    box(wood,(s*10.03,19.97,-73.94),(.055,1.11,.084))
    box(wood,(s*10.03,20.16,-73.94),(1.47,.048,.084))
    box(ivory,(s*10.03,20.625,-73.93),(1.72,.078,.246))


def officers(s):
    # Raised sill, drip moulding, varnished sash and locking dogs.
    for i in range(7):
        z = -71.33 + 2.75*i
        y = deck(z)+1.39
        for sign in (-1,1):
            box(ivory, (s*6.624,y,z+sign*.34), (.071,.94,.078))
            box(wood, (s*6.61,y,z+sign*.285), (.086,.8,.042))
            box(ivory, (s*6.624,y+sign*.432,z), (.083,.076,.68))
            box(wood, (s*6.61,y+sign*.376,z), (.084,.052,.6))
            box(brass,(s*6.66,y-.25,z+sign*.29),(.024,.08,.023))
        box(ivory,(s*6.65,y+.485,z),(.16,.045,.84))
        box(wood,(s*6.61,y+.089,z),(.088,.041,.59))
        box(brass,(s*6.66,y+.089,z),(.026,.051,.099))
    for start,end in ((.0,2.91),(4.14,6.6)):
        box(dark,(s*(start+end)*.5,17.95,-53.89),(end-start,.14,.06))
    # Downpipes, coupling collars, cornice and toe plates.
    for z in (-72.09,-67.48,-62.29,-59.2,-54.13):
        y = deck(z)
        tube(ivory,(s*6.681,y,z),(s*6.681,y+2.64,z),.047,12)
        for dy in (.14,1.0,2.35):
            tube(ivory,(s*6.681,y+dy,z),(s*6.681,y+dy+.066,z),.058,12)
            box(dark,(s*6.626,y+dy+.033,z),(.048,.045,.15))
    for z, end in [(-72.25,-65.67),(-65.67,-59.7),(-59.7,-53.91)]:
        for dy, r, mat in [(.061,.068,dark),(2.58,.073,ivory),(2.69,.048,wood),(2.37,.019,brass)]:
            tube(mat,(s*6.625,deck(z)+dy,z),(s*6.625,deck(end)+dy,end),r,12)
    # Skirt, architraves and fittings on the aft-facing officers' doors.
    for x in (3.5*s,):
        for sign in (-1,1):
            box(ivory,(x+.44*sign,18.98,-53.9),(.092,2.18,.103))
        box(ivory,(x,20.08,-53.89),(1.08,.126,.156))
        box(brass,(x,17.985,-53.92),(.777,.14,.04))
        box(brass,(x+.31*s,18.95,-53.89),(.057,.21,.062))
        tube(brass,(x+.31*s,18.97,-53.852),(x+.19*s,18.97,-53.852),.019)
        for dy in (.52,1.56):
            for sign in (-1,1):
                box(wood,(x+.29*sign,17.89+dy,-53.922),(.03,.81,.05))
                box(wood,(x,17.89+dy+sign*.405,-53.922),(.61,.03,.05))


def marconi():
    for k in (-1,1):
        box(dark,(2.625,17.93,-52+k*1.32),(.053,.12,1.39))
        box(ivory,(2.645,19.32,-52+k*1.93),(.081,2.87,.088))
    box(wood,(2.647,20.7,-52),(.11,.083,4.04))
    box(ivory,(2.714,20.185,-52),(.29,.053,1.43))
    for y,z in ((19.38,-64.6),(19.22,-56.4)):
        pts = [(6.69,y+(.43+.034*sin(4*a)**2)*cos(a),z+(.43+.034*sin(4*a)**2)*sin(a))
               for a in np.linspace(0,tau,97)]
        for p,q in zip(pts,pts[1:]):
            tube(rope,p,q,.014)
        for i in range(4):
            a = i*tau/4
            box(brass,(6.68,y+.423*cos(a),z+.423*sin(a)),(.04,.052,.052))


def lifeboat(s, x, y, z, hook_x):
    # Fit the gunwale and chocks of the aligned forward standard lifeboats.
    def cover(d, u):
        # Loft along the measured gunwale. Roll over the edge and scallop
        # the hem between lashings. u = -1 inboard, +1 outboard.
        w = np.interp(d, [-3.85,-3.7,-3.5,-3.3,-2.9,-2.3,-1.7,-1.1,-.2,
                          .7,1.3,1.9,2.5,2.9,3.1,3.3,3.45],
                         [.06,.38,.56,.78,.94,1.12,1.25,1.30,1.32,
                          1.30,1.25,1.12,.94,.78,.56,.38,.06])
        a = abs(u)
        ripple = cos(tau*(d+.2)/.72)
        edge = y + .086 + .016*(d+.2)**2
        crown = (1-a**1.4)*(.30+.023*ripple)*min(1,w/.78)
        fold = .007*sin(23*d+4*u)*a + .004*cos(43*d-7*u)
        if a > 1:
            crown = -(a-1)*(.091-.019*ripple)
        return Vector((s*(x+np.sign(u)*min(1,a)*(w+.018)), edge+crown+fold, z+d))

    verts, faces = [], []
    across = [-2,-1.3] + list(np.linspace(-1,1,17)) + [1.3,2]
    stations = np.linspace(-3.85,3.45,101)
    for row,d in enumerate(stations):
        for col,u in enumerate(across):
            i = len(verts)
            verts.append(cover(d,u))
            n = len(across)
            if row and col:
                face = (i-n-1,i-1,i,i-n)
                faces.append(face if s > 0 else face[::-1])
    emit(canvas,verts,faces)
    for u in (-2,0,2):
        line = [cover(d,u) for d in stations]
        for a,b in zip(line,line[1:]):
            tube(seam,a,b,.008)
    for d in np.arange(-3.44,3.24,.72):
        line = [cover(d,u) for u in across]
        for a,b in zip(line,line[1:]):
            tube(seam,a,b,.005)
        for k in (-1,1):
            eye = cover(d,2*k)
            tube(brass,eye-Vector((.01,0,0)),eye+Vector((.01,0,0)),.023,12)
            tube(rope,eye,eye+Vector((-s*k*.046,-.134,.08)),.01)
    def rim(d, extra=0):
        return cover(d,-2) - Vector((s*extra,.034,0))

    # Looped grab lines and their beckets.
    previous_d = None
    for d in np.linspace(-3.36,3.15,10):
        hook = rim(d, .031)
        tube(dark,hook-Vector((s*.025,0,0)),hook+Vector((s*.085,0,0)),.022)
        if previous_d is not None:
            for step in range(1,10):
                t = step/9
                end = rim(previous_d + t*(d-previous_d), .031)
                end.y -= .186*4*t*(1-t)
                tube(rope,prev,end,.016)
                prev = end
        prev = hook
        previous_d = d
    # Paired gripes securing the boat to its cradle.
    for k in (-1,1):
        d = k*1.81
        a = rim(d,.045)
        b = Vector((s*(x-1.26),deck(z+d),z+d))
        box(dark,b + Vector((0,.046,0)),(.136,.09,.19))
        for j in (-.03,.03):
            offset = Vector((0,0,j))
            tube(rope,b+offset,a+offset,.019)
            line = [cover(d+j,u)+Vector((0,.018,0)) for u in across]
            tube(rope,a+offset,line[0],.019)
            for start,end in zip(line,line[1:]):
                tube(rope,start,end,.019)
            tube(rope,line[-1],(s*(x+1.25),deck(z+d),z+d+j),.019)
        tube(brass,b.lerp(a,.11),b.lerp(a,.27),.046,10)
        # Lower block cheeks, pin and paired slings on the original falls.
        hook = Vector((s*hook_x,y+.235-k*.096,z+4.20*k-.21))
        for j in (-1,1):
            cheek = hook+Vector((.131*j,.025,0))
            box(wood,cheek,(.032,.218,.168))
            tube(brass,cheek-Vector((.021,0,0)),cheek+Vector((.021,0,0)),.031,12)
            eye = cover(-.2+k*3.19,j)
            tube(dark,eye,eye+Vector((0,.065,0)),.032)
            tube(rope,hook,eye+Vector((0,.056,0)),.021)
        tube(dark,hook,hook+Vector((0,-.088,0)),.04)
        for dy in (.06,.18):
            tube(ivory,b+Vector((0,dy,0)),b+Vector((s*1.23,dy,0)),.046)


def deck_lamps(s):
    for z in range(-36,75,10):
        x = s*(13.49 if z == 74 else 13.74)     # The last stands clear of the corner of the rail
        y = deck(z)
        tube(ivory,(x,y,z),(x,y+2.19,z),.034)
        tube(brass,(x,y+2.14,z),(x,y+2.23,z),.119)
        tube(lamp,(x,y+2.23,z),(x,y+2.46,z),.10)
        tube(dark,(x,y+2.46,z),(x,y+2.54,z),.137)
    for z in (-69, -59, -49):
        x = s*np.interp(z,*np.array(boat).T[[0,1]]) - s*.25
        y = deck(z)
        tube(lamp,(x,y-.19,z),(x,y-.04,z),.105)
    # A-Deck Promenade overhead opal ceiling globes (enclosed & open promenade)
    for z in range(-70, 73, 12):
        y_ceil = deck(z) - 0.24
        x_prom = s * (11.2 if z < -55 else (11.8 if z < 50 else 12.6))
        tube(brass, (x_prom, y_ceil + 0.08, z), (x_prom, y_ceil + 0.01, z), 0.11, 10)
        tube(lamp, (x_prom, y_ceil - 0.12, z), (x_prom, y_ceil + 0.01, z), 0.095, 10)
    # Forecastle, Aft Terrace & Poop Deck lamp posts
    for z, x_abs, y_base in [
        (-122.0, 3.3, 15.11), (-106.0, 6.8, 14.13),
        (82.0, 13.1, 15.07), (108.0, 10.9, 12.94), (120.0, 8.7, 13.35),
    ]:
        x = s * x_abs
        tube(ivory, (x, y_base, z), (x, y_base + 2.15, z), 0.032)
        tube(brass, (x, y_base + 2.10, z), (x, y_base + 2.19, z), 0.11)
        tube(lamp, (x, y_base + 2.19, z), (x, y_base + 2.40, z), 0.092)
        tube(dark, (x, y_base + 2.40, z), (x, y_base + 2.48, z), 0.128)
    # Docking Bridge wing lamps
    tube(ivory, (s * 7.20, 16.52, 123.95), (s * 7.20, 18.25, 123.95), 0.028)
    tube(brass, (s * 7.20, 18.20, 123.95), (s * 7.20, 18.28, 123.95), 0.095)
    tube(lamp, (s * 7.20, 18.28, 123.95), (s * 7.20, 18.46, 123.95), 0.082)
    tube(dark, (s * 7.20, 18.46, 123.95), (s * 7.20, 18.53, 123.95), 0.115)


# --- Milestone 2A full exterior connectivity & hull-fitted details ---

def a_deck_y(z):
    return float(np.interp(z, [-77.5, -74.0, -60.0, -40.0, -30.0, 45.0, 60.0, 74.27],
                           [15.60, 15.50, 15.12, 14.82, 14.78, 14.78, 14.81, 14.94]))


def fwd_well_y(z):
    return float(np.interp(z, [-96.5, -91.0, -86.0, -80.8], [10.75, 10.50, 10.31, 10.14]))


def aft_well_y(z):
    return float(np.interp(z, [86.8, 92.0, 96.0, 102.5], [9.63, 9.72, 9.81, 9.97]))


def poop_y(z):
    return float(np.interp(z, [102.53, 110.0, 118.0, 124.0, 130.0, 134.3],
                           [12.79, 13.008, 13.278, 13.508, 13.758, 13.938]))


def rail_with_gaps(z, y, x0, x1, gaps):
    """Build a transverse guardrail along X at constant Z, leaving clean openings for stairs."""
    cuts = sorted(gaps)
    segs = []
    cur = x0
    for g0, g1 in cuts:
        if g0 > cur + 0.15:
            segs.append((cur, g0))
        cur = max(cur, g1)
    if x1 > cur + 0.15:
        segs.append((cur, x1))
    for a, b in segs:
        n = max(2, ceil((b - a) / 1.55) + 1)
        rail([(x, y, z) for x in np.linspace(a, b, n)])


def deck_cap_plate(z0, y0, hb0, z1, y1, hb1, steps=8):
    """Add a sheer-matched teak deck_planks plate (with ivory edge apron) over open B-Deck superstructure roofs."""
    zs = np.linspace(z0, z1, steps + 1)
    verts = []
    faces = []
    for i, z in enumerate(zs):
        t = i / steps
        y = y0 + (y1 - y0) * t
        hb = hb0 + (hb1 - hb0) * t - 0.08
        verts.append((-hb, y, z))
        verts.append((hb, y, z))
        if i > 0:
            k = i * 2
            # Upward-facing quad (+Z normal in Blender -> +Y normal in Godot)
            faces.append((k - 2, k, k + 1, k - 1))
    emit(planks, verts, faces)
    # Underside soffit & side skirt trim
    for i in range(steps):
        t0, t1 = i / steps, (i + 1) / steps
        za, zb = z0 + (z1 - z0) * t0, z0 + (z1 - z0) * t1
        ya, yb = y0 + (y1 - y0) * t0, y0 + (y1 - y0) * t1
        hba, hbb = hb0 + (hb1 - hb0) * t0 - 0.06, hb0 + (hb1 - hb0) * t1 - 0.06
        for s in (-1, 1):
            tube(ivory, (s * hba, ya - 0.05, za), (s * hbb, yb - 0.05, zb), 0.065, 6)
            tube(wood, (s * (hba - 0.08), ya + 0.005, za), (s * (hbb - 0.08), yb + 0.005, zb), 0.04, 6)
    for z_end, y_end, hb_end in ((z0, y0, hb0), (z1, y1, hb1)):
        box(ivory, (0.0, y_end - 0.08, z_end), (hb_end * 2.0 - 0.10, 0.14, 0.14))


def stair_flight(x_center, width, z_start, y_start, z_end, y_end, steps=14):
    """Build an Edwardian ship companionway stair flight (ivory stringers, teak treads, brass nosings, handrails)."""
    hw = width * 0.5
    dz = z_end - z_start
    dy = y_end - y_start
    run = abs(dz)
    step_d = max(0.24, run / steps)
    # Inclined steel stringer beams on both sides
    for side in (-1, 1):
        xs = x_center + side * hw
        tube(ivory, (xs, y_start - 0.06, z_start), (xs, y_end - 0.06, z_end), 0.058, 6)
        tube(ivory, (xs, y_start - 0.14, z_start), (xs, y_end - 0.14, z_end), 0.042, 6)
        # Handrail stanchions & teak top rail + intermediate bars
        posts = 5
        pts = []
        for k in range(posts + 1):
            t = k / posts
            pz = z_start + dz * t
            py = y_start + dy * t
            pts.append((xs, py, pz))
            tube(ivory, (xs, py - 0.04, pz), (xs, py + 0.96, pz), 0.022, 8)
            tube(brass, (xs, py + 0.95, pz), (xs, py + 1.00, pz), 0.032, 8)
        for a, b in zip(pts, pts[1:]):
            for h, r, m in ((0.30, 0.013, ivory), (0.62, 0.013, ivory), (0.97, 0.036, wood)):
                tube(m, (a[0], a[1] + h, a[2]), (b[0], b[1] + h, b[2]), r, 6)
    # Stepped teak treads with brass anti-slip nosing
    for i in range(steps):
        t = (i + 0.5) / steps
        tz = z_start + dz * t
        ty = y_start + dy * t
        box(wood, (x_center, ty - 0.018, tz), (width - 0.04, 0.038, step_d * 0.92))
        nose_z = tz + (0.44 * step_d if dz > 0 else -0.44 * step_d)
        box(brass, (x_center, ty + 0.002, nose_z), (width - 0.06, 0.012, 0.028))


def stair_landing(x0, x1, z0, z1, y, support_y, open_edges=()):
    """Elevated steel-and-teak mid-landing with ivory support stanchions and guardrails."""
    cx = 0.5 * (x0 + x1)
    cz = 0.5 * (z0 + z1)
    w = abs(x1 - x0)
    d = abs(z1 - z0)
    box(ivory, (cx, y - 0.08, cz), (w, 0.14, d))
    box(wood, (cx, y - 0.006, cz), (w - 0.06, 0.02, d - 0.06))
    # Support stanchions down to lower deck
    for sx in (x0 + 0.12, x1 - 0.12):
        for sz in (z0 + 0.12, z1 - 0.12):
            tube(ivory, (sx, support_y - 0.05, sz), (sx, y - 0.10, sz), 0.048, 8)
            tube(dark, (sx, support_y - 0.02, sz), (sx, support_y + 0.08, sz), 0.085, 8)
    # Perimeter guardrails on non-open edges
    edges = {
        'north': [(x0 + 0.06, y, z0 + 0.06), (cx, y, z0 + 0.06), (x1 - 0.06, y, z0 + 0.06)],
        'south': [(x0 + 0.06, y, z1 - 0.06), (cx, y, z1 - 0.06), (x1 - 0.06, y, z1 - 0.06)],
        'west':  [(x0 + 0.06, y, z0 + 0.06), (x0 + 0.06, y, z1 - 0.06)],
        'east':  [(x1 - 0.06, y, z0 + 0.06), (x1 - 0.06, y, z1 - 0.06)],
    }
    for key, pts in edges.items():
        if key not in open_edges:
            rail(pts)


def exterior_stairs_and_decks():
    # 1. Teak deck caps closing the open B-Deck superstructure roofs
    deck_cap_plate(-80.77, 15.72, 11.00, -77.53, 15.60, 11.45, steps=4)
    deck_cap_plate(74.27, 14.94, 13.92, 86.87, 15.15, 13.43, steps=8)

    # 2. All 6 exterior stair runs (port & starboard)
    for s in (-1, 1):
        # Run 1: Forecastle <-> Forward Well Deck
        stair_flight(s * 7.40, 1.50, -96.43, 13.64, -91.80, 10.55, steps=14)

        # Run 2: Forward Well Deck <-> Forward A-Deck Brow (open-sky U-switchback)
        # On both switchbacks the lower flight is the shorter, so its foot is 2 m from the bulkhead.
        stair_flight(s * 9.42, 1.30, -82.75, 10.20, -85.50, 12.25, steps=10)
        stair_flight(s * 7.75, 1.30, -85.50, 12.25, -80.77, 15.72, steps=16)
        lx0, lx1 = (7.00, 10.10) if s > 0 else (-10.10, -7.00)
        stair_landing(lx0, lx1, -86.80, -85.50, 12.25, 10.33, open_edges=('south',))

        # Run 3: Boat Deck Aft <-> Aft A-Deck Terrace
        stair_flight(s * 6.80, 1.70, 75.77, 17.86, 80.20, 15.04, steps=13)

        # Run 4: Aft A-Deck Terrace <-> Aft Well Deck (open-sky U-switchback)
        stair_flight(s * 9.00, 1.40, 86.87, 15.15, 91.55, 11.70, steps=16)
        stair_flight(s * 11.30, 1.40, 91.55, 11.70, 88.77, 9.66, steps=10)
        ax0, ax1 = (8.25, 12.10) if s > 0 else (-12.10, -8.25)
        stair_landing(ax0, ax1, 91.55, 92.95, 11.70, 9.73, open_edges=('north',))

        # Run 5: Aft Well Deck <-> Poop Deck
        stair_flight(s * 9.60, 1.50, 98.00, 9.85, 102.53, 12.81, steps=14)

        # Run 6: Poop Deck <-> Docking Bridge
        stair_flight(s * 5.20, 1.10, 119.00, 13.34, 122.97, 16.52, steps=14)

    # 3. Solid interior well-deck hull bulwarks & transverse under-deck bulkheads
    # (closes backface-culled single-sided hull plating when standing inside the well decks)
    for z_a, z_b, hb_a, hb_b, y_fn, top_a, top_b in [
        (-96.43, -80.77, 8.88, 10.94, fwd_well_y, 13.62, 12.97),
        (86.87, 102.53, 13.36, 12.14, aft_well_y, 12.41, 12.81),
    ]:
        segs = 8
        for s in (-1, 1):
            for i in range(segs):
                t0, t1 = i / segs, (i + 1) / segs
                za, zb = z_a + (z_b - z_a) * t0, z_a + (z_b - z_a) * t1
                xa, xb = s * (hb_a + (hb_b - hb_a) * t0), s * (hb_a + (hb_b - hb_a) * t1)
                ya_lo, yb_lo = y_fn(za) - 0.05, y_fn(zb) - 0.05
                ya_hi, yb_hi = top_a + (top_b - top_a) * t0, top_a + (top_b - top_a) * t1
                # Inward-facing quad + teak top cap rail
                verts = [(xa, ya_lo, za), (xb, yb_lo, zb), (xb, yb_hi, zb), (xa, ya_hi, za)]
                face = (0, 1, 2, 3) if s > 0 else (3, 2, 1, 0)
                emit(ivory, verts, [face])
                tube(wood, (xa - s * 0.03, ya_hi + 0.02, za), (xb - s * 0.03, yb_hi + 0.02, zb), 0.055, 6)
                # Structural bulwark ribs
                if i % 2 == 0:
                    tube(ivory, (xa - s * 0.06, ya_lo, za), (xa - s * 0.06, ya_hi, za), 0.045, 6)
    # Transverse white bulkheads under Forecastle break, Forward B-Deck, Aft B-Deck, and Poop break
    box(ivory, (0.0, 12.15, -96.48), (17.65, 2.95, 0.16))
    box(ivory, (0.0, 11.55, -80.74), (21.95, 2.86, 0.16))
    box(ivory, (0.0, 11.02, 86.84), (26.70, 2.82, 0.16))
    box(ivory, (0.0, 11.38, 102.56), (24.15, 2.86, 0.16))

    # 4. Transverse deck-break guardrails with crisp stair openings
    rail_with_gaps(75.69, 17.86, -13.75, 13.75, [(-7.68, -5.92), (5.92, 7.68)])
    rail_with_gaps(-96.43, 13.64, -8.70, 8.70, [(-8.18, -6.62), (6.62, 8.18)])
    rail_with_gaps(-80.70, 15.72, -10.88, 10.88, [(-8.44, -7.06), (7.06, 8.44)])
    rail_with_gaps(86.82, 15.15, -13.30, 13.30, [(-9.74, -8.26), (8.26, 9.74)])
    rail_with_gaps(102.53, 12.81, -11.95, 11.95, [(-10.38, -8.82), (8.82, 10.38)])
    # Docking Bridge perimeter rails (openings at X=±5.20 on forward edge)
    rail_with_gaps(123.02, 16.52, -7.36, 7.36, [(-5.78, -4.62), (4.62, 5.78)])
    rail_with_gaps(124.90, 16.52, -7.36, 7.36, [])
    for s in (-1, 1):
        rail([(s * 7.36, 16.52, 123.02), (s * 7.36, 16.52, 124.90)])


def foremast_and_crows_nest():
    # Steel access steps & platform from starboard Well Deck walkway to Foremast base collar
    y_well = fwd_well_y(-90.50)
    # Short 3-step steel gangway over hatch margin (X=2.85 -> 0.55 at Z=-90.50)
    box(dark, (1.68, y_well + 0.88, -90.50), (2.20, 0.08, 1.04))
    box(wood, (1.68, y_well + 0.93, -90.50), (2.10, 0.025, 0.96))
    for sx in (0.68, 2.68):
        for sz in (-90.96, -90.04):
            tube(ivory, (sx, y_well - 0.04, sz), (sx, y_well + 0.86, sz), 0.036, 8)
    # Step ramp up from starboard well deck (X=3.65 -> 2.75)
    for k in range(4):
        sx = 3.55 - k * 0.24
        sy = y_well + 0.16 + k * 0.22
        box(wood, (sx, sy, -90.50), (0.24, 0.035, 0.96))
        box(brass, (sx + 0.10, sy + 0.015, -90.50), (0.025, 0.012, 0.92))
    # A stringer each side carries the treads, from the deck to the platform
    for sz in (-90.98, -90.02):
        slope = Vector((-0.24, 0.22, 0)).normalized()
        up = Vector((slope.y, -slope.x, 0)) * 0.075
        a, b = Vector((3.76, y_well - 0.03, sz)), Vector((2.76, y_well + 0.887, sz))
        side = Vector((0, 0, 0.02))
        # Square to the slope, but cut level at the deck
        ends = [a - up + slope * 0.09, a + up + slope * 0.02, b + up, b - up]
        emit(ivory, [p + k * side for k in (-1, 1) for p in ends],
             [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
    # Side handrails on gangway
    for sz in (-90.98, -90.02):
        tube(ivory, (3.62, y_well, sz), (3.62, y_well + 0.98, sz), 0.022, 8)
        tube(ivory, (2.72, y_well + 0.90, sz), (2.72, y_well + 1.84, sz), 0.022, 8)
        tube(ivory, (0.66, y_well + 0.90, sz), (0.66, y_well + 1.84, sz), 0.022, 8)
        tube(brass, (3.62, y_well + 0.98, sz), (2.72, y_well + 1.84, sz), 0.026, 8)
        tube(brass, (2.72, y_well + 1.84, sz), (0.66, y_well + 1.84, sz), 0.026, 8)

    # Riveted steel mast access doorway collar & exterior iron ladder rungs ascending foremast
    box(dark, (0.52, y_well + 1.72, -90.50), (0.14, 1.62, 0.72))
    box(brass, (0.58, y_well + 1.72, -90.50), (0.05, 1.48, 0.58))
    box(dark, (0.60, y_well + 1.72, -90.50), (0.04, 1.38, 0.48))
    # Dogging handles on mast door
    for dy in (-0.36, 0.36):
        tube(brass, (0.62, y_well + 1.72 + dy, -90.28), (0.68, y_well + 1.72 + dy, -90.28), 0.016, 8)
        tube(brass, (0.68, y_well + 1.72 + dy, -90.28), (0.68, y_well + 1.72 + dy, -90.38), 0.014, 8)
    # Exterior ladder rails & rungs along aft side of foremast up to Crow's Nest
    for sx in (-0.19, 0.19):
        tube(dark, (sx, y_well + 1.1, -89.98), (sx, 27.60, -89.45), 0.022, 6)
    for step_y in np.arange(y_well + 1.4, 27.5, 0.36):
        t = (step_y - (y_well + 1.1)) / (27.60 - (y_well + 1.1))
        rz = -89.98 + t * (-89.45 - (-89.98))
        tube(dark, (-0.19, step_y, rz), (0.19, step_y, rz), 0.014, 6)
    # Brackets hold it to the mast
    for step_y in np.linspace(y_well + 2.0, 27.0, 8):
        rz = -89.98 + (step_y - (y_well + 1.1)) / (27.60 - (y_well + 1.1)) * 0.53
        for sx in (-0.19, 0.19):
            mast = -90.032 + (step_y - 12.0) * 0.0264        # Its aft side, measured
            box(dark, (sx, step_y, (rz + mast) / 2), (0.05, 0.03, rz - mast + 0.03))

    # Crow's Nest elevated lookout duckboard (Y=28.45 so eyes at 30.05m look 45cm over the 29.60m parapet!)
    y_cn = 28.45
    # Boards are cut to the round wall, which is nest_r inside, and round the mast.
    nest_z, nest_r, mast_r = -89.91, 0.955, 0.385

    def reach(r, d):
        return max(0.0, r*r - d*d) ** 0.5

    for i in range(9):
        gz = nest_z + (i - 4) * 0.205
        cuts = [gz + d * 0.0875 for d in np.linspace(-1, 1, 7)]
        outer = [reach(nest_r, z - nest_z) for z in cuts]
        inner = [reach(mast_r, z - nest_z + 0.02) for z in cuts]
        if max(outer) == 0:
            continue
        for side in ((-1, 1) if max(inner) > 0 else (0,)):
            ends = [(side * a if side else -b, side * b if side else b) for a, b in zip(inner, outer)]
            ring = [(min(e), z) for e, z in zip(ends, cuts)] + [(max(e), z) for e, z in reversed(list(zip(ends, cuts)))]
            n = len(ring)
            emit(wood, [(x, y_cn + h, z) for h in (-0.019, 0.019) for x, z in ring],
                 [tuple(range(n)), tuple(range(2*n - 1, n - 1, -1))] + [(k, k + n, (k + 1) % n + n, (k + 1) % n) for k in range(n)])
    # Brass-rimmed floor access hatch aft of the foremast (descent to Forward Well Deck)
    box(dark, (0.0, y_cn + 0.025, -89.30), (0.58, 0.04, 0.52))
    box(brass, (0.0, y_cn + 0.045, -89.30), (0.62, 0.025, 0.56))
    box(dark, (0.0, y_cn + 0.052, -89.30), (0.48, 0.022, 0.42))
    tube(brass, (-0.09, y_cn + 0.075, -89.45), (0.09, y_cn + 0.075, -89.45), 0.014, 8)
    # The lookout bell, telephone and glasses box are a separate moving model: build_lookout_bell.py


def hull_fitted_equipment():
    """Fit benches, lifebuoys, mushroom vents, drainage scuppers/pipes, and mooring gear across the ship."""
    def bench(x, y, z, facing_sign):
        # Edwardian slatted teak & iron bench aligned along Z
        for dz in (-0.72, 0.0, 0.72):
            box(dark, (x, y + 0.20, z + dz), (0.46, 0.44, 0.045))
            box(dark, (x - facing_sign * 0.22, y + 0.62, z + dz), (0.045, 0.48, 0.045))
        for i in range(3):
            box(wood, (x + facing_sign * (-0.13 + i * 0.13), y + 0.43, z), (0.10, 0.03, 1.76))
        for i in range(2):
            box(wood, (x - facing_sign * 0.21, y + 0.60 + i * 0.15, z), (0.03, 0.11, 1.76))

    def bollard_pair(x, y, z):
        box(dark, (x, y + 0.05, z), (0.58, 0.10, 1.42))
        for dz in (-0.38, 0.38):
            tube(dark, (x, y + 0.08, z + dz), (x, y + 0.62, z + dz), 0.155, 12)
            tube(dark, (x, y + 0.56, z + dz), (x, y + 0.66, z + dz), 0.185, 12)
            tube(brass, (x, y + 0.66, z + dz), (x, y + 0.69, z + dz), 0.08, 10)

    def coiled_hawser(x, y, z, r=0.46):
        for layer in range(3):
            yy = y + 0.055 + layer * 0.085
            pts = [(x + r * cos(a), yy, z + r * sin(a)) for a in np.linspace(0, tau, 25)]
            for p, q in zip(pts, pts[1:]):
                tube(rope, p, q, 0.042, 6)

    def mushroom_vent(x, y, z, h=0.92, r=0.22):
        tube(ivory, (x, y, z), (x, y + h, z), r * 0.55, 10)
        tube(dark, (x, y + h - 0.12, z), (x, y + h, z), r * 0.68, 10)
        tube(ivory, (x, y + h - 0.02, z), (x, y + h + 0.12, z), r, 12)
        tube(brass, (x, y + 0.02, z), (x, y + 0.08, z), r * 0.68, 10)

    def lifebuoy(x, y, z, facing, rail_drop=None):
        """A life preserver 7 cm in front of what holds it. (x, y, z) is on the wall, or on the
        inboard side of a rail. facing is the level direction it looks. On a rail, rail_drop is
        the height of the top bar above the middle of the ring; it hangs there on two straps."""
        out = Vector(facing).normalized()
        along = Vector((-out.z, 0, out.x))
        up = Vector((0, 1, 0))
        back = Vector((x, y, z))
        mid = back + out * .080
        pts = [mid + up * (.34*cos(a)) + along * (.34*sin(a)) for a in np.linspace(0, tau, 33)]
        for idx, (p, q) in enumerate(zip(pts, pts[1:])):
            tube(buoy_red if (idx % 8) < 2 else ivory, p, q, 0.068, 8)
            tube(rope, p + up * .06, q + up * .06, 0.012, 6)

        def strap(low, high, depth, width=.036):
            """An iron flat between two points given as (along, up, out) from the back."""
            spots = [back + along * a + up * h + out * o for a, h, o in (low, high)]
            run = (spots[1] - spots[0]).normalized()
            thick = run.cross(along).normalized() * depth / 2
            wide = along * width / 2
            emit(dark, [p + i * wide + j * thick for p in spots for j in (-1, 1) for i in (-1, 1)],
                 [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)])

        for a in (-.20, .20):
            low = -(.34**2 - a*a)**.5 - .083         # Just under the ring at this place
            top = -.16 if rail_drop is None else rail_drop
            strap((a, low - .002, .0045), (a, top, .0045), .008, .033)
            strap((a, low, .0), (a, low, .160), .008)
            strap((a, low - .002, .1545), (a, low + .075, .1545), .008, .033)
            if rail_drop is not None:                # Hooked over the teak rail
                strap((a, top - .003, .010), (a, top - .003, -.092), .008)
                strap((a, top - .001, -.0865), (a, top - .07, -.0865), .008, .033)

    # 1. Mooring gear & vents on Forecastle (bow) and Poop Deck (stern)
    for s in (-1, 1):
        # Forecastle bollards, Panama fairlead chocks, coiled hawsers & mushroom vents
        for z, x_abs in [(-123.5, 2.5), (-115.0, 4.4), (-102.9, 6.7)]:
            yb = deck_height(z)
            bollard_pair(s * x_abs, yb, z)
            # Fairlead chock near rail
            hx = np.interp(z, *np.array(bow).T[[0, 1]]) - 0.46
            box(dark, (s * hx, yb + 0.16, z), (0.34, 0.34, 0.88))
        coiled_hawser(s * 3.25, deck_height(-120.4), -120.4, 0.42)
        coiled_hawser(s * 6.0, deck_height(-100.5), -100.5, 0.48)
        mushroom_vent(s * 5.2, deck_height(-108.5), -108.5, 0.96, 0.24)
        # On the side rail just forward of the stairs, inboard, halfway between two posts
        zs, xs, ys = np.array(bow).T
        posts = np.linspace(zs[0], zs[-1], ceil((zs[-1]-zs[0])/1.65) + 1)
        z = (posts[-3] + posts[-2]) / 2
        lean = (xs[-1] - xs[-2]) / (zs[-1] - zs[-2])
        lifebuoy(s * (np.interp(z, zs, xs) - 0.115 - 0.046), deck_height(z) + 0.575, z, (-s, 0, lean), 0.471)

        # Poop Deck bollards, fairleads, hawsers, vents & benches
        for z, x_abs in [(109.4, 10.2), (115.9, 8.6), (126.0, 5.9)]:
            yp = poop_y(z)
            bollard_pair(s * x_abs, yp, z)
        coiled_hawser(s * 7.8, poop_y(113.0), 113.0, 0.46)
        coiled_hawser(s * 4.2, poop_y(129.5), 129.5, 0.42)
        mushroom_vent(s * 7.2, poop_y(106.0), 106.0, 0.92, 0.23)
        mushroom_vent(s * 6.4, poop_y(117.5), 117.5, 0.88, 0.22)
        lifebuoy(s * 6.62, 16.52 + 0.575, 124.90 - 0.046, (0, 0, -1), 0.471)

        # 2. A-Deck Promenade furniture, drainage channels, downpipes & lifebuoys
        for z in (-64.0, -48.0, -32.0, -14.0, 4.0, 22.0, 38.0):
            xa = 9.88 if z < -41.0 else 9.48
            bench(s * xa, a_deck_y(z), z, s)
        # On bare wall, clear of the windows and downpipes
        for z, wall in ((-57.1, 9.53), (-23.77, 8.93), (11.65, 8.93), (44.87, 8.93)):
            lifebuoy(s * wall, a_deck_y(z) + 1.55, z, (s, 0, 0))
        # Inner waterway gutter & downpipes along A-Deck Promenade
        # The gutter stops each side of the companionway door at z -53.25
        for z0, z1, xw, pipes in [(-76.8, -54.0, 9.55, (-72.8, -58.8)), (-52.5, -41.2, 9.55, (-44.1,)),
                                  (-41.0, 50.2, 9.14, (-37, -23, -9, 4.3, 19, 33, 47)), (50.4, 65.2, 11.66, (54.4,))]:
            tube(dark, (s * xw, a_deck_y(z0) + 0.05, z0), (s * xw, a_deck_y(z1) + 0.05, z1), 0.06, 6)
            for zp in pipes:
                ya = a_deck_y(zp)
                tube(ivory, (s * (xw + 0.04), ya, zp), (s * (xw + 0.04), ya + 2.86, zp), 0.042, 8)

        # 3. Boat Deck midship & aft drainage channels, downpipes & vents (the source model has this deck's benches)
        for z0, z1, xw in [(-28.2, -20.2, 4.24), (-20.0, 6.0, 5.54), (6.2, 15.5, 4.24), (15.6, 23.3, 5.04), (41.4, 51.35, 4.24)]:
            tube(dark, (s * xw, deck(z0) + 0.055, z0), (s * xw, deck(z1) + 0.055, z1), 0.062, 6)
            for zp in (z0 + 1.2, z1 - 1.2):
                yb = deck(zp)
                tube(ivory, (s * (xw + 0.04), yb, zp), (s * (xw + 0.04), yb + 2.55, zp), 0.042, 8)
        for z in (-34.0, 11.0, 32.0, 56.0, 68.0):
            xv = 11.4 if z < -28.0 else (8.4 if z < 26.0 else 8.8)
            mushroom_vent(s * xv, deck(z), z, 0.96, 0.24)
        # Aft Boat Deck lifebuoys on Funnel 4 casing & aft skylight
        lifebuoy(s * 4.22, deck(46.2) + 1.45, 46.2, (s, 0, 0))
        lifebuoy(s * 5.02, deck(19.5) + 1.45, 19.5, (s, 0, 0))

    # 4. Steam/condenser exhaust pipes rising up aft faces of working Funnels 1-3
    for fz, roof in ((-58.6, 20.66), (-23.86, 20.36), (11.8, 20.36)):
        for s in (-1, 1):
            # A bolted flange where each pipe comes through the roof
            tube(dark, (s * 0.42, roof - 0.02, fz + 4.08), (s * 0.42, roof + 0.022, fz + 4.08), 0.20, 32)
            tube(dark, (s * 0.42, roof, fz + 4.08), (s * 0.42, roof + 0.075, fz + 4.083), 0.132, 32)
            for i in range(6):
                a = (i + .5) * tau / 6
                tube(brass, (s * 0.42 + 0.166 * sin(a), roof + 0.01, fz + 4.08 + 0.166 * cos(a)),
                     (s * 0.42 + 0.166 * sin(a), roof + 0.038, fz + 4.08 + 0.166 * cos(a)), 0.014, 6)
            tube(brass, (s * 0.42, roof - 0.02, fz + 4.074), (s * 0.42, 40.8, fz + 4.85), 0.105, 10)
            for h in (25.0, 31.0, 37.0):
                t = (h - 20.4) / 20.4
                pz = fz + 4.08 + t * 0.77
                tube(dark, (s * 0.42, h, pz - 0.40), (s * 0.42, h, pz + 0.08), 0.045, 6)


for side in (-1,1):
    for spec in [
        (10.99,19.65,-61.8,10.87),(11.56,19.48,-53.3,11.45),(12.26,19.36,-44.8,11.85),
        (12.15,19.28,33.63,12.15),(12.15,19.28,42.13,12.15),(12.15,19.28,50.63,12.15),(12.15,19.30,59.13,12.15),
    ]:
        lifeboat(side,*spec)
    deck_lamps(side)
flush('BoatGear')
for face in bpy.data.objects['BoatGear_BoatCanvas'].data.polygons:
    face.use_smooth = True

for side in (-1,1):
    guardrails(side)
    rigging(side)
exterior_stairs_and_decks()
flush('RailingsAndStays')
for side in (-1,1):
    officers(side)
    wheelhouse(side)
marconi()
foremast_and_crows_nest()
hull_fitted_equipment()
flush('DeckhouseJoinery', .003)
result = bpy.ops.export_scene.gltf(filepath=str(ROOT / 'assets/models/props/ship_detail.glb'),
                          export_format='GLB', export_apply=True)
assert "FINISHED" in result
