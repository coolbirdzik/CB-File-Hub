#!/usr/bin/env bash
# Real photographs for PC VR mode's surroundings (windows/vr_mode/
# scene_textures.cpp): material textures (colour map 2K, normal map 1K) and,
# for three outdoor scenes, the sky half of an 8K panorama. All from Poly
# Haven, CC0 (public domain, free for commercial use, no credit needed:
# https://polyhaven.com/license). Saved in cb_file_manager/windows/vr_textures;
# the Windows build installs them into data/vr_textures. Without them the
# scenes are drawn in plain colours.
#
#   scripts/fetch_vr_textures.sh          # download if missing
#   scripts/fetch_vr_textures.sh --force  # download again
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
DEST_DIR="$REPO_DIR/cb_file_manager/windows/vr_textures"
TEX_URL="https://dl.polyhaven.org/file/ph-assets/Textures/jpg"
HDRI_URL="https://dl.polyhaven.org/file/ph-assets/HDRIs/extra/Tonemapped%20JPG"

# <saved as> <URL under TEX_URL or HDRI_URL> <SHA-256 of the download>
TEXTURES=(
  "moon_01_diff.jpg 2k/moon_01/moon_01_diff_2k.jpg 9527d2c2abba5751c84df872514227e49f64e5041b7ee48178e5cb5da0a6b374"
  "moon_01_nor.jpg 1k/moon_01/moon_01_nor_gl_1k.jpg cd0f110d7a5079fa2ae3739f91cad85480b5314fd2b414998a08f1f444c6a110"
  "weathered_planks_diff.jpg 2k/weathered_planks/weathered_planks_diff_2k.jpg e763f1257acdfdbb31764c9ec9d480fd4efa5cc008f8b63d73a916d53d938942"
  "weathered_planks_nor.jpg 1k/weathered_planks/weathered_planks_nor_gl_1k.jpg 381d298f3194ec4961b04b4912b9b6efea4b2ff7b914dac57e24c8b6b0be6a25"
  "oak_wood_planks_diff.jpg 2k/oak_wood_planks/oak_wood_planks_diff_2k.jpg ec3d2deb1fe21150ede5f987b48c691b3c7dbffe4183850a9b8717e904917a46"
  "oak_wood_planks_nor.jpg 1k/oak_wood_planks/oak_wood_planks_nor_gl_1k.jpg b4272cb2818f8f33f2620a2dc093c962f34920e9d485a4e132eb6d69de1ba950"
  "plastered_wall_02_diff.jpg 2k/plastered_wall_02/plastered_wall_02_diff_2k.jpg caa72056d9157f08912a4c86c844296f93f323f8b30f418895625b052c837d0c"
  "plastered_wall_02_nor.jpg 1k/plastered_wall_02/plastered_wall_02_nor_gl_1k.jpg 0f1b4ea0c4707ea133f133c020923bddd8610a43a153281dad15d49f39ad9624"
  "brick_wall_02_diff.jpg 2k/brick_wall_02/brick_wall_02_diff_2k.jpg 58c268fc076af4f8a6f645db037141ae12b6a8e045320ad4526e02e9840753ac"
  "brick_wall_02_nor.jpg 1k/brick_wall_02/brick_wall_02_nor_gl_1k.jpg ee1d7b11786a6c26245c02d6041aef0cda03431fc06a7509111575ce12bf422c"
  "fabric_pattern_05_diff.jpg 2k/fabric_pattern_05/fabric_pattern_05_col_01_2k.jpg 090e3b8a097153c66539616ff7e4eaabcbbd39104b7ad98d6e0ed436843aa23f"
  "fabric_pattern_05_nor.jpg 1k/fabric_pattern_05/fabric_pattern_05_nor_gl_1k.jpg caa5a948c768c7173b1d8647aa2618d39b4ec5ba4575820e02fb500dac54596d"
  "snow_02_diff.jpg 2k/snow_02/snow_02_diff_2k.jpg d185c2853c7e674161789db4eed1c5708d85e4f6e3dcb5698209568adf02aa98"
  "snow_02_nor.jpg 1k/snow_02/snow_02_nor_gl_1k.jpg 9495ec680616b8340e2cbecbd151bff84c690cfad4209e90cc98d2d0ba81f810"
  "large_grey_tiles_diff.jpg 2k/large_grey_tiles/large_grey_tiles_diff_2k.jpg 6ee421e93ecf3d68d4788356a9eba76e0aabab620a7055ef57af34da7898850f"
  "large_grey_tiles_nor.jpg 1k/large_grey_tiles/large_grey_tiles_nor_gl_1k.jpg 9185560cc045b0c90434c1bfe64922759a5bebfdad18a1b6af860ed0e332cfc8"
  "sand_01_diff.jpg 2k/sand_01/sand_01_diff_2k.jpg f311767ab68e132cb9de4160493a71ff17ec765c699d411facd5154d9a9a9c18"
  "sand_01_nor.jpg 1k/sand_01/sand_01_nor_gl_1k.jpg 73984aecdc35b1ffbc322d64b7f8d8165b06970d11f37dd47010609fcb532704"
  "damp_beach_sand_diff.jpg 2k/damp_beach_sand/damp_beach_sand_diff_2k.jpg d87190deb69254dea4722cb5a017b98f3e022185a9d67ddb53d1576e5416ddf8"
  "damp_beach_sand_nor.jpg 1k/damp_beach_sand/damp_beach_sand_nor_gl_1k.jpg 91e167ebe090703dc05861c296fa897e9e3ddb53227f108e29cc46688bf248b2"
  "marble_01_diff.jpg 2k/marble_01/marble_01_diff_2k.jpg d403786171716f86718bdd67eba923d4fb6125c0636bacef0e6a21dd5d623a48"
  "marble_01_nor.jpg 1k/marble_01/marble_01_nor_gl_1k.jpg 77c2a9b549a6a408659f8197be91945aeb0abc33e697f1dd2ce24ee8dc7c2bc0"
)
# <saved as> <Poly Haven HDRI> <SHA-256 of its tonemapped 8K JPG>; the sky half is kept.
SKIES=(
  "sky_sunset.jpg lakeside_sunrise 0a905df7708990bdbe20001bc527081aea3e45903ed13d36f9504956f480adfb"
  "sky_city.jpg shanghai_bund 8976e91394c6594b76f0cac3f7e0b667ff50dd6b035b5b9ada7e1da84478f589"
  "sky_beach.jpg spiaggia_di_mondello 7d85e18403fb88265dbeb4de6e2c139066d712323cc71662c3758e0cdcc77691"
)
STAMP="$(printf '%s\n' "${TEXTURES[@]}" "${SKIES[@]}" | sha256sum | cut -d' ' -f1)"

all_present() {
  [ -f "$DEST_DIR/.version" ] && [ "$(cat "$DEST_DIR/.version")" = "$STAMP" ] || return 1
  for entry in "${TEXTURES[@]}" "${SKIES[@]}"; do
    read -r name _ _ <<<"$entry"
    [ -s "$DEST_DIR/$name" ] || return 1
  done
}
if [ "${1:-}" != "--force" ] && all_present; then
  echo "[fetch_vr_textures] Textures already present."
  exit 0
fi

fetch() {  # <url> <file> <sha256>
  curl -fsSL --retry 3 -o "$2" "$1"
  echo "$3  $2" | sha256sum --check --status || {
    echo "[fetch_vr_textures] Checksum mismatch: $1" >&2
    exit 1
  }
}

mkdir -p "$DEST_DIR"
# No longer used, from an earlier version: the build would install them.
rm -f -- "$DEST_DIR"/{velour_velvet,dirty_carpet,dark_wood}_{diff,nor}.jpg
WORK_DIR="$(mktemp -d)"
trap 'rm -rf -- "$WORK_DIR"' EXIT
{
  echo "VR mode surroundings: textures and sky photos from Poly Haven"
  echo "(https://polyhaven.com), licensed CC0 1.0 (https://polyhaven.com/license)."
  echo "sky_*.jpg: the top half of the named 8K tonemapped panorama."
  echo
} > "$WORK_DIR/SOURCE.txt"
for entry in "${TEXTURES[@]}"; do
  read -r name path sha <<<"$entry"
  echo "[fetch_vr_textures] $name"
  fetch "$TEX_URL/$path" "$WORK_DIR/$name" "$sha"
  mv -f "$WORK_DIR/$name" "$DEST_DIR/$name"
  echo "$name: https://polyhaven.com/a/$(cut -d/ -f2 <<<"$path")" >> "$WORK_DIR/SOURCE.txt"
done
for entry in "${SKIES[@]}"; do
  read -r name asset sha <<<"$entry"
  echo "[fetch_vr_textures] $name <- $asset"
  fetch "$HDRI_URL/$asset.jpg" "$WORK_DIR/$asset.jpg" "$sha"
  powershell.exe -NoProfile -ExecutionPolicy Bypass \
    -File "$(cygpath -w "$SCRIPT_DIR/vr_sky_from_panorama.ps1")" \
    -Source "$(cygpath -w "$WORK_DIR/$asset.jpg")" \
    -Target "$(cygpath -w "$WORK_DIR/$name")"
  mv -f "$WORK_DIR/$name" "$DEST_DIR/$name"
  echo "$name: https://polyhaven.com/a/$asset" >> "$WORK_DIR/SOURCE.txt"
done
mv -f "$WORK_DIR/SOURCE.txt" "$DEST_DIR/SOURCE.txt"
echo "$STAMP" > "$DEST_DIR/.version"
echo "[fetch_vr_textures] Ready: $DEST_DIR"
