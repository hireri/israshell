#!/bin/sh
set -e
cd "$(dirname "$0")/../shaders"
QSB=${QSB:-$(command -v qsb || echo /usr/lib/qt6/bin/qsb)}
for f in *.frag *.vert; do
    "$QSB" --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$f.qsb" "$f"
done
