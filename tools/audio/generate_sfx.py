"""
Deterministic pure-Python audio synthesizer for RMS Titanic 3D Explorer (Milestone 1).
Generates clean, seamless 16-bit 44.1kHz mono WAV assets under assets/audio/.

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


def write_wav(filename, samples):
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
        wf.setframerate(SR)
        wf.writeframes(bytes(data))
    print(f"[generate_sfx] Wrote {filename} ({len(samples)/SR:.2f}s)")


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


def gen_footstep(filename, seed, freq_hz, decay_s, metallic=False):
    rng = random.Random(seed)
    n = int(0.18 * SR)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    filt = lowpass_onepole(raw, 1600.0 if metallic else 750.0)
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
    gen_brass_bell("telegraph_bell.wav", base_hz=1080.0, double_strike=True)
    gen_brass_bell("telegraph_reply.wav", base_hz=860.0, double_strike=False)
    gen_door_wood()
    gen_ladder_climb()
    gen_ui_chime()
    gen_ui_click()


if __name__ == "__main__":
    main()
