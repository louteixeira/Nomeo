#!/usr/bin/env bash
# Regenerates assets/brand/*.png from scratch with ImageMagick.
#
# The mark: a ring centred at (54,54) on a 108x108 grid, radius 20.5 to the
# stroke centreline, stroke width 7, plus a filled dot of radius 5.5 at the
# centre. Paper #F7F6F2 background, ink #141414 mark (see
# android/app/src/main/res/drawable/ic_launcher_foreground.xml for the
# canonical geometry).
#
# Requires: ImageMagick's `convert`, and the Atkinson Hyperlegible Next font
# registered with fontconfig (e.g. copied into ~/.fonts and `fc-cache -f`),
# so ImageMagick can address it as "Atkinson-Hyperlegible-Next-Bold".
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=assets/brand
PAPER="#F7F6F2"
INK="#141414"
YELLOW="#FFD84D"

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

# --- branding.png: "nomeo" wordmark, o's drawn as focus rings in yellow. ---
# Plain ink letters n m e; the two o's are rings + centre dot, yellow,
# matching the proportions of lib/ui/theme.dart's Wordmark: ring diameter
# 0.62x the font size, stroke 0.09x, dot 0.14x. The pixel boxes below were
# measured once from `label:"nomeo"` at pointsize 200 with
# Atkinson-Hyperlegible-Next-Bold (608x262 canvas); re-measure with
# `convert word.png -alpha extract -threshold 50% -define
# connected-components:verbose=true -connected-components 4 cc.png` if the
# font or point size changes.
FONT="Atkinson-Hyperlegible-Next-Bold"
PT=200
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

convert -background none -fill "$INK" -font "$FONT" -pointsize $PT label:"nomeo" "$TMP/word.png"

# Punch out the two 'o' glyphs (measured bounding boxes), leaving plain n m e.
convert "$TMP/word.png" -channel A -fx \
  "(i>=110&&i<=219&&j>=89&&j<=206)?0:(i>=497&&i<=606&&j>=89&&j<=206)?0:a" +channel \
  "$TMP/letters.png"

# Draw yellow focus rings in their place (centroids measured at 164.3,147
# and 551.3,147; centreline radius 42.6, stroke 13.79, dot radius 10.7).
convert "$TMP/letters.png" \
  -fill none -stroke "$YELLOW" -strokewidth 13.79 \
  -draw "circle 164.3,147 164.3,104.4" \
  -draw "circle 551.3,147 551.3,104.4" \
  -fill "$YELLOW" -stroke none \
  -draw "circle 164.3,147 164.3,136.3" \
  -draw "circle 551.3,147 551.3,136.3" \
  "$TMP/full.png"

convert "$TMP/full.png" -trim +repage -bordercolor none -border 20 \
  -resize 400x -strip -colors 16 "$OUT/branding.png"

echo "Wrote $OUT/icon.png $OUT/splash.png $OUT/branding.png"
du -ch "$OUT"/*.png | tail -1
