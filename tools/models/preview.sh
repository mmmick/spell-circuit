#!/bin/sh
# Imports the models in a private Godot project, checks them and renders contact sheets.
# usage: preview.sh <scratch folder> [sheet ...]
set -e
here=$(cd "$(dirname "$0")" && pwd -W 2>/dev/null || pwd)
scratch=$1
shift
mkdir -p "$scratch/assets/models" "$here/preview"
cp "$here"/../../game/assets/models/*.glb "$scratch/assets/models/"
cp "$here"/../../game/assets/models/*.import "$scratch/assets/models/" 2>/dev/null || true
cp "$here/preview.gd" "$scratch/"
cat > "$scratch/project.godot" <<'P'
config_version=5
[application]
config/name="Model preview"
[rendering]
renderer/rendering_method="gl_compatibility"
P
godot --headless --path "$scratch" --import
godot --path "$scratch" --position 4000,4000 --resolution 64x64 --script preview.gd -- "$here/preview" "$@"
