"""
Deterministic 1024x1024 tileable PBR texture generator (Albedo, Normal, Roughness)
running inside Blender 5.3.1's bundled NumPy + bpy.data.images.

Usage:
  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/generate_textures.py
"""

import os
import bpy
import numpy as np

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "textures")
SIZE = 512  # Crisp 512x512 seamless tiled PBR maps (fast build + ultra-sharp with UV repeat)


def save_rgba(filename: str, rgba: np.ndarray, is_data: bool = False) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    h, w, _ = rgba.shape
    img = bpy.data.images.new(filename, width=w, height=h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color" if is_data else "sRGB"
    # Flip vertically for PNG top-to-bottom convention
    flat = np.clip(rgba[::-1, :, :], 0.0, 1.0).astype(np.float32).ravel()
    img.pixels.foreach_set(flat)
    out_path = os.path.join(OUT_DIR, filename)
    img.filepath_raw = out_path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print(f"[generate_textures] Wrote {filename} ({w}x{h})")


def height_to_normal(height: np.ndarray, strength: float = 2.5) -> np.ndarray:
    """Convert periodic 2D heightfield [0..1] to OpenGL tangent-space normal RGBA."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = dy
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    rgba = np.ones((height.shape[0], height.shape[1], 4), dtype=np.float32)
    rgba[:, :, 0] = nx * inv_len * 0.5 + 0.5
    rgba[:, :, 1] = ny * inv_len * 0.5 + 0.5
    rgba[:, :, 2] = nz * inv_len * 0.5 + 0.5
    return rgba


def smooth_noise_2d(size: int, freq: int, seed: int) -> np.ndarray:
    """Periodic bilinear-interpolated value noise in [0..1]."""
    rng = np.random.default_rng(seed)
    grid = rng.random((freq, freq), dtype=np.float32)
    coords = np.linspace(0, freq, size, endpoint=False)
    ix = np.floor(coords).astype(np.int32)
    fx = coords - ix
    fx = fx * fx * (3.0 - 2.0 * fx)
    ix1 = (ix + 1) % freq
    # Interpolate along X then Y
    g00 = grid[ix[:, None], ix[None, :]]
    g10 = grid[ix[:, None], ix1[None, :]]
    g01 = grid[ix1[:, None], ix[None, :]]
    g11 = grid[ix1[:, None], ix1[None, :]]
    top = g00 * (1.0 - fx[None, :]) + g10 * fx[None, :]
    bot = g01 * (1.0 - fx[None, :]) + g11 * fx[None, :]
    return top * (1.0 - fx[:, None]) + bot * fx[:, None]


def fbm_2d(size: int, base_freq: int, octaves: int, seed: int) -> np.ndarray:
    total = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    for i in range(octaves):
        f = min(size // 2, base_freq * (2 ** i))
        total += smooth_noise_2d(size, f, seed + i * 37) * amp
        norm += amp
        amp *= 0.5
    return total / max(norm, 1e-6)


def make_teak_deck():
    n = SIZE
    rng = np.random.default_rng(1912)
    y = np.linspace(0.0, 1.0, n, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, n, endpoint=False)[None, :]

    num_planks = 8
    plank_idx = np.floor(x * num_planks).astype(np.int32)
    plank_u = (x * num_planks) - plank_idx
    # Staggered butt joints per plank
    stagger = rng.random(num_planks)
    y_staggered = (y + stagger[plank_idx]) % 1.0
    butt_idx = np.floor(y_staggered * 2.0).astype(np.int32)
    butt_v = (y_staggered * 2.0) - butt_idx

    # Dark pitched caulking seams
    seam_x = (plank_u < 0.055) | (plank_u > 0.945)
    seam_y = (butt_v < 0.014) | (butt_v > 0.986)
    seam = seam_x | seam_y

    # Wood grain elongated along Y
    grain_warp = fbm_2d(n, 4, 4, 101)
    fine_grain = np.sin((x * 58.0 + grain_warp * 4.5 + plank_idx * 1.7) * np.pi * 2.0) * 0.5 + 0.5
    micro = fbm_2d(n, 16, 3, 202)
    plank_tone = (rng.uniform(-0.07, 0.07, (num_planks, 2)))[plank_idx, butt_idx]

    base = np.zeros((n, n, 4), dtype=np.float32)
    base[:, :, 3] = 1.0
    # Warm weathered teak colors
    tone = 0.78 + 0.16 * fine_grain + 0.08 * (micro - 0.5) + plank_tone
    base[:, :, 0] = np.clip(0.54 * tone, 0.0, 1.0)
    base[:, :, 1] = np.clip(0.39 * tone, 0.0, 1.0)
    base[:, :, 2] = np.clip(0.24 * tone, 0.0, 1.0)
    # Dark caulking
    base[seam, 0] = 0.06
    base[seam, 1] = 0.05
    base[seam, 2] = 0.04

    height = 0.75 + 0.12 * fine_grain + 0.08 * micro
    height[seam] = 0.12
    rough = np.full((n, n, 4), 1.0, dtype=np.float32)
    r_val = np.clip(0.68 - 0.10 * fine_grain + 0.12 * micro, 0.35, 0.92)
    r_val[seam] = 0.90
    rough[:, :, 0] = r_val
    rough[:, :, 1] = r_val
    rough[:, :, 2] = r_val

    save_rgba("teak_albedo.png", base, is_data=False)
    save_rgba("teak_normal.png", height_to_normal(height, 4.5), is_data=True)
    save_rgba("teak_roughness.png", rough, is_data=True)


def make_riveted_steel():
    n = SIZE
    y = np.linspace(0.0, 1.0, n, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, n, endpoint=False)[None, :]

    rows, cols = 4, 2
    py = (y * rows) % 1.0
    px = (x * cols + (np.floor(y * rows) % 2) * 0.5) % 1.0

    # Plate lap step
    height = 0.55 + 0.07 * fbm_2d(n, 8, 4, 303)
    height += np.where(py < 0.05, -0.22, 0.0)
    height += np.where(px < 0.025, -0.18, 0.0)

    # Rivet domes along horizontal & vertical laps
    rivet_x = (x * 32.0) % 1.0 - 0.5
    rivet_y_band = np.abs(py - 0.09) * rows
    d_h = np.sqrt((rivet_x / 32.0) ** 2 + (rivet_y_band / rows) ** 2)
    rivets_h = np.clip(1.0 - d_h / 0.0085, 0.0, 1.0) ** 0.6

    rivet_y = (y * 32.0) % 1.0 - 0.5
    rivet_x_band = np.abs(px - 0.055) * cols
    d_v = np.sqrt((rivet_x_band / cols) ** 2 + (rivet_y / 32.0) ** 2)
    rivets_v = np.clip(1.0 - d_v / 0.0085, 0.0, 1.0) ** 0.6

    height += 0.28 * np.maximum(rivets_h, rivets_v)
    rough_v = np.clip(0.52 + 0.22 * fbm_2d(n, 10, 4, 309) - 0.12 * np.maximum(rivets_h, rivets_v), 0.25, 0.88)
    rough = np.ones((n, n, 4), dtype=np.float32)
    rough[:, :, 0] = rough_v
    rough[:, :, 1] = rough_v
    rough[:, :, 2] = rough_v

    save_rgba("steel_plate_normal.png", height_to_normal(height, 5.2), is_data=True)
    save_rgba("steel_plate_roughness.png", rough, is_data=True)


def make_wood_set(prefix: str, rgb_base, seed: int, rough_base: float):
    n = SIZE
    x = np.linspace(0.0, 1.0, n, endpoint=False)[None, :]
    warp = fbm_2d(n, 4, 4, seed)
    rings = np.sin((x * 26.0 + warp * 5.2) * np.pi * 2.0) * 0.5 + 0.5
    fine = fbm_2d(n, 24, 3, seed + 17)
    tone = 0.72 + 0.22 * rings + 0.10 * (fine - 0.5)

    albedo = np.ones((n, n, 4), dtype=np.float32)
    for c in range(3):
        albedo[:, :, c] = np.clip(rgb_base[c] * tone, 0.0, 1.0)

    height = 0.5 + 0.18 * rings + 0.12 * fine
    r_v = np.clip(rough_base + 0.14 * (1.0 - rings) + 0.08 * (fine - 0.5), 0.16, 0.82)
    rough = np.ones((n, n, 4), dtype=np.float32)
    rough[:, :, 0] = r_v
    rough[:, :, 1] = r_v
    rough[:, :, 2] = r_v

    save_rgba(f"{prefix}_albedo.png", albedo, is_data=False)
    save_rgba(f"{prefix}_normal.png", height_to_normal(height, 2.2), is_data=True)
    save_rgba(f"{prefix}_roughness.png", rough, is_data=True)


def make_edwardian_linoleum():
    n = SIZE
    y = np.linspace(0.0, 1.0, n, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, n, endpoint=False)[None, :]
    tiles = 6
    tx = np.floor(x * tiles).astype(np.int32)
    ty = np.floor(y * tiles).astype(np.int32)
    ux = (x * tiles) - tx
    uy = (y * tiles) - ty

    checker = ((tx + ty) % 2) == 0
    grout = (ux < 0.03) | (ux > 0.97) | (uy < 0.03) | (uy > 0.97)
    inner_border = ((np.abs(ux - 0.5) > 0.36) & (np.abs(ux - 0.5) < 0.42)) | ((np.abs(uy - 0.5) > 0.36) & (np.abs(uy - 0.5) < 0.42))
    wear = fbm_2d(n, 8, 4, 515)

    albedo = np.ones((n, n, 4), dtype=np.float32)
    # Warm Edwardian cream & deep slate-terracotta linoleum tiles
    c_light = np.array([0.74, 0.67, 0.54], dtype=np.float32)
    c_dark = np.array([0.22, 0.25, 0.29], dtype=np.float32)
    c_accent = np.array([0.48, 0.26, 0.19], dtype=np.float32)
    for c in range(3):
        col = np.where(checker, c_light[c], c_dark[c])
        col = np.where(inner_border & checker, c_accent[c], col)
        col = col * (0.90 + 0.16 * wear)
        col = np.where(grout, 0.11, col)
        albedo[:, :, c] = np.clip(col, 0.0, 1.0)

    height = 0.65 + 0.05 * wear
    height[grout] = 0.20
    r_v = np.clip(0.38 + 0.20 * wear, 0.22, 0.78)
    r_v[grout] = 0.85
    rough = np.ones((n, n, 4), dtype=np.float32)
    rough[:, :, 0] = r_v
    rough[:, :, 1] = r_v
    rough[:, :, 2] = r_v

    save_rgba("marconi_floor_albedo.png", albedo, is_data=False)
    save_rgba("marconi_floor_normal.png", height_to_normal(height, 3.0), is_data=True)
    save_rgba("marconi_floor_roughness.png", rough, is_data=True)


def make_cream_beadboard():
    n = SIZE
    x = np.linspace(0.0, 1.0, n, endpoint=False)[None, :]
    grooves = 12
    u = (x * grooves) % 1.0
    seam = np.broadcast_to((u < 0.07) | (u > 0.93), (n, n))
    paint = fbm_2d(n, 12, 4, 707)

    albedo = np.ones((n, n, 4), dtype=np.float32)
    tone = 0.94 + 0.06 * (paint - 0.5)
    albedo[:, :, 0] = np.clip(0.89 * tone, 0.0, 1.0)
    albedo[:, :, 1] = np.clip(0.85 * tone, 0.0, 1.0)
    albedo[:, :, 2] = np.clip(0.76 * tone, 0.0, 1.0)
    albedo[seam, :3] *= 0.84

    height = 0.70 + 0.04 * paint
    height[seam] = 0.28
    save_rgba("wall_cream_albedo.png", albedo, is_data=False)
    save_rgba("wall_cream_normal.png", height_to_normal(height, 3.4), is_data=True)


def make_brushed_brass():
    n = SIZE
    y = np.linspace(0.0, 1.0, n, endpoint=False)[:, None]
    streak = smooth_noise_2d(n, 128, 808) * 0.4 + fbm_2d(n, 8, 3, 819) * 0.6
    # Stretch horizontally for brushed grain
    brushed = 0.5 * streak + 0.5 * np.roll(streak, 3, axis=1)
    r_v = np.clip(0.18 + 0.22 * brushed, 0.12, 0.48)
    rough = np.ones((n, n, 4), dtype=np.float32)
    rough[:, :, 0] = r_v
    rough[:, :, 1] = r_v
    rough[:, :, 2] = r_v
    save_rgba("brass_normal.png", height_to_normal(brushed, 1.4), is_data=True)
    save_rgba("brass_roughness.png", rough, is_data=True)


def main():
    make_teak_deck()
    make_riveted_steel()
    make_wood_set("mahogany", (0.34, 0.13, 0.07), seed=401, rough_base=0.28)
    make_wood_set("oak", (0.48, 0.30, 0.15), seed=409, rough_base=0.38)
    make_edwardian_linoleum()
    make_cream_beadboard()
    make_brushed_brass()


if __name__ == "__main__":
    main()
