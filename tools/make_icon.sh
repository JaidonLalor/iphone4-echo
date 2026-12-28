#!/bin/sh
# Draws the home screen icon, both sizes, from icon.html with headless Chrome and ImageMagick.
# usage: tools/make_icon.sh   (from the app folder)
set -e
cd "$(dirname "$0")"
chrome=$(command -v google-chrome-stable || command -v chromium || command -v google-chrome)
for scale in 1 2; do
    "$chrome" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 --force-device-scale-factor=$scale \
        --window-size=200,200 --screenshot=shot.png "file://$PWD/icon.html" 2>/dev/null
    name=Icon.png; [ $scale = 2 ] && name=Icon@2x.png
    magick shot.png -crop $((59 * scale))x$((60 * scale))+0+0 +repage ../resources/$name
done
rm -f shot.png
