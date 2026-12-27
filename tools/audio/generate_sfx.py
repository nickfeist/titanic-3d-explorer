"""
Deterministic, standard-library sound design for RMS Titanic 3D Explorer.
16-bit PCM, 44.1 kHz for close effects and 22.05 kHz for ambience and piano.
Diffuse beds are stereo. Point sources stay mono for positioning by Godot.

Usage:
  python3 tools/audio/generate_sfx.py
"""

import array
import cmath
import math
import os
import random
import struct
import sys
import wave

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "audio")
SR = 44100
TONE_SR = 22050


def write_wav(filename, samples, rate=SR, channels=1):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    peak = max(map(abs, samples))
    scale = 32767 * min(1.0, .92 / peak)
    data = array.array("h", (int(s * scale) for s in samples))
    if sys.byteorder != "little":
        data.byteswap()
    with wave.open(path, "wb") as wf:
        wf.setnchannels(channels)
        wf.setsampwidth(2)
        wf.setframerate(rate)
        wf.writeframes(bytes(data))
    print(f"[generate_sfx] Wrote {filename} ({len(samples)/channels/rate:.2f}s)")


def lowpass_onepole(samples, cutoff_hz):
    dt = 1.0 / SR
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y += alpha * (x - y)
        out[i] = y
    return out


def at_rms(samples, db):
    """Scale to an RMS level in dBFS."""
    rms = math.sqrt(sum(x * x for x in samples) / len(samples))
    return [x * 10.0 ** (db / 20.0) / rms for x in samples]


def stereo_loop(filename, centre, sides, level_db):
    """Keep the common pressure wave centred. Independent reflections and spray at the sides."""
    left, right = ([x + y for x, y in zip(centre, side)] for side in sides)
    power = sum(x*x + y*y for x, y in zip(left, right)) / (2 * len(left))
    peak = max(max(map(abs, left)), max(map(abs, right)))
    gain = min(.68 / peak, 10 ** (level_db / 20) / math.sqrt(power))
    write_loop(filename, [gain*x for x in left], [gain*x for x in right])


def spray(rng, out, at, strength, duration):
    """A sheet of water breaks up into progressively smaller, brighter bubbles."""
    count = int(440 * duration)
    for _ in range(count):
        x = rng.random() ** 1.6
        f = rng.uniform(310, 1430) * (1 + 2.5*x) * rng.uniform(.65, 1.4)
        start = int((at + duration*x) * TONE_SR)
        gain = strength * (1 - x) * rng.random() ** 2
        length = rng.uniform(.005, .018) * (900 / f) ** .55
        phase = 0
        for i in range(int(length * TONE_SR)):
            t = i / (length * TONE_SR)
            phase += math.tau * f * (1 + .16 * t) / TONE_SR
            out[(start + i) % len(out)] += gain * math.sin(phase) * t * math.exp(-7*t) * 16


def gen_ocean_wind():
    rng = random.Random(1912)
    seconds = 31
    n = seconds * TONE_SR
    surf = loop_noise(rng, n, 420.0, 40.0)
    air = loop_noise(rng, n, 1100.0, 200.0)
    swell, breeze = loop_drift(rng, n, 9), loop_drift(rng, n, 13)
    centre = [surf[i] * (.33 + .8 * swell[i]) + .24 * air[i] * (.6 + .6 * breeze[i]) for i in range(n)]
    sides = []
    for _ in range(2):
        gust = loop_drift(rng, n, 17)
        mist = loop_noise(rng, n, 2200, 190)
        sides.append([x * (.24 + .52 * g) for x, g in zip(mist, gust)])
    stereo_loop("ocean_wind_loop.wav", centre, sides, -29.0)


def gen_room_tone(filename, seed, hum_hz, brightness_hz, level_db):
    """Hull transmission under ventilation and reflections from the room's surfaces."""
    rng = random.Random(seed)
    n = (23 + seed % 7) * TONE_SR
    air = loop_noise(rng, n, brightness_hz, 38)
    structure = loop_noise(rng, n, 148, 42)
    resonant = bandpass(structure[-2048:] + structure, hum_hz, 6, TONE_SR)[2048:]
    drift = loop_drift(rng, n, 11)
    centre = [(a * .55 + b * .37 + c) * (.65 + .55 * d)
              for a, b, c, d in zip(air, structure, resonant, drift)]
    if filename == "marconi_room_tone.wav":
        # Dynamo whine changes load gently behind the operator's instruments.
        for i in range(n):
            phase = math.tau * hum_hz * i / TONE_SR + .8 * drift[i]
            centre[i] += (.21 * math.sin(phase) + .09 * math.sin(phase * 3)) * (.5 + drift[i])
    sides = []
    for _ in range(2):
        vents = loop_noise(rng, n, brightness_hz * 2, 150)
        side = [.42 * x for x in vents]
        # Faint movement beyond a bulkhead, with reflections from different distances.
        for _ in range(4):
            at = rng.uniform(0, n / TONE_SR)
            for j in range(rng.randint(2, 5)):
                add_strike(side, at + j*.49, [(132, 1, .041), (363, .39, .026),
                                             (725, .14, .014)], rng.uniform(.6, 1.6), .008)
        sides.append(side)
    stereo_loop(filename, centre, sides, level_db + 2)


def gen_sea_layer(filename, seed, seconds, high_hz, low_hz, surges, depth, level_db):
    rng = random.Random(seed)
    n = seconds * TONE_SR
    body = loop_noise(rng, n, high_hz, low_hz)
    swell, foam = loop_drift(rng, n, surges), loop_drift(rng, n, surges * 3)
    centre = [body[i] * (1 - depth + depth * swell[i] ** 2 * 2) * (.85 + .3 * foam[i]) for i in range(n)]
    if filename == "steam_hiss.wav":
        # A valve breathing under pressure, with a narrow edge to the escaping jet.
        jet = bandpass(body[-512:] + body, 3100, 5, TONE_SR)[512:]
        write_loop(filename, at_rms([(.4 + g*g) * (x + .7*y) for x, y, g in zip(centre, jet, foam)], level_db))
        return
    sides = []
    for _ in range(2):
        drift = loop_drift(rng, n, 4 * surges)
        side = loop_noise(rng, n, high_hz * 1.7, low_hz)
        side = [x * (.28 + .7 * d) for x, d in zip(side, drift)]
        if filename == "deck_wind.wav":
            # Soft eddies around the stays. No steady whistling note.
            for f in (340, 810):
                edge = bandpass(side[-2048:] + side, f, 14, TONE_SR)[2048:]
                side = [x + 2.8 * y * d*d for x, y, d in zip(side, edge, drift)]
        else:
            # Sharp bow spray, water folding back against the hull, slower broken wake.
            for _ in range(round(seconds * 2.6)):
                at = rng.uniform(0, seconds)
                size = rng.uniform(.24, 1) * (.6 + swell[int(at*TONE_SR)])
                add_strike(side, at, [(rng.uniform(78, 167), 1, .043),
                                      (rng.uniform(190, 360), .46, .027)], size * 1.7, .012)
                spray(rng, side, at + .017, size * depth * 3.1, rng.uniform(.08, .53))
        sides.append(side)
    stereo_loop(filename, centre, sides, level_db)


def gen_engine_hum():
    """Slightly different shaft speeds, paired valve knocks and hull-borne vibration."""
    rng = random.Random(1914)
    seconds = 32
    n = seconds * TONE_SR
    hull = loop_noise(rng, n, 105, 33)
    bearing = loop_noise(rng, n, 345, 95)
    turn = loop_drift(rng, n, 27)
    out = [.55*x + .12*y for x, y in zip(hull, bearing)]
    for revs in (39, 40):
        for i in range(n):
            phase = math.tau * revs * i / n + .55 * turn[i]
            out[i] += (.38 * math.sin(32 * phase) + .22 * math.sin(64 * phase)
                       + .11 * math.sin(96 * phase) + .31 * hull[i]) * (.75 + .25 * math.cos(3*phase))
        for stroke in range(revs * 3):
            at = seconds * (stroke + rng.uniform(-.027, .027)) / (revs * 3)
            add_strike(out, at, [(66,1,.059), (151,.5,.029), (281,.18,.019)],
                       rng.uniform(.54,1.37), .011)
    write_loop("engine_hum.wav", at_rms(out, -24))


def gen_halyard():
    """A rope tapping its staff at uneven times."""
    rng = random.Random(1401)
    seconds = 23
    n = seconds * TONE_SR
    rush = loop_noise(rng, n, 900.0, 250.0)
    out = [0.002 * x for x in rush]
    at = 0.4
    while at < seconds - 0.5:
        for k in range(rng.choice((1, 1, 2, 3))):
            hz = rng.uniform(620.0, 760.0)
            add_strike(out, at + k * rng.uniform(0.13, 0.22), [(hz, 1.0, 0.018), (hz * 2.7, 0.3, 0.008)], 0.11 * rng.uniform(0.4, 1.0))
        at += rng.uniform(0.6, 2.4)
        add_strike(out, at - .41, [(155, 1, .024), (363, .6, .015)], .045)
    write_loop("halyard_tap.wav", out)


def gen_funnel_roar():
    rng = random.Random(1402)
    seconds = 19
    n = seconds * TONE_SR
    deep = loop_noise(rng, n, 190.0, 35.0)
    throat = loop_noise(rng, n, 520.0, 260.0)
    drift = loop_drift(rng, n, 11)
    out = [(deep[i] + 0.35 * throat[i]) * (0.75 + 0.5 * drift[i]) for i in range(n)]
    stack = bandpass(deep[-2048:] + deep, 93, 5, TONE_SR)[2048:]
    write_loop("funnel_roar.wav", at_rms([x + 1.15*y for x,y in zip(out,stack)], -23))


def gen_creak(filename, seed, body_hz, slip_hz, dur_s):
    """A panel or a plate settling."""
    rng = random.Random(seed)
    out = [0.0] * int((dur_s + 0.3) * TONE_SR)
    add_creak(out, rng, 0.02, dur_s, slip_hz, body_hz, 1.0)
    friction(out, rng, .01, body_hz * .6, 1.9, .34, dur_s * .35, dur_s * .25, TONE_SR)
    for _ in range(24):
        at = rng.uniform(.03, dur_s)
        friction(out, rng, at, rng.uniform(330, 1220), 2.5, rng.uniform(.04, .19),
                 .001, .012, TONE_SR)
    finish(filename, out, 0.22, rate=TONE_SR)


def gen_spark(filename, seed, length_s):
    """A rotary spark gap: a quick, even run of small cracks while the key is down."""
    rng = random.Random(seed)
    n = int((length_s + 0.03) * SR)
    hiss = lowpass_onepole(bandpass(noise(rng, n), 1700.0, 0.7), 4200.0)
    out = []
    for i in range(n):
        t = i / SR
        tooth = math.exp(-((t * 500.0) % 1.0) / .12)
        env = min(1.0, t / 0.004) * min(1.0, max(0.0, length_s + 0.025 - t) / 0.025)
        out.append(hiss[i] * tooth * env)
    finish(filename, out, 0.26, fade_s=0.01)


def friction(out, rng, at, hz, width, level, attack, decay, rate=SR):
    """A short scrape or impact exciting a broad resonance, with a rough trailing edge."""
    start = int(at * rate)
    n = min(len(out) - start, int((attack + 6 * decay) * rate))
    if n <= 0:
        return
    grain = bandpass(noise(rng, n), hz, width, rate)
    gain = level / math.sqrt(sum(x*x for x in grain) / n)
    texture = 1.0
    for i, x in enumerate(grain):
        t = i / rate
        if i % 103 == 0:
            texture = rng.uniform(0.55, 1.25)
        env = math.sin(1.57 * min(1, t / attack)) ** 2 * math.exp(-max(0, t - attack) / decay)
        out[start + i] += gain * env * x * texture


# Floor resonance (Hz, Q, decay), heel bite, sole drag, relative peak.
FLOORS = {
    "teak": (162, 3.1, .024, .38, .105, .49),
    "steel": (123, 2.6, .043, .58, .113, .50),
    "carpet": (98, 1.4, .021, .045, .08, .25),
    "marble": (218, 1.9, .018, .83, .095, .37),
    "linoleum": (138, 1.5, .021, .27, .15, .35),
}


def gen_footstep(surface, variant, seed):
    """Leather sole rolling heel to toe. Keep the tail below the brisk stride interval."""
    rng = random.Random(seed)
    out = [0.0] * int(.31 * SR)
    hz, q, life, bite, drag, peak = FLOORS[surface]
    hz *= rng.uniform(.95, 1.05)
    toe = rng.uniform(.054, .099)
    for at, weight in ((.009, 1.0), (toe, rng.uniform(.26, .54))):
        friction(out, rng, at, hz, q, weight, .006, life)
        friction(out, rng, at, 69, 1.1, .52 * weight, .009, .023)
        friction(out, rng, at, 490, 1.4, bite * weight, .001, .010)
        friction(out, rng, at, rng.uniform(1400, 2600), .9, .60 * bite * weight, .001, .006)
        if surface == "steel":
            ring_out(out, at, [(232, .81, .069), (394, .59, .048), (933, .32, .044),
                               (1703, .07, .028)], weight, attack_s=.002)
        elif surface == "teak":
            ring_out(out, at, [(hz * 1.1, .95, .027), (322, .61, .021), (747, .28, .012)], weight)
    # A little grit before contact, then the sole rubs and releases.
    for at, size in ((0, .65), (toe - .028, 1), (toe + .043, rng.uniform(.3, .9))):
        friction(out, rng, at, 850 if surface == "carpet" else 1850, .7,
                 drag * size, rng.uniform(.01, .029), rng.uniform(.014, .035))
    finish(f"footstep_{surface}_{variant}.wav", out, peak, .047)


def gen_brass_bell(filename, base_hz, double_strike=True):
    """Spring hammer and return mechanism on the engine order telegraph."""
    rng = random.Random(int(base_hz))
    out = [0.0] * int(1.85 * SR)
    for at in ([.04, .23] if double_strike else [.034]):
        friction(out, rng, at - .032, 470, 1.1, .54, .001, .016)
        friction(out, rng, at, 3100, .85, .52, .0006, .006)
        for ratio, amp, decay in ((.56,.28,.24), (1,.94,.38), (1.56,.42,.22),
                                  (2.39,.62,.18), (3.12,.33,.13), (4.43,.18,.06), (6.2,.12,.03)):
            hz = base_hz * ratio
            ring_out(out, at, [(hz, amp, decay), (hz * 1.003, amp * .62, decay * .8)],
                     rng.uniform(.68, 1.0))
        friction(out, rng, at + .06, 790, 1.3, .17, .001, .009)
    finish(filename, out, .45, .25)


def gen_door_wood():
    """Latch retracts against the strike plate, door pulls free and hinges take its weight."""
    rng = random.Random(42)
    out = [0.0] * int(.94 * SR)
    for at, amp in ((.009,.38), (.078,.86), (.105,.4), (.19,1), (.257,.31)):
        friction(out, rng, at, 178, 1.4, amp, .002, .031)
        friction(out, rng, at, 1790, 1.2, .54 * amp, .001, .012)
        ring_out(out, at, [(419,.5,.018), (1393,.38,.021), (3051,.25,.012)], amp)
    friction(out, rng, .17, 85, 1.2, 1.2, .027, .065)
    friction(out, rng, .23, 610, .8, .14, .094, .13)
    for i in range(41):
        x = i / 41
        at = .26 + .4 * x + rng.uniform(-.002, .002)
        ring_out(out, at, [(360 + 114*x,.9,.012), (850,.38,.009)], rng.uniform(.05, .18) * math.sin(math.pi*x))
    finish("door_wood_open.wav", out, .53)


def gen_ui_chime():
    out = [0.0] * int(.8 * SR)
    ring_out(out, 0, [(782, .8, .17), (1569, .29, .105), (2190, .21, .064),
                      (3155, .08, .036)], 1, attack_s=.006)
    friction(out, random.Random(6), 0, 700, 1.2, .2, .003, .013)
    finish("ui_chime.wav", out, .21, .16)


def gen_ladder_climb():
    rng = random.Random(19120414)
    out = [0.0] * int(.92 * SR)
    for at, amp in ((.018,.76), (.252,.96), (.535,.85)):
        friction(out, rng, at, 2050, .8, .37 * amp, .016, .042)
        friction(out, rng, at + .021, 133, 1.5, amp, .004, .036)
        ring_out(out, at + .021, [(283,.49,.084), (672,.29,.051), (1759,.15,.036)], amp)
    finish("ladder_climb.wav", out, .48)


def gen_ui_click():
    rng = random.Random(61)
    out = [0.0] * int(.086 * SR)
    friction(out, rng, 0, 1700, .8, .7, .0007, .004)
    friction(out, rng, .019, 650, 1.6, 1, .001, .008)
    finish("ui_click.wav", out, .22, .018)


# Milestone 2C room tones. Nothing is crossfaded: every part is built to repeat exactly
# once per loop, so the end runs into the start. Sines use whole cycles per loop, filters
# are run once around the loop to settle first, and events wrap past the end.


LOOP_GUARD = 32


def write_loop(filename, samples, right=None):
    """Write a loop with loop points, and a few samples of itself before and after.

    Resampling reads just past the loop's end. Without the guard it would read silence
    there, which is a click on every repeat.
    """
    channels = [samples] if right is None else [samples, right]
    guarded = [c[-LOOP_GUARD:] + c + c[:LOOP_GUARD] for c in channels]
    pcm = [x for pair in zip(*guarded) for x in pair] if right is not None else guarded[0]
    write_wav(filename, pcm, TONE_SR, len(channels))
    period_ns = round(1e9 / TONE_SR)
    # The format's end point is the last sample played, but Godot takes it as one past it
    loop = (0, 0, LOOP_GUARD, LOOP_GUARD + len(samples), 0, 0)
    chunk = struct.pack("<4s10I6I", b"smpl", 60, 0, 0, period_ns, 60, 0, 0, 0, 1, 0, *loop)
    with open(os.path.join(OUT_DIR, filename), "r+b") as f:
        f.seek(0, os.SEEK_END)
        f.write(chunk)
        size = f.tell()
        f.seek(4)
        f.write(struct.pack("<I", size - 8))


def loop_noise(rng, n, high_hz, low_hz=0.0):
    """Looping noise between low_hz and high_hz, scaled to an RMS of 1."""
    out = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    for cutoff in (high_hz, high_hz):
        out = loop_lowpass(out, cutoff)
    if low_hz > 0.0:
        rumble = loop_lowpass(out, low_hz)
        out = [a - b for a, b in zip(out, rumble)]
    mean = sum(out) / n
    rms = math.sqrt(sum((s - mean) ** 2 for s in out) / n)
    return [(s - mean) / rms for s in out]


def loop_lowpass(samples, cutoff_hz):
    alpha = 1.0 - math.exp(-2.0 * math.pi * cutoff_hz / TONE_SR)
    y = 0.0
    for x in samples:
        y += alpha * (x - y)
    out = [0.0] * len(samples)
    for i, x in enumerate(samples):
        y += alpha * (x - y)
        out[i] = y
    return out


def loop_drift(rng, n, points):
    """A smooth, irregular 0..1 curve, so levels wander instead of pulsing in time."""
    knots = [rng.random() for _ in range(points)]
    out = [0.0] * n
    for i in range(n):
        x = i * points / n
        k = int(x)
        t = 0.5 - 0.5 * math.cos(math.pi * (x - k))
        out[i] = knots[k] * (1.0 - t) + knots[(k + 1) % points] * t
    return out


def add_strike(out, start_s, partials, amp, attack_s=0.0008):
    """Add one short struck sound. partials: (hz, level, decay seconds)."""
    s0 = int(start_s * TONE_SR)
    longest = max(decay for _, _, decay in partials)
    for i in range(int(longest * 7.0 * TONE_SR)):
        t = i / TONE_SR
        val = sum(lv * math.sin(2.0 * math.pi * hz * t) * math.exp(-t / dec) for hz, lv, dec in partials)
        out[(s0 + i) % len(out)] += val * min(1.0, t / attack_s) * amp


def add_creak(out, rng, start_s, dur_s, slip_hz, body_hz, amp):
    """Wood creaks by sticking and slipping: a run of tiny knocks through one timber."""
    t = 0.0
    while t < dur_s:
        x = t / dur_s
        env = math.sin(math.pi * x) ** 1.5
        partials = [(body_hz, 1.0, 0.010), (body_hz * 1.83, 0.45, 0.007), (body_hz * 3.1, 0.18, 0.004)]
        add_strike(out, start_s + t, partials, amp * env * rng.uniform(0.55, 1.0))
        # The slips speed up, then slow as the timber comes to rest
        t += rng.uniform(0.75, 1.25) / (slip_hz * (0.55 + 0.9 * math.sin(math.pi * x)))


def gen_second_class_tone():
    """Carpeted hush with a faint wall clock beating seconds."""
    rng = random.Random(505)
    seconds = 24
    n = seconds * TONE_SR
    hush = loop_noise(rng, n, 330.0, 45.0)
    air = loop_noise(rng, n, 1500.0, 500.0)
    drift = loop_drift(rng, n, 9)
    out = [0.030 * hush[i] * (0.85 + 0.3 * drift[i]) + 0.0022 * air[i] for i in range(n)]
    for beat in range(seconds):
        pitch = 1.0 if beat % 2 == 0 else 0.86
        partials = [(1720.0 * pitch, 0.6, 0.006), (1010.0 * pitch, 0.7, 0.009), (340.0 * pitch, 0.6, 0.020)]
        add_strike(out, beat + 0.5, partials, 0.060 * rng.uniform(0.85, 1.0))
    sides = [loop_noise(rng, n, 730, 120) for _ in range(2)]
    stereo_loop("second_class_tone.wav", out, [[.012*x for x in side] for side in sides], -29)


def gen_third_class_tone():
    """Bare wooden room above the shafts: faint engine vibration and the odd creak."""
    rng = random.Random(606)
    seconds = 40
    n = seconds * TONE_SR
    room = loop_noise(rng, n, 480.0, 60.0)
    shake = loop_noise(rng, n, 130.0, 50.0)
    drift = loop_drift(rng, n, 13)
    out = [0.0] * n
    for i in range(n):
        t = i / TONE_SR
        # 75 revolutions a minute, felt through the frames
        turn = 0.80 + 0.20 * math.sin(2.0 * math.pi * 1.25 * t)
        hum = (
            0.6 * math.sin(2.0 * math.pi * 42.5 * t)
            + 0.5 * math.sin(2.0 * math.pi * 85.0 * t)
            + 0.2 * math.sin(2.0 * math.pi * 127.5 * t)
        )
        out[i] = 0.026 * room[i] + (0.022 * hum + 0.016 * shake[i]) * turn * (0.7 + 0.5 * drift[i])
    # Unevenly spaced, and no two alike
    for start, dur, slip, body, amp in (
        (3.7, 0.55, 46.0, 520.0, 0.115),
        (11.2, 0.30, 70.0, 760.0, 0.080),
        (12.1, 0.42, 38.0, 610.0, 0.090),
        (21.9, 0.75, 31.0, 430.0, 0.110),
        (28.4, 0.26, 82.0, 880.0, 0.070),
        (35.3, 0.48, 54.0, 570.0, 0.085),
    ):
        add_creak(out, rng, start, dur, slip, body, amp)
    sides = [loop_noise(rng, n, 640, 120) for _ in range(2)]
    stereo_loop("third_class_tone.wav", out, [[.015*x for x in side] for side in sides], -29)


def gen_boiler_room_tone():
    """Furnace roar, a slow forced-draught fan and a feed pump working behind it."""
    rng = random.Random(707)
    seconds = 30
    n = seconds * TONE_SR
    roar = loop_noise(rng, n, 420.0, 55.0)
    flame = loop_noise(rng, n, 1500.0, 350.0)
    draught = loop_noise(rng, n, 800.0, 220.0)
    surge = loop_drift(rng, n, 31)
    flicker = loop_drift(rng, n, 173)
    out = [0.0] * n
    for i in range(n):
        t = i / TONE_SR
        blades = 0.5 + 0.5 * math.sin(2.0 * math.pi * 1.3 * t)
        fan = draught[i] * (0.6 + 0.4 * blades) + 0.30 * math.sin(2.0 * math.pi * 76.0 * t)
        out[i] = (
            0.074 * roar[i] * (0.75 + 0.5 * surge[i])
            + 0.020 * flame[i] * (0.4 + 0.7 * flicker[i] + 0.5 * surge[i])
            + 0.022 * fan
        )
    # 22 double strokes: a soft thud out, a lighter one back
    for stroke in range(22):
        at = (stroke + 0.3) * seconds / 22
        thud = [(62.0, 1.0, 0.070), (118.0, 0.55, 0.045), (236.0, 0.18, 0.022)]
        add_strike(out, at + rng.uniform(-0.012, 0.012), thud, 0.33 * rng.uniform(0.85, 1.0), 0.012)
        add_strike(out, at + 0.62 + rng.uniform(-0.012, 0.012), thud, 0.19 * rng.uniform(0.85, 1.0), 0.012)
    sides = []
    for _ in range(2):
        fire = loop_noise(rng, n, 2400, 310)
        air = loop_drift(rng, n, 41)
        side = [.038*x*(.28 + y*y) for x, y in zip(fire, air)]
        for _ in range(800):
            at = rng.uniform(0, seconds)
            hz = rng.uniform(380, 3210)
            add_strike(side, at, [(hz, 1, .003), (.46*hz, .58, .007)], .14*rng.random()**3)
        sides.append(side)
    stereo_loop("boiler_room_tone.wav", out, sides, -20)


def gen_swimming_bath_tone():
    """Water lapping at the sides of a bath, a scupper trickling and drops from the showers."""
    rng = random.Random(1912)
    seconds = 28
    n = seconds * TONE_SR
    air = loop_noise(rng, n, 380.0, 60.0)
    lap = loop_noise(rng, n, 1100.0, 240.0)
    trickle = loop_noise(rng, n, 3800.0, 1500.0)
    swell = loop_drift(rng, n, 19)
    slap = loop_drift(rng, n, 61)
    out = [
        0.020 * air[i] + 0.050 * lap[i] * (0.15 + 0.85 * swell[i]) * slap[i] ** 2
        + 0.0045 * trickle[i] * (0.6 + 0.4 * slap[i])
        for i in range(n)
    ]
    # Water caught under the ledge: a low, hollow note
    for gulp in range(16):
        hz = rng.uniform(170.0, 290.0)
        add_strike(out, (gulp + rng.uniform(0.1, 0.8)) * seconds / 16,
                   [(hz, 1.0, 0.050), (hz * 1.62, 0.4, 0.030)], 0.050 * rng.uniform(0.4, 1.0), 0.014)
    # Drops, each a rounder note than the last few
    for drop in range(13):
        hz = rng.uniform(900.0, 1700.0)
        add_strike(out, (drop + rng.uniform(0.05, 0.95)) * seconds / 13,
                   [(hz, 1.0, 0.028), (hz * 1.9, 0.3, 0.012)], 0.045 * rng.uniform(0.35, 1.0), 0.003)
    sides = []
    for _ in range(2):
        side = [0.0] * n
        for _ in range(74):
            at = rng.uniform(0, seconds)
            spray(rng, side, at, rng.uniform(.018, .077), rng.uniform(.055, .32))
        for delay, gain in ((534, .37), (1136, .29), (1851, .15)):
            for i in range(n):
                side[i] += gain * out[i - delay]
        sides.append(side)
    stereo_loop("swimming_bath_tone.wav", out, sides, -26)


# Milestone 3 sounds for activities and scenes. AudioManager finds each by its file name.
# Pitches and timbres are plausible for the object. None is copied from a recording.


def ring_out(out, start_s, partials, amp, rate=SR, attack_s=0.0008):
    """Add a struck sound that dies away. partials: (hz, level, decay seconds)."""
    s0 = int(start_s * rate)
    attack = max(1, int(attack_s * rate))
    for hz, level, decay in partials:
        turn = cmath.exp(complex(-1.0 / (decay * rate), 2.0 * math.pi * hz / rate))
        z = complex(level * amp, 0.0)
        for i in range(s0, min(len(out), s0 + int(decay * 9.0 * rate))):
            out[i] += z.imag * min(1.0, (i - s0) / attack)
            z *= turn


def bandpass(samples, hz, q, rate=SR):
    """A two-pole resonance with a gain of 1 at its centre."""
    w = 2.0 * math.pi * hz / rate
    alpha = math.sin(w) / (2.0 * q)
    b = alpha / (1.0 + alpha)
    a1 = -2.0 * math.cos(w) / (1.0 + alpha)
    a2 = (1.0 - alpha) / (1.0 + alpha)
    x1 = x2 = y1 = y2 = 0.0
    out = [0.0] * len(samples)
    for i, x in enumerate(samples):
        y = b * (x - x2) - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y
        out[i] = y
    return out


def noise(rng, n):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def finish(filename, out, peak, fade_s=0.05, rate=SR):
    """Scale to a peak, run the end down to silence and write."""
    fade = int(fade_s * rate)
    for i in range(fade):
        out[-1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / fade)
    top = max(abs(s) for s in out)
    write_wav(filename, [s * peak / top for s in out], rate)


def gen_morse(filename, tone_s):
    """A musical spark note of 500 Hz between the clicks of the key going down and up."""
    rng = random.Random(600)
    n = int((tone_s + 0.06) * SR)
    out = [0.0] * n
    harmonics = [(1, 1.0), (2, 0.55), (3, 0.40), (4, 0.22), (5, 0.16), (7, 0.08)]
    spark = 1.0
    for i in range(int(tone_s * SR)):
        t = i / SR
        if i % (SR // 500) == 0:
            spark = rng.uniform(0.86, 1.0)  # no two sparks are quite alike
        edge = min(1.0, t / 0.004, (tone_s - t) / 0.004)
        out[i] = 0.082 * spark * edge * sum(a * math.sin(2.0 * math.pi * 500.0 * k * t) for k, a in harmonics)
    ring_out(out, 0.0, [(1350.0, 1.0, 0.004), (2900.0, 0.7, 0.003)], 0.14)
    ring_out(out, tone_s, [(1050.0, 1.0, 0.005), (2450.0, 0.6, 0.003)], 0.10)
    # Let the key itself speak through the buzz, both going down and coming back.
    for at in (0, tone_s):
        friction(out, rng, at, 480, 1.6, .11, .001, .009)
        friction(out, rng, at, 2750, 1.2, .07, .0005, .004)
    # Keep dot and dash equally loud.
    write_wav(filename, out)


def gen_lookout_bell():
    """One stroke on a bronze ship's bell about 43 cm across, in the open air."""
    out = [0.0] * int(4.6 * SR)
    partials = []
    for ratio, level, decay in (
        (0.50, 0.30, 1.50), (1.00, 0.60, 1.00), (1.19, 0.50, 0.85), (1.50, 0.18, 0.45), (2.00, 0.80, 0.62),
        (2.51, 0.34, 0.34), (2.66, 0.30, 0.30), (3.01, 0.34, 0.26), (4.17, 0.22, 0.16), (5.43, 0.15, 0.10),
        (6.79, 0.10, 0.06),
    ):
        # A cast bell is never quite round, so each note is a close pair that beats slowly
        partials += [(930.0 * ratio, level * 0.6, decay), (930.0 * ratio * 1.0011, level * 0.4, decay)]
    ring_out(out, 0.0, partials, 1.0)
    ring_out(out, 0.0, [(3170.0, 1.0, 0.004), (7100.0, 0.6, 0.002)], 0.5)
    rng = random.Random(416)
    friction(out, rng, 0, 380, 1.4, .57, .001, .018)
    friction(out, rng, .001, 2900, .75, .81, .0006, .007)
    friction(out, rng, .037, 560, 1.1, .28, .003, .014)
    finish("lookout_bell.wav", out, 0.56, 0.8)


def gen_electric_bell(filename, seed, base_hz, hits_per_s, ring_s, tail_s, peak):
    """A hammer driven by an electromagnet, beating on one steel gong."""
    rng = random.Random(seed)
    out = [0.0] * int((ring_s + tail_s) * SR)
    strike = 0
    at = 0.0
    while at < ring_s:
        level = rng.uniform(0.75, 1.0) * min(1.0, 0.6 + at * 4.0)
        # The telephone clapper alternates between two small bells.
        hz = base_hz * (1.183 if filename == "telephone_ring.wav" and strike % 2 else 1)
        strike += 1
        gong = [(hz, 1, .145), (hz * 1.004, .5, .17), (hz * 2.37, .6, .092),
                (hz * 3.86, .35, .057), (hz * 5.4, .18, .026)]
        friction(out, rng, at, 470, 1.4, level * .52, .001, .016)
        friction(out, rng, at, 3210, .9, level * .42, .001, .006)
        ring_out(out, at, gong, level)
        # The armature rattles against its contact between blows
        ring_out(out, at + 0.45 / hits_per_s, [(1900.0, 1.0, 0.003), (4100.0, 0.7, 0.002)], 0.22 * level)
        at += rng.uniform(0.95, 1.05) / hits_per_s
    finish(filename, out, peak, 0.25)


def gen_telephone_lift():
    """A heavy handset lifted from a sprung metal hook."""
    rng = random.Random(612)
    n = int(0.55 * SR)
    scrape = bandpass(noise(rng, n), 2600.0, 1.2)
    out = [0.35 * scrape[i] * math.exp(-(((i / SR - 0.07) / 0.035) ** 2)) for i in range(n)]
    ring_out(out, 0.02, [(1240.0, 0.8, 0.010), (2870.0, 0.6, 0.007), (4300.0, 0.3, 0.004)], 0.35)
    ring_out(out, 0.15, [(410.0, 0.9, 0.018), (980.0, 0.8, 0.014), (2310.0, 0.7, 0.012), (3720.0, 0.3, 0.020)], 0.75)
    ring_out(out, 0.185, [(980.0, 0.7, 0.010), (2310.0, 0.6, 0.009)], 0.30)
    ring_out(out, 0.31, [(320.0, 0.9, 0.012), (1430.0, 0.4, 0.008)], 0.22)
    for at, amp in ((.013, .25), (.142, .57), (.185, .25), (.308, .12)):
        friction(out, rng, at, 285, 1.3, amp, .002, .018)
        friction(out, rng, at, 1520, .8, amp, .001, .009)
    finish("telephone_lift.wav", out, .54)


def gen_door_lever():
    """A long iron lever thrown over: slack taken up, then the clutch drops out."""
    rng = random.Random(613)
    n = int(1.1 * SR)
    grit = bandpass(noise(rng, n), 900.0, 0.8)
    out = [0.22 * grit[i] * math.exp(-(((i / SR - 0.20) / 0.07) ** 2)) for i in range(n)]
    for at, level in ((0.0, 0.30), (0.09, 0.20), (0.15, 0.24)):
        ring_out(out, at, [(520.0, 0.9, 0.014), (1310.0, 0.7, 0.012), (2740.0, 0.3, 0.007)], level)
    ring_out(out, 0.31, [
        (88.0, 1.3, 0.060), (176.0, 0.9, 0.050), (415.0, 0.8, 0.070), (833.0, 0.45, 0.090),
        (1372.0, 0.30, 0.060), (2210.0, 0.15, 0.030),
    ], 0.9)
    ring_out(out, 0.37, [(415.0, 0.8, 0.040), (1372.0, 0.4, 0.030)], 0.22)
    for at, amp in ((.004,.36), (.087,.19), (.305,1), (.37,.38), (.412,.25)):
        friction(out, rng, at, 169, 1.3, amp, .002, .033)
        friction(out, rng, at, 1320, .8, .61 * amp, .001, .017)
    friction(out, rng, .095, 410, 3, .23, .088, .087)
    finish("door_lever.wav", out, .62)


def gen_door_shut():
    """A cast-iron door landing on its sill, and the compartment ringing after it."""
    rng = random.Random(614)
    n = int(2.6 * SR)
    hiss = noise(rng, n)
    crack = lowpass_onepole(hiss, 1500.0)
    boom = lowpass_onepole(lowpass_onepole(hiss, 170.0), 170.0)
    out = [
        0.9 * crack[i] * math.exp(-i / SR / 0.018) + 1.6 * boom[i] * math.exp(-i / SR / 0.42) * min(1.0, i / SR / 0.02)
        for i in range(n)
    ]
    slab = [
        (44.0, 1.2, 0.16), (71.0, 1.0, 0.20), (113.0, 0.8, 0.26), (187.0, 0.55, 0.34), (268.0, 0.42, 0.38),
        (431.0, 0.26, 0.30), (677.0, 0.16, 0.22), (1090.0, 0.09, 0.12),
    ]
    ring_out(out, 0.0, slab, 0.55, attack_s=0.002)
    ring_out(out, 0.13, slab, 0.17, attack_s=0.002)
    for at, amp in ((0,1), (.029,.38), (.123,.45), (.199,.16)):
        friction(out, rng, at, 91, 1.1, amp, .005, .145)
        friction(out, rng, at, 610, 1.5, .63 * amp, .001, .031)
        friction(out, rng, at, 2530, .75, .33 * amp, .0007, .017)
    # Steel fittings chatter after the slam.
    for _ in range(24):
        at = .05 + abs(rng.gauss(0, .24))
        friction(out, rng, at, rng.uniform(500, 1900), 4, .12 * math.exp(-at/.4), .001, .017)
    finish("door_shut.wav", out, .82, .6)


def gen_page_turn():
    """A stiff card page lifted, swept over and laid flat."""
    rng = random.Random(615)
    n = int(0.75 * SR)
    hiss = noise(rng, n)
    sweep = bandpass(hiss, 2900.0, 0.7)
    body = bandpass(hiss, 850.0, 0.8)
    ticks = [0.0] * n
    for _ in range(90):
        # Fibres giving way, most of them while the page bends
        ticks[int(min(0.7, max(0.0, rng.gauss(0.20, 0.10))) * SR)] += rng.uniform(-1.0, 1.0)
    crackle = bandpass(ticks, 3600.0, 1.5)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        lift = math.exp(-(((t - 0.09) / 0.045) ** 2))
        over = math.exp(-(((t - 0.29) / 0.10) ** 2))
        out[i] = sweep[i] * (0.5 * lift + 0.8 * over) + 0.35 * body[i] * over + 2.2 * crackle[i]
        if t >= 0.47:
            out[i] += (0.9 * body[i] + 0.3 * sweep[i]) * math.exp(-(t - 0.47) / 0.022) * min(1.0, (t - 0.47) / 0.002)
    for at, hz, gain in ((.049, 700, .28), (.184, 540, .42), (.303, 360, .48), (.469, 220, .55)):
        friction(out, rng, at, hz, 1.5, gain, .005, .024)
    finish("page_turn.wav", out, .31)


PIANO_KEYS = ("c4", "cs4", "d4", "ds4", "e4", "f4", "fs4", "g4", "gs4", "a4", "as4", "b4", "c5")


def gen_piano():
    """An upright piano, a little out of tune. Each note is left to fade by itself."""
    rng = random.Random(1912)
    for semitone, name in enumerate(PIANO_KEYS):
        out = [0.0] * int(3.6 * TONE_SR)
        base = 261.626 * 2.0 ** (semitone / 12.0) * 2.0 ** (rng.uniform(-4.0, 4.0) / 1200.0)
        sour = 2.0 ** (rng.uniform(1.0, 2.4) / 1200.0)  # the strings of one note drift apart
        life = 1.15 * 2.0 ** (-semitone / 18.0)
        partials = []
        for k in range(1, 20):
            # Stiff strings: the upper partials run sharp
            hz = base * k * math.sqrt(1.0 + 0.0005 * k * k)
            if hz > 8500.0:
                break
            level = (0.12 + abs(math.sin(math.pi * k / 7.6))) / k ** 0.75 * math.exp(-k / 6.0) * rng.uniform(0.8, 1.2)
            decay = life / (1.0 + 0.22 * (k - 1))
            partials += [(hz, level * 0.75, decay * 0.28), (hz * sour, level * 0.35, decay)]
        ring_out(out, 0.0, partials, 1.0, TONE_SR, 0.002)
        # The hammer and key bed knock under every note
        ring_out(out, 0.0, [(118.0, 1.0, 0.025), (205.0, 0.7, 0.018), (640.0, 0.3, 0.008)], 0.16, TONE_SR, 0.001)
        # Six peaks at once, at the usual -4 dB, still come to less than full scale
        finish(f"piano_{name}.wav", out, 0.25, 0.7, TONE_SR)


def gen_whistle_distant():
    """A deep three-note steam whistle, heard from far along the ship with its echo."""
    rng = random.Random(616)
    n = int(6.2 * SR)
    steam = bandpass(noise(rng, n), 420.0, 0.7)
    flutter = lowpass_onepole(noise(rng, n), 5.0)
    dry = [0.0] * n
    phases = [0.0, 0.0, 0.0]
    for i in range(int(3.7 * SR)):
        t = i / SR
        level = min(1.0, t / 0.45) ** 1.5 * min(1.0, (3.7 - t) / 0.40)
        # The pipes speak flat until the pressure is up, and sag as it is shut off
        bend = 1.0 - 0.10 * math.exp(-t / 0.13) - 0.05 * math.exp(-(3.7 - t) / 0.12) + 0.10 * flutter[i]
        tone = 0.0
        for p, hz in enumerate((147.0, 185.0, 220.0)):
            phases[p] += 2.0 * math.pi * hz * bend / SR
            a = phases[p]
            tone += math.sin(a) + 0.32 * math.sin(2.0 * a) + 0.38 * math.sin(3.0 * a) + 0.12 * math.sin(5.0 * a)
        dry[i] = level * (0.3 * tone + 0.9 * steam[i])
    # Steam arrives before the pipes speak and falls away after the valve closes.
    friction(dry, rng, .006, 870, 1.2, .16, .14, .34)
    friction(dry, rng, 3.39, 640, .9, .12, .16, .27)
    out = list(dry)
    for delay_s, gain in ((0.19, 0.30), (0.43, 0.24), (0.78, 0.17), (1.27, 0.12), (1.93, 0.07)):
        d = int(delay_s * SR)
        for i in range(d, n):
            out[i] += gain * dry[i - d]
    finish("whistle_distant.wav", lowpass_onepole(lowpass_onepole(out, 900.0), 1400.0), 0.42, 0.5)


def gen_crockery():
    """A cup set down on its saucer, then a teaspoon laid beside it."""
    out = [0.0] * int(1.3 * SR)
    cup = [(2140.0, 1.0, 0.035), (3870.0, 0.6, 0.024), (5930.0, 0.35, 0.014)]
    saucer = [(1530.0, 0.8, 0.060), (2960.0, 0.6, 0.045), (4710.0, 0.3, 0.025)]
    spoon = [(3310.0, 0.7, 0.085), (5480.0, 0.5, 0.060), (8120.0, 0.25, 0.030)]
    for at, level in ((0.0, 0.9), (0.062, 0.45), (0.101, 0.24), (0.127, 0.12)):
        ring_out(out, at, cup + saucer, level)
    for at, level in ((0.56, 0.42), (0.615, 0.22), (0.65, 0.10)):
        ring_out(out, at, spoon + saucer[:1], level)
    ring_out(out, 0.0, [(420.0, 1.0, 0.008)], 0.3)
    rng = random.Random(661)
    friction(out, rng, 0, 284, 1.7, .6, .002, .024)
    friction(out, rng, .21, 1350, .9, .099, .064, .052)
    for at, level in ((0,.54), (.062,.21), (.56,.26), (.615,.17)):
        friction(out, rng, at, 3300, 1, level, .0006, .008)
    finish("crockery.wav", out, .42)


def gen_shovel_coal():
    """A steel shovel driven into coal, then the load thrown off it."""
    rng = random.Random(617)
    n = int(3.2 * SR)
    hiss = noise(rng, n)
    grains = [0.0] * n
    grain = 0.0
    for i in range(n):
        if rng.random() < 0.018:
            grain = rng.random() ** 2
        grain *= 0.9965
        grains[i] = hiss[i] * grain
    bite = bandpass(grains, 1500.0, 0.7)
    blade = bandpass(grains, 640.0, 3.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        push = math.sin(math.pi * min(1.0, t / 0.52)) ** 0.7 if t < 0.52 else 0.0
        out[i] = (2.6 * bite[i] + 2.4 * blade[i]) * push
    ring_out(out, 0.50, [(610.0, 0.7, 0.05), (1480.0, 0.4, 0.04), (2650.0, 0.2, 0.03)], 0.22)
    # The blade springs as the load leaves it, then the lumps land
    ring_out(out, 2.18, [(705.0, 0.8, 0.10), (1690.0, 0.5, 0.08), (3080.0, 0.25, 0.05)], 0.30)
    for _ in range(85):
        at = 2.24 + abs(rng.gauss(0.0, 0.17))
        size = rng.random()
        hz = 1150.0 - 850.0 * size
        friction(out, rng, at, hz, 1.35, .06 + .24*size, .001, .007 + .012 * size)
        friction(out, rng, at, 2300, .75, .11, .0007, .008)
    friction(out, rng, .07, 250, 1, .33, .065, .18)
    friction(out, rng, .54, 1050, 1, .16, .014, .046)
    friction(out, rng, 2.04, 460, 1, .21, .085, .068)
    # Coal shifts across the blade during the lift between scoop and throw.
    friction(out, rng, .66, 790, .8, .082, .34, .24)
    finish("shovel_coal.wav", out, .67, .15)


def gen_door_rumble():
    """A heavy door creeping down its guides, its gear teeth taking the weight in turn."""
    rng = random.Random(618)
    seconds = 6
    n = seconds * TONE_SR
    rumble = loop_noise(rng, n, 120.0, 35.0)
    grind = loop_noise(rng, n, 900.0, 260.0)
    drift = loop_drift(rng, n, 11)
    teeth = 27
    out = [0.0] * n
    for i in range(n):
        x = (i * teeth / n + 0.5) % 1.0
        out[i] = 0.075 * rumble[i] * (0.8 + 0.4 * drift[i]) + 0.030 * grind[i] * (0.35 + 0.65 * x) * (0.5 + drift[i])
    for tooth in range(teeth):
        at = (tooth + 0.5) * seconds / teeth + rng.uniform(-0.012, 0.012)
        hz = rng.uniform(0.94, 1.06)
        clank = [(97.0 * hz, 1.0, 0.035), (338.0 * hz, 0.6, 0.028), (790.0 * hz, 0.35, 0.020), (1720.0 * hz, 0.14, 0.010)]
        add_strike(out, at % seconds, clank, 0.15 * rng.uniform(0.6, 1.0), 0.002)
    # Loud enough to be heard over the furnaces
    for _ in range(68):
        add_strike(out, rng.uniform(0, seconds), [(410, .63, .021), (1270, .32, .015),
                                                  (2160, .15, .007)], rng.uniform(.03, .12))
    write_loop("door_rumble.wav", [1.55 * x for x in out])


def add_syllable(out, rng, start_s, dur_s, pitch_hz, glide, amp):
    """One voiced syllable: a buzz through three resonances, with no words in it."""
    n = int(dur_s * TONE_SR)
    s0 = int(start_s * TONE_SR)
    phase = 0.0
    buzz = [0.0] * n
    for i in range(n):
        phase += pitch_hz * (1.0 + glide * i / n) / TONE_SR
        x = phase % 1.0
        buzz[i] = (1.0 - x) ** 3 - 0.25
    voice = [0.0] * n
    for hz, q, level in ((rng.uniform(320.0, 720.0), 5.0, 1.0), (rng.uniform(900.0, 2000.0), 9.0, 0.5), (2600.0, 11.0, 0.18)):
        for i, s in enumerate(bandpass(buzz, hz, q, TONE_SR)):
            voice[i] += s * level
    for i in range(n):
        out[(s0 + i) % len(out)] += voice[i] * math.sin(math.pi * i / n) ** 0.8 * amp


def gen_crowd_murmur():
    """A dozen people talking quietly across a room. No words can be made out."""
    rng = random.Random(619)
    seconds = 24
    n = seconds * TONE_SR
    dry = [0.0] * n
    for talker in range(12):
        base = rng.uniform(98.0, 135.0) if talker % 2 == 0 else rng.uniform(175.0, 225.0)
        level = rng.uniform(0.45, 1.0)
        # Each talker's turn begins somewhere else in the loop, so there is no lull at the join
        at = rng.uniform(0.0, seconds)
        last = at + seconds - 0.5
        while at < last:
            phrase = rng.uniform(1.2, 3.8)
            end = min(at + phrase, last)
            begin = at
            while at < end:
                dur = rng.uniform(0.11, 0.26)
                fall = 1.12 - 0.22 * (at - begin) / phrase
                stress = rng.uniform(0.45, 1.0)
                add_syllable(dry, rng, at, dur, base * fall * (0.95 + 0.12 * stress), rng.uniform(-0.10, 0.06), level * stress)
                at += dur * rng.uniform(0.85, 1.25)
            at += rng.uniform(0.6, 3.2)
    # Reflections smear the voices together. They wrap, so the end still runs into the start
    out = [0.6 * s for s in dry]
    for delay_s, gain in ((0.013, 0.5), (0.029, 0.45), (0.047, 0.4), (0.083, 0.33), (0.131, 0.25), (0.197, 0.17)):
        d = int(delay_s * TONE_SR)
        for i in range(n):
            out[i] += gain * dry[i - d]
    out = loop_lowpass(loop_lowpass(out, 1500.0), 2200.0)
    room = loop_noise(rng, n, 500.0, 80.0)
    rms = math.sqrt(sum(s * s for s in out) / n)
    # Speech through a room: soften the vowels and scatter breath and consonant sounds.
    air = loop_noise(rng, n, 2800, 1100)
    breath = loop_drift(rng, n, 105)
    murmur = [.055 * out[i] / rms + .019 * room[i] + .012 * air[i] * breath[i]**2 for i in range(n)]
    write_loop("crowd_murmur.wav", murmur)


def gen_flag_flap():
    """Bunting in a steady wind: soft irregular snaps over the rush of air in the cloth."""
    rng = random.Random(620)
    seconds = 11
    n = seconds * TONE_SR
    rush = loop_noise(rng, n, 700.0, 160.0)
    cloth = loop_noise(rng, n, 1900.0, 320.0)
    gust = loop_drift(rng, n, 7)
    out = [0.018 * rush[i] * (0.5 + 0.9 * gust[i]) for i in range(n)]
    at = 0.05
    while at < seconds - 0.05:
        wind = gust[int(at * TONE_SR)]
        snap = rng.uniform(0.35, 1.0) * (0.5 + 0.7 * wind)
        decay = rng.uniform(0.018, 0.045)
        s0 = int(at * TONE_SR)
        for i in range(int(decay * 8.0 * TONE_SR)):
            t = i / TONE_SR
            k = (s0 + i) % n
            out[k] += 0.075 * snap * cloth[k] * min(1.0, t / 0.007) * math.exp(-t / decay)
        add_strike(out, at, [(92.0, 1.0, 0.022), (171.0, 0.5, 0.014)], 0.10 * snap, 0.005)
        at += rng.uniform(0.10, 0.30) / (0.65 + 0.7 * wind)
    # Loud enough to be heard over the wind on deck
    write_loop("flag_flap.wav", [1.8 * x for x in out])


def gen_ui_paper():
    """A sheet slid over another: the menus open, or turn to another tab."""
    rng = random.Random(1201)
    n = int(0.26 * SR)
    hiss = noise(rng, n)
    sheet, body = bandpass(hiss, 3100.0, 0.6), bandpass(hiss, 900.0, 0.8)
    out = []
    for i in range(n):
        t = i / SR
        slide = math.exp(-(((t - 0.075) / 0.045) ** 2))
        lay = math.exp(-(t - 0.15) / 0.02) * min(1.0, (t - 0.15) / 0.002) if t > 0.15 else 0.0
        out.append(sheet[i] * (0.7 * slide + 0.12 * lay) + body[i] * (0.25 * slide + 0.7 * lay))
    friction(out, rng, .031, 460, .9, .21, .016, .029)
    friction(out, rng, .153, 296, 1.7, .23, .003, .017)
    finish("ui_paper.wav", out, .18)


def gen_ui_brass():
    """A small brass blade going home in its jaws: two contacts, a very short ring."""
    rng = random.Random(1202)
    n = int(0.16 * SR)
    snap = bandpass(noise(rng, n), 2400.0, 1.2)
    out = [0.0] * n
    for start, level in ((0.0, 0.5), (0.021, 1.0)):
        for i in range(int(start * SR), n):
            t = i / SR - start
            ring = sum(a * math.sin(2.0 * math.pi * f * t) * math.exp(-t / d) for f, a, d in ((1830.0, 0.5, 0.020), (3170.0, 0.3, 0.012), (610.0, 0.5, 0.010)))
            out[i] += level * min(1.0, t / 0.0006) * (0.6 * ring + 1.3 * snap[i] * math.exp(-t / 0.005))
    friction(out, rng, .018, 430, 1.5, .5, .001, .012)
    finish("ui_brass.wav", out, .22)


def gen_ui_tick():
    """The focus rule reaching the next item: one tooth of a small ratchet, well damped."""
    rng = random.Random(1203)
    n = int(0.05 * SR)
    grit = bandpass(noise(rng, n), 1900.0, 1.0)
    out = []
    for i in range(n):
        t = i / SR
        out.append(min(1.0, t / 0.0008) * (math.sin(2.0 * math.pi * 740.0 * t) * math.exp(-t / 0.006) + 0.7 * grit[i] * math.exp(-t / 0.004)))
    friction(out, rng, .002, 540, 1, .48, .001, .005)
    finish("ui_tick.wav", out, .11, fade_s=.01)


def main():
    gen_ocean_wind()
    gen_room_tone("bridge_room_tone.wav", seed=101, hum_hz=48.0, brightness_hz=320.0, level_db=-33.3)
    gen_room_tone("marconi_room_tone.wav", seed=202, hum_hz=120.0, brightness_hz=580.0, level_db=-30.5)
    gen_room_tone("grand_staircase_tone.wav", seed=303, hum_hz=42.0, brightness_hz=240.0, level_db=-32.6)
    gen_room_tone("cafe_parisien_tone.wav", seed=404, hum_hz=54.0, brightness_hz=760.0, level_db=-33.8)
    for index, surface in enumerate(FLOORS):
        for variant in range(1, 6):
            gen_footstep(surface, variant, 1912 + index * 10 + variant)
    gen_brass_bell("telegraph_bell.wav", base_hz=815.0, double_strike=True)
    gen_brass_bell("telegraph_reply.wav", base_hz=664.0, double_strike=False)
    gen_door_wood()
    gen_ladder_climb()
    gen_ui_chime()
    gen_ui_click()
    gen_second_class_tone()
    gen_third_class_tone()
    gen_boiler_room_tone()
    gen_swimming_bath_tone()
    gen_morse("morse_dot.wav", 0.10)
    gen_morse("morse_dash.wav", 0.30)
    gen_lookout_bell()
    gen_electric_bell("telephone_ring.wav", 610, base_hz=1130.0, hits_per_s=17.0, ring_s=1.3, tail_s=1.0, peak=0.40)
    gen_telephone_lift()
    gen_electric_bell("door_warning_bell.wav", 611, base_hz=690.0, hits_per_s=9.0, ring_s=2.4, tail_s=1.2, peak=0.45)
    gen_door_lever()
    gen_door_rumble()
    gen_door_shut()
    gen_page_turn()
    gen_piano()
    gen_whistle_distant()
    gen_crowd_murmur()
    gen_crockery()
    gen_shovel_coal()
    gen_flag_flap()
    gen_ui_paper()
    gen_ui_brass()
    gen_ui_tick()
    gen_sea_layer("wash_bow.wav", 1301, 17, 1500.0, 160.0, 7, 0.8, -24.0)
    gen_sea_layer("wash_hull.wav", 1302, 27, 900.0, 90.0, 11, 0.55, -26.0)
    gen_sea_layer("wake_stern.wav", 1303, 21, 600.0, 50.0, 9, 0.45, -25.0)
    gen_sea_layer("deck_wind.wav", 1304, 29, 750.0, 220.0, 6, 0.3, -26.0)
    gen_sea_layer("steam_hiss.wav", 1305, 13, 4500.0, 1600.0, 5, 0.25, -30.0)
    gen_engine_hum()
    gen_halyard()
    gen_funnel_roar()
    for i, (body_hz, slip_hz, dur_s) in enumerate(((310.0, 26.0, 0.7), (190.0, 17.0, 1.1), (420.0, 34.0, 0.45), (130.0, 12.0, 1.3))):
        gen_creak("creak_%d.wav" % (i + 1), 1500 + i, body_hz, slip_hz, dur_s)
    gen_spark("spark_dot.wav", 1601, 0.09)
    gen_spark("spark_dash.wav", 1602, 0.28)


if __name__ == "__main__":
    main()
