"""
Deterministic pure-Python audio synthesizer for RMS Titanic 3D Explorer (Milestone 1).
Generates clean, seamless 16-bit mono WAV assets under assets/audio/: 44.1 kHz, except
the long Milestone 2C room tones, which hold very little above 6 kHz and use 22.05 kHz.

Usage:
  python3 tools/audio/generate_sfx.py
"""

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


def gen_ocean_wind():
    rng = random.Random(1912)
    dur = 4.35
    n = int(dur * SR)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    surf = lowpass_onepole(raw, 420.0)
    wind = lowpass_onepole(raw, 1100.0)
    out = []
    for i in range(n):
        t = i / SR
        swell = 0.55 + 0.45 * math.sin(2.0 * math.pi * t / 4.0)
        breeze = 0.70 + 0.30 * math.sin(2.0 * math.pi * t / 2.0 + 1.1)
        # Subtle distant reciprocating engine thrum (~28 Hz & 56 Hz)
        hum = 0.04 * math.sin(2.0 * math.pi * 28.0 * t) + 0.025 * math.sin(2.0 * math.pi * 56.0 * t)
        out.append(0.45 * surf[i] * swell + 0.16 * wind[i] * breeze + hum)
    write_wav("ocean_wind_loop.wav", make_seamless_loop(out, 0.35))


def gen_room_tone(filename, seed, hum_hz, brightness_hz, amp=0.28):
    rng = random.Random(seed)
    dur = 3.35
    n = int(dur * SR)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    air = lowpass_onepole(raw, brightness_hz)
    out = []
    for i in range(n):
        t = i / SR
        hum = 0.12 * math.sin(2.0 * math.pi * hum_hz * t) + 0.05 * math.sin(2.0 * math.pi * hum_hz * 2.0 * t)
        out.append((0.28 * air[i] + hum) * amp)
    write_wav(filename, make_seamless_loop(out, 0.35))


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


def main():
    gen_ocean_wind()
    gen_room_tone("bridge_room_tone.wav", seed=101, hum_hz=48.0, brightness_hz=320.0, amp=0.22)
    gen_room_tone("marconi_room_tone.wav", seed=202, hum_hz=120.0, brightness_hz=580.0, amp=0.30)
    gen_room_tone("grand_staircase_tone.wav", seed=303, hum_hz=42.0, brightness_hz=240.0, amp=0.24)
    gen_room_tone("cafe_parisien_tone.wav", seed=404, hum_hz=54.0, brightness_hz=760.0, amp=0.20)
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
    gen_brass_bell("telegraph_bell.wav", base_hz=1080.0, double_strike=True)
    gen_brass_bell("telegraph_reply.wav", base_hz=860.0, double_strike=False)
    gen_door_wood()
    gen_ladder_climb()
    gen_ui_chime()
    gen_ui_click()
    gen_second_class_tone()
    gen_third_class_tone()
    gen_boiler_room_tone()


if __name__ == "__main__":
    main()
