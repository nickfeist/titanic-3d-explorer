"""
Deterministic pure-Python audio synthesizer for RMS Titanic 3D Explorer (Milestone 1).
Generates clean, seamless 16-bit mono WAV assets under assets/audio/: 44.1 kHz, except
the Milestone 2C room tones, the Milestone 3 loops and the piano notes, which hold very
little above 6 kHz and use 22.05 kHz.

Usage:
  python3 tools/audio/generate_sfx.py
"""

import cmath
import math
import os
import random
import struct
import wave

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "audio")
SR = 44100
TONE_SR = 22050


def write_wav(filename, samples, rate=SR):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.92 / peak if peak > 0.92 else 1.0
    data = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s * scale))
        data.extend(struct.pack("<h", int(v * 32767.0)))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(rate)
        wf.writeframes(bytes(data))
    print(f"[generate_sfx] Wrote {filename} ({len(samples)/rate:.2f}s)")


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


def make_seamless_loop(samples, xfade_sec=0.35):
    xf = min(int(xfade_sec * SR), len(samples) // 4)
    n = len(samples) - xf
    out = samples[:n]
    for i in range(xf):
        t = i / xf
        # Equal-power crossfade
        a = math.cos(t * math.pi * 0.5)
        b = math.sin(t * math.pi * 0.5)
        out[i] = samples[i] * b + samples[n + i] * a
    return out


def at_rms(samples, db):
    """Scale to an RMS level in dBFS."""
    rms = math.sqrt(sum(x * x for x in samples) / len(samples))
    return [x * 10.0 ** (db / 20.0) / rms for x in samples]


def cycles(hz, seconds):
    """The nearest pitch with a whole number of cycles in the loop."""
    return round(hz * seconds) / seconds


def gen_ocean_wind():
    rng = random.Random(1912)
    seconds = 31
    n = seconds * TONE_SR
    surf = loop_noise(rng, n, 420.0, 40.0)
    air = loop_noise(rng, n, 1100.0, 200.0)
    swell, breeze = loop_drift(rng, n, 9), loop_drift(rng, n, 13)
    out = [surf[i] * (0.55 + 0.7 * swell[i]) + 0.3 * air[i] * (0.6 + 0.6 * breeze[i]) for i in range(n)]
    write_loop("ocean_wind_loop.wav", at_rms(out, -25.0))


def gen_room_tone(filename, seed, hum_hz, brightness_hz, level_db):
    rng = random.Random(seed)
    seconds = 13
    n = seconds * TONE_SR
    air = loop_noise(rng, n, brightness_hz, 30.0)
    drift = loop_drift(rng, n, 5)
    hz = cycles(hum_hz, seconds)
    out = []
    for i in range(n):
        turn = 2.0 * math.pi * hz * i / TONE_SR
        out.append(0.6 * air[i] * (0.85 + 0.3 * drift[i]) + math.sin(turn) + 0.4 * math.sin(2.0 * turn))
    write_loop(filename, at_rms(out, level_db))


# Sounds placed about the ship. sound_places.gd sets how loud each is where the visitor stands.


def gen_sea_layer(filename, seed, seconds, high_hz, low_hz, surges, depth, level_db):
    rng = random.Random(seed)
    n = seconds * TONE_SR
    body = loop_noise(rng, n, high_hz, low_hz)
    swell, spray = loop_drift(rng, n, surges), loop_drift(rng, n, surges * 3)
    out = [body[i] * (1.0 - depth + depth * swell[i] ** 2 * 2.0) * (0.85 + 0.3 * spray[i]) for i in range(n)]
    write_loop(filename, at_rms(out, level_db))


def gen_engine_hum():
    """Two slow reciprocating engines: low pitches a little apart, so that they beat."""
    seconds = 17
    n = seconds * TONE_SR
    parts = [(cycles(hz, seconds), lv) for hz, lv in ((38.0, 1.0), (39.3, 0.6), (57.0, 0.5), (76.0, 0.35), (114.0, 0.12))]
    out = [sum(lv * math.sin(2.0 * math.pi * hz * i / TONE_SR) for hz, lv in parts) for i in range(n)]
    write_loop("engine_hum.wav", at_rms(out, -24.0))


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
    write_loop("halyard_tap.wav", out)


def gen_funnel_roar():
    rng = random.Random(1402)
    seconds = 19
    n = seconds * TONE_SR
    deep = loop_noise(rng, n, 190.0, 35.0)
    throat = loop_noise(rng, n, 520.0, 260.0)
    drift = loop_drift(rng, n, 11)
    out = [(deep[i] + 0.35 * throat[i]) * (0.75 + 0.5 * drift[i]) for i in range(n)]
    write_loop("funnel_roar.wav", at_rms(out, -23.0))


def gen_creak(filename, seed, body_hz, slip_hz, dur_s):
    """A panel or a plate settling."""
    rng = random.Random(seed)
    out = [0.0] * int((dur_s + 0.3) * TONE_SR)
    add_creak(out, rng, 0.02, dur_s, slip_hz, body_hz, 1.0)
    finish(filename, out, 0.22, rate=TONE_SR)


def gen_spark(filename, seed, length_s):
    """A rotary spark gap: a quick, even run of small cracks while the key is down."""
    rng = random.Random(seed)
    n = int((length_s + 0.03) * SR)
    hiss = lowpass_onepole(bandpass(noise(rng, n), 1700.0, 0.7), 4200.0)
    out = []
    for i in range(n):
        t = i / SR
        tooth = math.exp(-((t * 420.0) % 1.0) / 0.22)
        env = min(1.0, t / 0.004) * min(1.0, max(0.0, length_s + 0.025 - t) / 0.025)
        out.append(hiss[i] * tooth * env)
    finish(filename, out, 0.20, fade_s=0.01)


def gen_footstep(filename, seed, freq_hz, decay_s, metallic=False, scuff_hz=750.0):
    rng = random.Random(seed)
    n = int(0.18 * SR)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    filt = lowpass_onepole(raw, 1600.0 if metallic else scuff_hz)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t / decay_s) * min(1.0, t / 0.004)
        body = math.sin(2.0 * math.pi * freq_hz * t)
        if metallic:
            body += 0.45 * math.sin(2.0 * math.pi * (freq_hz * 2.38) * t) * math.exp(-t / 0.03)
        out.append((0.45 * body + 0.55 * filt[i]) * env * 0.55)
    write_wav(filename, out)


def gen_brass_bell(filename, base_hz, double_strike=True):
    dur = 1.35 if double_strike else 1.15
    n = int(dur * SR)
    out = [0.0] * n
    strikes = [0.0, 0.19] if double_strike else [0.0]
    partials = [(1.0, 1.0, 0.48), (2.02, 0.55, 0.34), (2.76, 0.35, 0.24), (3.92, 0.22, 0.16), (5.15, 0.12, 0.10)]
    for st in strikes:
        s0 = int(st * SR)
        for i in range(s0, n):
            t = (i - s0) / SR
            attack = min(1.0, t / 0.003)
            val = 0.0
            for mult, amp, dec in partials:
                val += amp * math.sin(2.0 * math.pi * base_hz * mult * t) * math.exp(-t / dec)
            out[i] += val * attack * 0.42
    write_wav(filename, out)


def gen_door_wood():
    rng = random.Random(42)
    dur = 0.52
    n = int(dur * SR)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    thud = lowpass_onepole(raw, 360.0)
    latch = lowpass_onepole(raw, 2200.0)
    out = []
    for i in range(n):
        t = i / SR
        # Brass latch click at 0.02s
        c = math.exp(-abs(t - 0.03) / 0.012) * math.sin(2.0 * math.pi * 1450.0 * t) * 0.28
        # Heavy wooden door swing & settle at 0.14s
        d = (
            math.exp(-max(0.0, t - 0.12) / 0.09)
            * (1.0 if t >= 0.12 else 0.0)
            * (0.55 * thud[i] + 0.35 * math.sin(2.0 * math.pi * 110.0 * t))
        )
        out.append(c + d + 0.08 * latch[i] * math.exp(-t / 0.08))
    write_wav("door_wood_open.wav", out)


def gen_ui_chime():
    n = int(0.85 * SR)
    notes = [(523.25, 0.0), (659.25, 0.09), (783.99, 0.18)]  # Warm C5-E5-G5 brass triad
    out = [0.0] * n
    for freq, start in notes:
        s0 = int(start * SR)
        for i in range(s0, n):
            t = (i - s0) / SR
            env = min(1.0, t / 0.008) * math.exp(-t / 0.28)
            out[i] += (0.7 * math.sin(2.0 * math.pi * freq * t) + 0.25 * math.sin(2.0 * math.pi * freq * 2.0 * t)) * env * 0.25
    write_wav("ui_chime.wav", out)


def gen_ladder_climb():
    rng = random.Random(19120414)
    dur = 0.72
    n = int(dur * SR)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    clang = lowpass_onepole(raw, 2100.0)
    out = [0.0] * n
    # Three metallic boot-on-rung steps resonating inside the hollow steel foremast
    for step_idx, start_s in enumerate((0.04, 0.24, 0.44)):
        s0 = int(start_s * SR)
        base_hz = 290.0 + step_idx * 18.0
        for i in range(s0, min(n, s0 + int(0.24 * SR))):
            t = (i - s0) / SR
            env = min(1.0, t / 0.003) * math.exp(-t / 0.055)
            ring = (
                0.55 * math.sin(2.0 * math.pi * base_hz * t)
                + 0.35 * math.sin(2.0 * math.pi * (base_hz * 2.41) * t) * math.exp(-t / 0.03)
                + 0.20 * math.sin(2.0 * math.pi * (base_hz * 3.87) * t) * math.exp(-t / 0.02)
            )
            out[i] += (0.52 * ring + 0.48 * clang[i]) * env * 0.45
    write_wav("ladder_climb.wav", out)


def gen_ui_click():
    n = int(0.06 * SR)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.002) * math.exp(-t / 0.012)
        out.append(math.sin(2.0 * math.pi * 920.0 * t) * env * 0.4)
    write_wav("ui_click.wav", out)


# Milestone 2C room tones. Nothing is crossfaded: every part is built to repeat exactly
# once per loop, so the end runs into the start. Sines use whole cycles per loop, filters
# are run once around the loop to settle first, and events wrap past the end.


LOOP_GUARD = 32


def write_loop(filename, samples):
    """Write a loop with loop points, and a few samples of itself before and after.

    Resampling reads just past the loop's end. Without the guard it would read silence
    there, which is a click on every repeat.
    """
    write_wav(filename, samples[-LOOP_GUARD:] + samples + samples[:LOOP_GUARD], TONE_SR)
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
    write_loop("second_class_tone.wav", out)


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
    write_loop("third_class_tone.wav", out)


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
            0.095 * roar[i] * (0.75 + 0.5 * surge[i])
            + 0.020 * flame[i] * (0.4 + 0.7 * flicker[i] + 0.5 * surge[i])
            + 0.022 * fan
        )
    # 22 double strokes: a soft thud out, a lighter one back
    for stroke in range(22):
        at = (stroke + 0.3) * seconds / 22
        thud = [(62.0, 1.0, 0.070), (118.0, 0.55, 0.045), (236.0, 0.18, 0.022)]
        add_strike(out, at + rng.uniform(-0.012, 0.012), thud, 0.21 * rng.uniform(0.85, 1.0), 0.012)
        add_strike(out, at + 0.62 + rng.uniform(-0.012, 0.012), thud, 0.12 * rng.uniform(0.85, 1.0), 0.012)
    write_loop("boiler_room_tone.wav", out)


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
    write_loop("swimming_bath_tone.wav", out)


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
        out[i] = 0.14 * spark * edge * sum(a * math.sin(2.0 * math.pi * 500.0 * k * t) for k, a in harmonics)
    ring_out(out, 0.0, [(1350.0, 1.0, 0.004), (2900.0, 0.7, 0.003)], 0.14)
    ring_out(out, tone_s, [(1050.0, 1.0, 0.005), (2450.0, 0.6, 0.003)], 0.10)
    # Not scaled to a peak, so that the dot and the dash are equally loud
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
    finish("lookout_bell.wav", out, 0.62, 0.8)


def gen_electric_bell(filename, seed, base_hz, hits_per_s, ring_s, tail_s, peak):
    """A hammer driven by an electromagnet, beating on one steel gong."""
    rng = random.Random(seed)
    out = [0.0] * int((ring_s + tail_s) * SR)
    at = 0.0
    while at < ring_s:
        level = rng.uniform(0.75, 1.0) * min(1.0, 0.6 + at * 4.0)
        gong = [(base_hz, 1.0, 0.24), (base_hz * 1.004, 0.5, 0.24), (base_hz * 2.37, 0.6, 0.13), (base_hz * 3.86, 0.35, 0.07), (base_hz * 5.4, 0.18, 0.03)]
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
    finish("telephone_lift.wav", out, 0.65)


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
    finish("door_lever.wav", out, 0.62)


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
    finish("door_shut.wav", out, 0.85, 0.6)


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
    finish("page_turn.wav", out, 0.34)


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
    finish("crockery.wav", out, 0.36)


def gen_shovel_coal():
    """A steel shovel driven into coal, then the load thrown off it."""
    rng = random.Random(617)
    n = int(2.0 * SR)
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
    ring_out(out, 1.02, [(705.0, 0.8, 0.10), (1690.0, 0.5, 0.08), (3080.0, 0.25, 0.05)], 0.30)
    for _ in range(85):
        at = 1.06 + abs(rng.gauss(0.0, 0.17))
        size = rng.random()
        hz = 1150.0 - 850.0 * size
        ring_out(out, at, [(hz, 1.0, 0.007 + 0.013 * size), (hz * 2.3, 0.5, 0.005)], 0.10 + 0.24 * size * rng.random())
    finish("shovel_coal.wav", out, 0.55, 0.15)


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
    write_loop("door_rumble.wav", [1.8 * x for x in out])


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
    write_loop("crowd_murmur.wav", [0.07 * out[i] / rms + 0.006 * room[i] for i in range(n)])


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
    write_loop("flag_flap.wav", [2.4 * x for x in out])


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
    finish("ui_paper.wav", out, 0.20)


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
    finish("ui_brass.wav", out, 0.26)


def gen_ui_tick():
    """The focus rule reaching the next item: one tooth of a small ratchet, well damped."""
    rng = random.Random(1203)
    n = int(0.05 * SR)
    grit = bandpass(noise(rng, n), 1900.0, 1.0)
    out = []
    for i in range(n):
        t = i / SR
        out.append(min(1.0, t / 0.0008) * (math.sin(2.0 * math.pi * 740.0 * t) * math.exp(-t / 0.006) + 0.7 * grit[i] * math.exp(-t / 0.004)))
    finish("ui_tick.wav", out, 0.13, fade_s=0.01)


def main():
    gen_ocean_wind()
    gen_room_tone("bridge_room_tone.wav", seed=101, hum_hz=48.0, brightness_hz=320.0, level_db=-33.3)
    gen_room_tone("marconi_room_tone.wav", seed=202, hum_hz=120.0, brightness_hz=580.0, level_db=-30.5)
    gen_room_tone("grand_staircase_tone.wav", seed=303, hum_hz=42.0, brightness_hz=240.0, level_db=-32.6)
    gen_room_tone("cafe_parisien_tone.wav", seed=404, hum_hz=54.0, brightness_hz=760.0, level_db=-33.8)
    gen_footstep("footstep_marble_1.wav", seed=41, freq_hz=410.0, decay_s=0.019, metallic=False)
    gen_footstep("footstep_marble_2.wav", seed=42, freq_hz=448.0, decay_s=0.017, metallic=False)
    gen_footstep("footstep_teak_1.wav", seed=11, freq_hz=155.0, decay_s=0.032, metallic=False)
    gen_footstep("footstep_teak_2.wav", seed=12, freq_hz=172.0, decay_s=0.028, metallic=False)
    gen_footstep("footstep_steel_1.wav", seed=21, freq_hz=260.0, decay_s=0.038, metallic=True)
    gen_footstep("footstep_steel_2.wav", seed=22, freq_hz=290.0, decay_s=0.034, metallic=True)
    gen_footstep("footstep_carpet_1.wav", seed=31, freq_hz=110.0, decay_s=0.024, metallic=False)
    gen_footstep("footstep_carpet_2.wav", seed=32, freq_hz=118.0, decay_s=0.022, metallic=False)
    gen_footstep("footstep_linoleum_1.wav", seed=51, freq_hz=228.0, decay_s=0.021, scuff_hz=1500.0)
    gen_footstep("footstep_linoleum_2.wav", seed=52, freq_hz=246.0, decay_s=0.019, scuff_hz=1500.0)
    for surface, seed, freq_hz, decay_s, metallic, scuff_hz in (
            ("marble", 43, 428.0, 0.018, False, 750.0), ("teak", 13, 163.0, 0.030, False, 750.0),
            ("steel", 23, 275.0, 0.036, True, 750.0), ("carpet", 33, 114.0, 0.023, False, 750.0),
            ("linoleum", 53, 237.0, 0.020, False, 1500.0)):
        for i, shift in enumerate((1.0, 0.93, 1.08)):
            gen_footstep("footstep_%s_%d.wav" % (surface, i + 3), seed + 100 * i, freq_hz * shift,
                         decay_s * (2.0 - shift), metallic, scuff_hz)
    gen_brass_bell("telegraph_bell.wav", base_hz=1080.0, double_strike=True)
    gen_brass_bell("telegraph_reply.wav", base_hz=860.0, double_strike=False)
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
    gen_electric_bell("telephone_ring.wav", 610, base_hz=1480.0, hits_per_s=17.0, ring_s=1.3, tail_s=1.0, peak=0.40)
    gen_telephone_lift()
    gen_electric_bell("door_warning_bell.wav", 611, base_hz=690.0, hits_per_s=9.0, ring_s=2.4, tail_s=1.2, peak=0.60)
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
