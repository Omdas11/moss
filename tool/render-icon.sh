#!/bin/sh
set -eu
rsvg-convert tool/icon.svg -o /tmp/mark.png
convert /tmp/mark.png -background '#0A352A' -alpha remove -alpha off -resize 1024x1024 assets/logo.png
convert /tmp/mark.png -resize 800x800 -background none -gravity center -extent 1024x1024 assets/logo_foreground.png
for d in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192;do n=${d#*:}; r=android/app/src/main/res; convert assets/logo.png -resize $n "$r/mipmap-${d%:*}/ic_launcher.png"; convert assets/logo_foreground.png -resize $((n*9/4)) "$r/drawable-${d%:*}/ic_launcher_foreground.png";done
