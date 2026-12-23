"""Put the pictures from tests/capture_people.gd into labelled sheets and short films.

blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/review_sheets.py -- [sheets] [films]
Reads build/visual-review/people and writes build/people-review.
"""
import glob
import os
import sys

import blf
import bpy
import imbuf
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SHOTS = os.path.join(ROOT, "build", "visual-review", "people")
OUT = os.path.join(ROOT, "build", "people-review")
PLACES = (("boat_deck", "Boat Deck"), ("library", "Second-class library"), ("boiler_room", "Boiler Room 6"))
NAMES = {"woman": "First-class woman in a day dress", "fireman": "Fireman"}


def load(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)[::-1]


def sheet(path, title, rows, width=960, height=540):
    """rows: lists of (label, picture path or None)."""
    head, bar = 70, 40
    cols = max(len(r) for r in rows)
    page = np.full((head + len(rows) * (height + bar), cols * width, 4), (.07, .07, .08, 1), np.float32)
    texts = [(16, 22, 34, title)]
    for y, row in enumerate(rows):
        for x, (label, file) in enumerate(row):
            top = head + y * (height + bar)
            texts.append((x * width + 14, top + 11, 23, label))
            if file is None:
                continue
            px = load(os.path.join(SHOTS, file + ".jpg"))
            if px.shape[:2] != (height, width):
                iy = (np.arange(height) + .5) * px.shape[0] / height
                ix = (np.arange(width) + .5) * px.shape[1] / width
                px = px[iy.astype(int)][:, ix.astype(int)]
            page[top + bar:top + bar + height, x * width:(x + 1) * width] = px
    img = bpy.data.images.new("sheet", page.shape[1], page.shape[0])
    img.pixels.foreach_set(page[::-1].ravel())
    plain = os.path.join(OUT, "plain.png")
    img.filepath_raw, img.file_format = plain, "PNG"
    img.save()
    bpy.data.images.remove(img)
    buf = imbuf.load(plain)
    with blf.bind_imbuf(0, buf):
        for x, y, size, text in texts:
            blf.size(0, size)
            blf.color(0, .95, .93, .88, 1)
            blf.position(0, x, page.shape[0] - y - size * .75, 0)
            blf.draw_buffer(0, text)
    imbuf.write(buf, filepath=path)
    os.remove(plain)
    print("sheet", path, page.shape[1], "x", page.shape[0])


def film(folder, path, fps=15):
    frames = sorted(os.path.basename(f) for f in glob.glob(os.path.join(folder, "*.jpg")))
    scene = bpy.data.scenes.new("film")
    scene.sequence_editor_create()
    strip = scene.sequence_editor.strips.new_image("film", os.path.join(folder, frames[0]), 1, 1)
    for f in frames[1:]:
        strip.elements.append(f)
    strip.frame_final_duration = len(frames)
    r = scene.render
    r.resolution_x, r.resolution_y, r.resolution_percentage, r.fps = 960, 540, 100, fps
    scene.frame_start, scene.frame_end = 1, len(frames)
    scene.view_settings.view_transform = "Standard"
    if hasattr(r.image_settings, "media_type"):
        r.image_settings.media_type = "VIDEO"
    r.image_settings.file_format = "FFMPEG"
    r.ffmpeg.format, r.ffmpeg.codec, r.ffmpeg.constant_rate_factor = "MPEG4", "H264", "HIGH"
    r.filepath = path
    bpy.ops.render.render(animation=True, scene=scene.name)
    print("film", path, len(frames), "frames")


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["sheets", "films"]
    os.makedirs(OUT, exist_ok=True)
    if "sheets" in words:
        for figure, name in NAMES.items():
            rows = []
            for place, label in PLACES:
                for time in ("day", "night"):
                    row = [(f"{label}, {time}, {what}", f"{place}_{figure}_{view}_{time}") for view, what in
                           (("near", "about 2 m"), ("face", "about 1 m"), ("far", "at a distance"))]
                    clip = "sit" if figure == "woman" else "work"
                    if figure == "fireman" or place == "library":
                        row.append((f"{label}, {time}, {'sitting' if clip == 'sit' else 'shovelling'}", f"{place}_{figure}_{clip}_{time}"))
                    rows.append(row)
            sheet(os.path.join(OUT, f"{figure}_contact_sheet.png"), f"{name}: three places, day and night (in the game, made with MPFB)", rows)
        rows = []
        for figure, name in NAMES.items():
            for place, label in PLACES[:2]:
                rows.append([(f"{method}: {name}, {label}, {what}", f"{place}_{own}{figure}_{view}_day")
                             for own, method in (("", "MPFB"), ("own_", "Own scripts")) for view, what in (("near", "2 m"), ("face", "1 m"))])
        sheet(os.path.join(OUT, "method_comparison.png"), "Body and face from MPFB (left) and from our own scripts (right). Clothes and movements are shared", rows)
    if "films" in words:
        for figure in NAMES:
            for place, _ in PLACES:
                film(os.path.join(SHOTS, f"{place}_{figure}"), os.path.join(OUT, f"{figure}_{place}.mp4"))


main()
