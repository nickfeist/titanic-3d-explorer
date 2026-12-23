"""Stage a clean release build with a test-only entry point. Run from repo root."""
from pathlib import Path
from shutil import copytree
import subprocess
import sys
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[1]
out = root / "build/visual-review"
out.mkdir(parents=True, exist_ok=True)
with TemporaryDirectory(prefix="titanic-benchmark-") as d:
    stage = Path(d)
    for folder in ("assets", "data", "scenes", "scripts"):
        copytree(root/folder, stage/folder)
    config = (root/"project.godot").read_text()
    config = config.replace('res://scenes/main.tscn', 'res://benchmark.tscn')
    config = config.replace('config/name="RMS Titanic 3D Explorer"', 'config/name="Titanic Benchmark"')
    (stage/"project.godot").write_text(config)
    (stage/"benchmark.gd").write_text((root/"tests/benchmark_m15.gd").read_text())
    (stage/"benchmark.tscn").write_text("""[gd_scene format=3]
[ext_resource type="Script" path="res://benchmark.gd" id="1"]
[node name="Benchmark" type="Node"]
script = ExtResource("1")
""")
    preset = (root/"export_presets.cfg").read_text()
    if len(sys.argv) > 1:
        template = Path(sys.argv[1]).resolve(strict=True)
        preset = preset.replace('custom_template/release=""', f'custom_template/release="{template}"')
        preset = preset.replace('custom_template/debug=""', f'custom_template/debug="{template}"')
    (stage/"export_presets.cfg").write_text(preset)
    for name, args in [('import', ['--import']), ('export', ['--export-release', 'macOS', out/'Benchmark.app'])]:
        log = out/f'{name}.log'
        with log.open('w') as f:
            subprocess.run(['godot', '--headless', *args], cwd=stage, check=True,
                           stdout=f, stderr=subprocess.STDOUT)
        if 'ERROR:' in log.read_text():
            raise RuntimeError(f"Godot reported errors, see {log}")
