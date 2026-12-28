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
