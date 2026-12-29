"""Stage the offline Card03 and Card01 preview inside a managed tests task."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("task", type=Path)
parser.add_argument("build", type=int)
args = parser.parse_args()
task = args.task.resolve()
assert task.parent == Path("tmp/tests").resolve()
assert json.loads((task / ".ccg-task.json").read_text())["state"] == "active"
assert args.build > 0
project = task / "preview"
project.mkdir()
engine = Path("engine/godot-standard-4.7.2/Godot_v4.7.2-stable_win64_console.exe")
assets = Path("assets/cards")
source = Path("godot")


def write(path, text):
    (project / path).write_text(text, encoding="utf-8")


def run(step, *flags):
    log = task / (step + ".log")
    with log.open("w", encoding="utf-8") as stream:
        result = subprocess.run([engine, "--headless", "--path", project, *flags],
                                stdout=stream, stderr=subprocess.STDOUT)
    text = log.read_text(encoding="utf-8", errors="replace")
    if result.returncode or "ERROR:" in text:
        raise RuntimeError(text[-2500:])


def copy(path):
    (project / path).parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source / path, project / path)


for script in ["card01.gd", "card01.gdshader", "card01.gdshaderinc",
               "card01_arms.gdshaderinc", "card01_hair.gdshaderinc",
               "card03.gd", "card03.gdshaderinc", "card_editor_layer.gdshader",
               "card_editor_layer_base.gdshaderinc", "card_editor_viewport.gd"]:
    copy(Path("game/cards") / script)
# 共用视口会预载其他卡框，本次预览包不使用该资源，导出时移除引用。
viewport = Path("game/cards/card_editor_viewport.gd")
code = (project / viewport).read_text(encoding="utf-8")
write(viewport, code.replace('const INTEL_FRAME := preload("res://assets/cards/frames/sunbringer_intel.png")',
                             'var INTEL_FRAME: Texture2D'))
art = assets / "illustrations/card03"
files = [art / name for name in ("alternate.png", "arms.svg", "cinema.png", "expression.svg",
         "foreground.svg", "fringe_underpaint.svg", "front.jpg", "people.svg", "slipped.png",
         "torso.svg", "underpaint.png")]
window = assets / "illustrations/card01"
files += [window / name for name in ("arm_fill.svg", "arms.svg", "background.png",
          "earrings_fill.svg", "earrings.svg", "forelock.svg", "front.jpg", "hair_underpaint.svg",
          "hair.svg", "outfit.svg", "people.svg", "rose.svg", "silhouette.svg", "slipped.png",
          "smile.svg", "window_opening.svg")]
files += [assets / "frames/card01_all_star.svg", assets / "frames/card03_all_star.svg",
          assets / "backs/openpack.jpg"]
for path in files:
    copy(path)
    copy(Path(str(path) + ".import"))
shutil.copyfile(Path(__file__).with_name("card03_preview.gd"), project / "preview.gd")
shutil.copyfile(Path(__file__).with_name("card03_icon.svg"), project / "icon.svg")
write("project.godot", """config_version=5
[application]
config/name="霓虹影院"
config/icon="res://icon.svg"
config/version="0.1.8"
run/main_scene="res://preview.tscn"
boot_splash/show_image=false
boot_splash/bg_color=Color(0,0,0,1)
[display]
window/size/viewport_width=540
window/size/viewport_height=1170
window/handheld/orientation=1
window/size/mode=3
[input_devices]
pointing/emulate_mouse_from_touch=true
[rendering]
renderer/rendering_method="mobile"
renderer/rendering_method.mobile="mobile"
textures/vram_compression/import_etc2_astc=true
environment/defaults/default_clear_color=Color(0,0,0,1)
""")
write("preview.tscn", """[gd_scene format=3]
[ext_resource path="res://preview.gd" type="Script" id="1"]
[node name="Cinema" type="ColorRect"]
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
grow_horizontal = 2
grow_vertical = 2
color = Color(0,0,0,1)
script = ExtResource("1")
""")
preset = (source / "export_presets.cfg").read_text(encoding="utf-8")
preset = next(p for p in re.split(r"(?m)(?=^\[preset\.\d+\]$)", preset) if 'platform="Android"' in p)
preset = re.sub(r"\[preset\.\d+", "[preset.0", preset)
for key, value in {"include_filter": '"THIRD_PARTY_NOTICES.txt"', "exclude_filter": '""',
                   "version/code": str(args.build), "version/name": '"0.1.8"',
                   "package/unique_name": '"local.nba.ccg.card03.preview"', "package/name": '"霓虹影院"',
                   "permissions/internet": "false", "permissions/vibrate": "false"}.items():
    preset = re.sub("(?m)^" + key + "=.*$", key + "=" + value, preset)
write("export_presets.cfg", preset)
run("import", "--import")
run("notices", "--script", Path(__file__).with_name("write_notices.gd").resolve())
run("startup", "--quit-after", "10")
run("export", "--export-release", "NBA CCG Android", task / "unsigned.apk")
print(task / "unsigned.apk")
