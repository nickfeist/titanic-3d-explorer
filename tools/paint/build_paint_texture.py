"""Makes assets/textures/ship_paint.png, the tiling marks in the ship's paint. Needs numpy, which Blender brings:

    blender --background --factory-startup --python-exit-code 1 --python tools/paint/build_paint_texture.py

r, g   slope of the brush and roller marks across and up, 0.5 is flat (brush strokes run across)
b      uneven film: soft clouds, spread evenly from 0 to 1
a      runs and streaks that fall down the picture, spread evenly from 0 to 1
"""
import os

import bpy
import numpy as np

OUT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures", "ship_paint.png"))
N = 1024
rng = np.random.default_rng(1911)
fy = np.fft.fftfreq(N)[:, None] * N
fx = np.fft.fftfreq(N)[None, :] * N


def field(weight):
    """Tiling noise whose waves have the given strength by frequency."""
    f = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * weight).real
    return (f - f.mean()) / f.std()


def even(f):
    return np.argsort(np.argsort(f, axis=None), axis=None).reshape(N, N) / (N * N - 1)


r = np.hypot(fx, fy)
r[0, 0] = 1
strokes = field(np.exp(-(fx / 7) ** 2 - (fy / 130) ** 2) * (np.abs(fy) > 8))
stipple = field(np.exp(-((r - 90) / 45) ** 2))
height = strokes * .8 + stipple * .35
sx = np.roll(height, -1, 1) - np.roll(height, 1, 1)
sy = np.roll(height, -1, 0) - np.roll(height, 1, 0)
slope = lambda s: np.clip(.5 + s / (6 * max(sx.std(), sy.std())), 0, 1)
cloud = even(field(r ** -1.5 * (r < 200) * (r > 1.5)))
runs = even(field(np.exp(-(fy / 2.6) ** 2) * (np.abs(fx) + 4) ** -.75 * (np.abs(fx) > 3) * np.exp(-(fx / 220) ** 2)))

image = bpy.data.images.new("ship_paint", N, N, alpha=True, float_buffer=False)
image.colorspace_settings.name = "Non-Color"
image.alpha_mode = "CHANNEL_PACKED"
image.pixels.foreach_set(np.stack([slope(sx), slope(sy), cloud, runs], -1).astype(np.float32).ravel())
image.filepath_raw = OUT
image.file_format = "PNG"
image.save()
print("wrote", OUT)
