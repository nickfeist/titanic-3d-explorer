"""Stage a clean release build with a test-only entry point. Run from repo root.

usage: export_benchmark.py [--driver benchmark_m2b.gd] [--pack-only] [--cold] [macos.zip template]

--cold writes Cold.app under a name and an id never used before. The first run of it
starts with no stored shaders, and the visitor's own game data is not touched.

--pack-only needs no export template. It writes Benchmark.pck. A release engine
refuses --main-pack, so put the pack into a copy of an earlier Benchmark.app:
  cp -R /path/to/earlier/Benchmark.app build/visual-review/Benchmark.app
  cp build/visual-review/Benchmark.pck "build/visual-review/Benchmark.app/Contents/Resources/Titanic Benchmark.pck"
  codesign --force --deep -s - build/visual-review/Benchmark.app
This tests the new content on that release engine, not a build from new templates.
"""
from pathlib import Path
from shutil import copytree
import subprocess
import sys
from tempfile import TemporaryDirectory
from time import time

root = Path(__file__).resolve().parents[1]
out = root / "build/visual-review"
out.mkdir(parents=True, exist_ok=True)
args = sys.argv[1:]
driver = "benchmark_m15.gd"
pack_only = "--pack-only" in args
if pack_only:
    args.remove("--pack-only")
name, bundle, app = "Titanic Benchmark", "org.titanic3d.benchmark", "Benchmark.app"
if "--cold" in args:
    args.remove("--cold")
    stamp = str(int(time()))
    name, bundle, app = "Titanic Cold " + stamp, "org.titanic3d.cold" + stamp, "Cold.app"
if "--driver" in args:
    at = args.index("--driver")
    driver = Path(args[at+1]).name
    del args[at:at+2]
with TemporaryDirectory(prefix="titanic-benchmark-") as d:
    stage = Path(d)
    for folder in ("assets", "data", "scenes", "scripts"):
        copytree(root/folder, stage/folder)
    config = (root/"project.godot").read_text()
    config = config.replace('res://scenes/boot.tscn', 'res://benchmark.tscn')
    config = config.replace('config/name="RMS Titanic 3D Explorer"', f'config/name="{name}"')
    (stage/"project.godot").write_text(config)
    # The preset leaves tests/ out of builds, so stage the drivers elsewhere.
    (stage/"benchmark").mkdir()
    for script in (root/"tests").glob("benchmark_*.gd"):
        (stage/"benchmark"/script.name).write_text(script.read_text().replace("res://tests/", "res://benchmark/"))
    # The view lists are read from the repository, but the files they preload must be in the build.
    for part in ("fixtures", "m2c", "m3"):
        (stage/"benchmark"/part).mkdir()
        for script in (root/"tests"/part).glob("*.gd"):
            (stage/"benchmark"/part/script.name).write_text(script.read_text().replace("res://tests/", "res://benchmark/"))
    (stage/"benchmark.tscn").write_text(f"""[gd_scene format=3]
[ext_resource type="Script" path="res://benchmark/{driver}" id="1"]
[node name="Benchmark" type="Node"]
script = ExtResource("1")
""")
    preset = (root/"export_presets.cfg").read_text()
    preset = preset.replace("org.titanic3d.explorer", bundle)
    if args:
        template = Path(args[0]).resolve(strict=True)
        preset = preset.replace('custom_template/release=""', f'custom_template/release="{template}"')
        preset = preset.replace('custom_template/debug=""', f'custom_template/debug="{template}"')
    (stage/"export_presets.cfg").write_text(preset)
    for job, step in [('import', ['--import']), ('export', ['--export-pack', 'macOS', out/'Benchmark.pck'] if pack_only
                                                 else ['--export-release', 'macOS', out/app])]:
        log = out/f'{job}.log'
        with log.open('w') as f:
            # Baking shaders needs the graphics chip, so only the import is headless.
            subprocess.run(['godot', *(['--headless'] if job == 'import' else []), *step], cwd=stage, check=True,
                           stdout=f, stderr=subprocess.STDOUT)
        if 'ERROR:' in log.read_text():
            raise RuntimeError(f"Godot reported errors, see {log}")
