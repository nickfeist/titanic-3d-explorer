"""Bake tileable surface slopes and two scales of turbulent foam in Blender."""
import os

import bpy
import numpy as np

SIZE = 1024
rng = np.random.default_rng(1912)
f = np.fft.fftfreq(SIZE) * SIZE
x, y = f[None, :], f[:, None]


def field(peak, spread, directional=False):
    """Band-limit periodic Gaussian noise in frequency space."""
    radius = np.hypot(x, y)
    amplitude = np.exp(-0.5 * (np.log(np.maximum(radius, 0.1) / peak) / spread)**2)
    amplitude[0, 0] = 0
    if directional:
        amplitude *= (0.2 + ((x * 0.85 + y * 0.53) / np.maximum(radius, 1))**2)
    noise = np.fft.fft2(rng.normal(size=(SIZE, SIZE)))
    surface = np.fft.ifft2(noise * amplitude / np.maximum(radius, 1)).real
    return surface / surface.std()


height = field(10, 0.65, True) + field(48, 0.7, True) * 0.18
dy, dx = np.gradient(height)
scale = 0.135 / np.hypot(dx.std(), dy.std())
rgba = np.stack([dx * scale, dy * scale, field(7, 1.0) * 0.16, field(48, 1.2) * 0.16], axis=-1)
img = bpy.data.images.new("Sea", width=SIZE, height=SIZE, alpha=True)
img.colorspace_settings.name = "Non-Color"
img.alpha_mode = "CHANNEL_PACKED"
img.pixels.foreach_set(np.clip(0.5 + rgba[::-1], 0, 1).astype(np.float32).ravel())
img.filepath_raw = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../assets/textures/sea.png"))
img.file_format = "PNG"
img.save()
