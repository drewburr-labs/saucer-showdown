#!/usr/bin/env bash
# Draws every sprite in assets/art from the shapes in this folder. Needs ffmpeg and
# either ROCm's hipcc and an AMD GPU (seconds), or g++ (minutes, and every core).
#   tools/art/render.sh [--cpu] [greys|beasts|props]...    all of them by default
# To see one sheet while working on it, without touching assets/art:
#   tools/art/render.sh [--cpu] --preview out.png grey1_0 [frame]...    all its frames by default
# Sheets are named as in assets/art, and frames count from 0, across then down.
# --cpu does without the GPU. ART_TIMES=1 prints how long the drawing takes, without the compiling.
set -euo pipefail
cpu=
preview=
while [[ "${1:-}" == --* ]]; do
	case "$1" in
		--cpu) cpu=1 ;;
		--preview) preview="$(realpath -m -- "${2:?--preview needs a file to write}")"; shift ;;
		*) echo "render.sh: what's $1?" >&2; exit 2 ;;
	esac
	shift
done
cd "$(dirname "$0")"
out="$(cd ../../assets/art && pwd)"
bin="$(mktemp -d)"
trap 'rm -rf "$bin"' EXIT

# The first GPU ROCm can use, if there is one.
gpu=
if [ -z "$cpu" ] && command -v hipcc >/dev/null; then
	gpu="$({ "$(hipconfig --hipclangpath)/amdgpu-arch" 2>/dev/null || true; } | grep -m1 '^gfx' || true)"
fi
[ -n "$gpu" ] || [ -n "$cpu" ] || echo "render.sh: no GPU to use, so this is on the CPU" >&2

# build <part> [flag]...
build() {
	local part="$1"
	shift
	if [ -n "$gpu" ]; then
		# Precise sines, or scattered stones and boards land elsewhere. -O1 draws as fast as -O3 and builds sooner.
		hipcc --offload-arch="$gpu" -parallel-jobs=4 -std=c++17 -O1 -ffast-math -fno-gpu-approx-transcendentals -Wno-unused-result "$@" "$part.cpp" -o "$bin/$part"
	else
		g++ -std=c++17 -O3 -march=native -ffast-math -fopenmp "$@" "$part.cpp" -o "$bin/$part"
	fi
}

if [ -n "$preview" ]; then
	name="${1:?--preview needs a sheet to draw, such as grey1_0}"
	case "$name" in
		neutral|grey*|warrior*|armour*) part=greys ;;
		cow*|icon*|bull*|saucer*|wreck*|raygun*|pod*) part=beasts ;;
		*) part=props ;;
	esac
	mkdir -p "$(dirname "$preview")"
	build "$part" "-DONLY=\"$name\""
	"$bin/$part" "$preview" "$@"
	exit
fi

parts=("$@")
[ $# -gt 0 ] || parts=(greys beasts props)
for p in "${parts[@]}"; do build "$p" & done
for p in "${parts[@]}"; do wait -n; done
for p in "${parts[@]}"; do "$bin/$p" "$out"; done

# The phones' page shows a still of each player.
phone="$out/../phone"
for t in 0 1; do
	ffmpeg -loglevel error -y -i "$out/saucer_$t.png" -vf scale=288:-1 "$phone/saucer$t.png"
	ffmpeg -loglevel error -y -i "$out/raygun_$t.png" "$phone/raygun$t.png"
	for k in 0 1 2; do
		ffmpeg -loglevel error -y -i "$out/grey${k}_big_$t$([ "$t" = 1 ] && echo _flip).png" -vf "crop=368:432:0:0,scale=184:-1$([ "$t" = 1 ] && echo ,hflip)" "$phone/grey$k$t.png"
	done
done
