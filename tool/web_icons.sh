#!/bin/sh
# Leitet die Web-Icons aus dem App-Icon ab (braucht ImageMagick).
# Aufruf im Wurzelverzeichnis: sh tool/web_icons.sh
set -e
q=assets/icon/icon.png
grund=$(convert "$q" -format '%[pixel:p{0,0}]' info:)
mkdir -p web/icons
for n in 192 512; do
  convert "$q" -resize ${n}x${n} -strip web/icons/icon-$n.png
  # Motiv in die sichere Zone (innere 80 %) rücken, Grundfarbe bis zum Rand.
  convert "$q" -resize 82% -background "$grund" -gravity center -extent 1024x1024 \
    -resize ${n}x${n} -strip web/icons/icon-maskable-$n.png
done
convert "$q" -resize 180x180 -strip web/icons/apple-touch-icon.png
convert "$q" -resize 48x48 -strip web/favicon.png
