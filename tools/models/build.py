"""Builds every model into game/assets/models.

blender --background --python tools/models/build.py            all models
blender --background --python tools/models/build.py -- shield  only models whose name contains "shield"
"""
import json
import struct
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "game" / "assets" / "models"
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))

import casters, foes, props, rig  # noqa: E402
from kit import Kit, palette_material  # noqa: E402

BOSSES = {"foe_warden", "foe_bell_king", "foe_furnace"}
MAX_BYTES = 1_650_000


# No LODs: they would eat the silhouettes at this pixel size. Keeps the palette inside the
# scene; by default Godot writes two PNG files next to every model.
IMPORT = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[params]

meshes/generate_lods=false
meshes/ensure_tangents=false
gltf/embedded_image_handling=3
"""


def finish(path):
    """Plain nearest filtering (Blender always asks for mipmaps), and Godot import settings."""
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    for sampler in doc["samplers"]:
        sampler["minFilter"] = sampler["magFilter"] = 9728
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    rest = data[20 + size:]
    path.write_bytes(struct.pack("<4sIIII", b"glTF", 2, 20 + len(text) + len(rest), len(text), 0x4E4F534A) + text + rest)
    settings = path.with_name(path.name + ".import")
    if not settings.exists() or "generate_lods=false" not in settings.read_text():
        settings.write_text(IMPORT)


def models():
    for prefix, module in (("caster_", casters), ("foe_", foes), ("prop_", props)):
        for name, make in module.MODELS.items():
            yield prefix + name, make


def budget(name):
    if name in BOSSES:
        return 1500
    return {"caster": 900, "foe": 600, "prop": 400}[name.split("_")[0]]


def build(name, make):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = Kit()
    make(kit)
    obj = kit.mesh_object(name, palette_material())
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    low = min(v.co.z for v in obj.data.vertices)
    size = obj.dimensions
    skinned = name.startswith("caster_")
    if skinned:
        skeleton = rig.make_skeleton()
        rig.attach(obj, skeleton, kit.bones)
        rig.add_clips(skeleton)
    path = OUT / f"{name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", export_yup=True, export_apply=not skinned,
        export_animations=skinned, export_animation_mode="ACTIONS", export_force_sampling=True,
        export_optimize_animation_size=True, export_anim_slide_to_zero=True, export_skins=skinned,
        export_def_bones=False, export_morph=False, export_all_influences=False,
        export_image_format="AUTO", export_tangents=False)
    finish(path)
    line = f"{name:22} {tris:5} tris  {path.stat().st_size / 1024:6.1f} KB  {size.x:.2f} x {size.y:.2f} x {size.z:.2f}  low {low:+.2f}"
    problems = []
    if tris >= budget(name):
        problems.append(f"over {budget(name)} triangles")
    if abs(low) > 0.04:
        problems.append("does not stand on the ground")
    if not name.startswith("foe_") and "RED" in {c.rstrip("+-") for c in kit.colors}:
        problems.append("uses the danger colour")
    return line, problems


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    report, failed = [], False
    for name, make in models():
        if wanted and not any(w in name for w in wanted):
            continue
        line, problems = build(name, make)
        failed |= bool(problems)
        report.append("MODEL " + line + "".join("  !! " + p for p in problems))
    total = sum(p.stat().st_size for p in OUT.glob("*.glb"))
    failed |= total > MAX_BYTES
    print("\n".join(report))
    print(f"MODEL total {total / 1024:.0f} KB of {MAX_BYTES // 1024} KB")
    sys.stdout.flush()
    sys.exit(1 if failed else 0)


try:
    main()
except Exception:
    import traceback
    traceback.print_exc()
    sys.exit(1)
