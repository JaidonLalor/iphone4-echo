#!/bin/sh
# Draws the home screen icon, both sizes, from icon.html with headless Chrome and ImageMagick.
# usage: tools/make_icon.sh   (from the app folder)
set -e
cd "$(dirname "$0")"
chrome=$(command -v google-chrome-stable || command -v chromium || command -v google-chrome)
# The Rose grid, 3 across and 4 down: pink, mauve, peach, raspberry, coral.
printf 'P6 3 4 255\n' > rose.ppm
for c in 240,108,124 196,112,168 252,150,112  214,92,124 246,104,64 240,108,124  252,150,112 214,92,124 196,112,168  246,104,64 240,108,124 214,92,124; do
    printf "\\$(printf %03o ${c%%,*})\\$(printf %03o $(echo $c | cut -d, -f2))\\$(printf %03o ${c##*,})" >> rose.ppm
done
magick rose.ppm rose.png
for scale in 1 2; do
    "$chrome" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 --force-device-scale-factor=$scale \
        --window-size=200,200 --screenshot=shot.png "file://$PWD/icon.html" 2>/dev/null
    name=Icon.png; [ $scale = 2 ] && name=Icon@2x.png
    magick shot.png -crop $((59 * scale))x$((60 * scale))+0+0 +repage ../resources/$name
done
rm -f rose.ppm rose.png shot.png
