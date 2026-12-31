#!/usr/bin/env bash
# Draws every sprite in assets/art from the shapes in this folder. Needs g++ and
# ffmpeg; takes a few minutes and every core.
#   tools/art/render.sh [greys|beasts|props]...    all of them by default
set -euo pipefail
cd "$(dirname "$0")"
out="$(cd ../../assets/art && pwd)"
bin="$(mktemp -d)"
trap 'rm -rf "$bin"' EXIT
for part in "${@:-greys beasts props}"; do
	for p in $part; do
		g++ -std=c++17 -O3 -march=native -ffast-math -fopenmp "$p.cpp" -o "$bin/$p"
		"$bin/$p" "$out"
	done
done
# The phones' page shows a still of each player.
phone="$out/../phone"
for t in 0 1; do
	ffmpeg -loglevel error -y -i "$out/saucer_$t.png" -vf scale=288:-1 "$phone/saucer$t.png"
	ffmpeg -loglevel error -y -i "$out/raygun_$t.png" "$phone/raygun$t.png"
	for k in 0 1 2; do
		ffmpeg -loglevel error -y -i "$out/grey${k}_big_$t$([ "$t" = 1 ] && echo _flip).png" -vf "crop=368:432:0:0,scale=184:-1$([ "$t" = 1 ] && echo ,hflip)" "$phone/grey$k$t.png"
	done
done
