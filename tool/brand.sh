#!/usr/bin/env bash
# Regenerates assets/brand/*.png from scratch with ImageMagick.
#
# The mark: a ring centred at (54,54) on a 108x108 grid, radius 20.5 to the
# stroke centreline, stroke width 7, plus a filled dot of radius 5.5 at the
# centre. Paper #F7F6F2 background, ink #141414 mark (see
# android/app/src/main/res/drawable/ic_launcher_foreground.xml for the
# canonical geometry).
#
# Requires: ImageMagick's `convert`.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=assets/brand
PAPER="#F7F6F2"
INK="#141414"

mkdir -p "$OUT"

ring() {
  # ring <size> <background> <output>  -- draws the mark on a square canvas.
  local size=$1 bg=$2 out=$3
  local cx r sw dotr
  read -r cx r sw dotr <<<"$(python3 -c "
s=$size/108
print(54*s, 20.5*s, 7*s, 5.5*s)
")"
  convert -size "${size}x${size}" "xc:$bg" \
    -fill none -stroke "$INK" -strokewidth "$sw" \
    -draw "circle $cx,$cx $cx,$(python3 -c "print($cx-$r)")" \
    -fill "$INK" -stroke none \
    -draw "circle $cx,$cx $cx,$(python3 -c "print($cx-$dotr)")" \
    "$out"
}

# --- icon.png: flat 1024px master for flutter_launcher_icons (full bleed). ---
ring 1024 "$PAPER" "$OUT/icon.png"
convert "$OUT/icon.png" -strip -colors 8 -depth 8 "$OUT/icon.png"

# --- splash.png: transparent ring sized for the Android 12 192dp circle. ---
ring 576 none "$OUT/splash.png"

echo "Wrote $OUT/icon.png $OUT/splash.png"
du -ch "$OUT"/*.png | tail -1
