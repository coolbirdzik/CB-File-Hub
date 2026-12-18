#!/usr/bin/env bash
# Renders the pictures of PC VR mode's cinema again, after a change to
# bake_cinema.py: cb_file_manager/windows/vr_mode/cinema/*, which are in git, so
# builds do not need this. Needs Blender 5 (BLENDER=<blender.exe>) and a GPU
# with OptiX; takes some minutes. The lounge chair and the materials are from
# Poly Haven, CC0 (public domain: https://polyhaven.com/license).
#
#   BLENDER="/d/.../blender.exe" scripts/vr_cinema/bake_cinema.sh        # bake
#   BLENDER="/d/.../blender.exe" scripts/vr_cinema/bake_cinema.sh still  # test pictures
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd -- "$SCRIPT_DIR/../../cb_file_manager" && pwd)"
WORK_DIR="$APP_DIR/build/tmp/cinema_bake"
MODE="${1:-bake}"
BLENDER="${BLENDER:-blender}"
TEX="https://dl.polyhaven.org/file/ph-assets/Textures/jpg"
MODEL="https://dl.polyhaven.org/file/ph-assets/Models"
CHAIR="mid_century_lounge_chair"

# <saved as> <URL> <SHA-256>
FILES=(
  "velour_velvet_diff.jpg $TEX/2k/velour_velvet/velour_velvet_diff_2k.jpg 7c81a1577f50a023825d8d5e26ec7f8596e47534d8ff601aa0b074980833e875"
  "velour_velvet_nor.jpg $TEX/1k/velour_velvet/velour_velvet_nor_gl_1k.jpg 046c92c48c1cb36656d394addf21dea9582f563479b73f2c0b16f356128e872b"
  "dirty_carpet_diff.jpg $TEX/2k/dirty_carpet/dirty_carpet_diff_2k.jpg 6337d3ef1a11ca8bea2d31b86da15a65f10ae92c7f3345fae62924bae194f6c0"
  "dirty_carpet_nor.jpg $TEX/1k/dirty_carpet/dirty_carpet_nor_gl_1k.jpg ba96f6f098ac64456f4cc310469200ff702596a9070d2553f990da8f7b86d29f"
  "dark_wood_diff.jpg $TEX/2k/dark_wood/dark_wood_diff_2k.jpg ff811f97ab46f1148f2753451fd9d64abf0ab9101e85922ed9f45fc3595a3cf2"
  "dark_wood_nor.jpg $TEX/1k/dark_wood/dark_wood_nor_gl_1k.jpg c42541f1bda0a14b39f120c24407eeba699af8ac85b371c7cef98ffd7d7b13bf"
  "plastered_wall_02_diff.jpg $TEX/2k/plastered_wall_02/plastered_wall_02_diff_2k.jpg caa72056d9157f08912a4c86c844296f93f323f8b30f418895625b052c837d0c"
  "plastered_wall_02_nor.jpg $TEX/1k/plastered_wall_02/plastered_wall_02_nor_gl_1k.jpg 0f1b4ea0c4707ea133f133c020923bddd8610a43a153281dad15d49f39ad9624"
  "chair/chair.blend $MODEL/blend/2k/$CHAIR/${CHAIR}_2k.blend 32caa7632d5d122be9685da2df00336443d8a475df02e9f50e51872c4b8d989d"
  "chair/textures/mid_century_lounge_chair_diff_2k.jpg $MODEL/jpg/2k/$CHAIR/${CHAIR}_diff_2k.jpg 8129cc8c7c7c8db652aad062545a9f776b7ff4c00c4d9ab8387f3ad98315a932"
  "chair/textures/mid_century_lounge_chair_metal_2k.exr $MODEL/exr/2k/$CHAIR/${CHAIR}_metal_2k.exr f74e8b12b57766e1d9f4afb4d30562611019ce2bb249694a2ec6ce86e3ec4786"
  "chair/textures/mid_century_lounge_chair_nor_gl_2k.exr $MODEL/exr/2k/$CHAIR/${CHAIR}_nor_gl_2k.exr 623744f638d3bf826c2b95cde37273bdc3c93db0e2a530abcf596378de022a22"
  "chair/textures/mid_century_lounge_chair_rough_2k.exr $MODEL/exr/2k/$CHAIR/${CHAIR}_rough_2k.exr 6831a5a53442c2933cea850ba48917a3263c8bfbb64821b2c98a2d4c608f41a5"
)
mkdir -p "$WORK_DIR/chair/textures" "$WORK_DIR/out"
for entry in "${FILES[@]}"; do
  read -r name url sha <<<"$entry"
  file="$WORK_DIR/$name"
  [ -s "$file" ] || curl -fsSL --retry 3 -o "$file" "$url"
  echo "$sha  $file" | sha256sum --check --status || {
    rm -f -- "$file"
    echo "[bake_cinema] Checksum mismatch: $url" >&2
    exit 1
  }
done
native() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
"$BLENDER" -b --factory-startup --python-exit-code 1 -P "$(native "$SCRIPT_DIR/bake_cinema.py")" -- \
  "$MODE" "$(native "$WORK_DIR")" "$(native "$WORK_DIR/out")"
if [ "$MODE" = bake ]; then
  cp "$WORK_DIR"/out/cinema_{room,chair}_{lamps,screen}.jpg "$WORK_DIR/out/cinema_chair_depth.png" \
    "$APP_DIR/windows/vr_mode/cinema/"
  echo "[bake_cinema] Ready: $APP_DIR/windows/vr_mode/cinema"
else
  echo "[bake_cinema] Ready: $WORK_DIR/out/still_*.png"
fi
