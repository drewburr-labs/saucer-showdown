#!/usr/bin/env bash
# Fetches GodotSteam (https://codeberg.org/godotsteam/godotsteam), the plugin
# scripts/steam/steam.gd talks to Steam through, into addons/godotsteam/.
#
# Git ignores that folder, and only the Steam builds need it. Remove it again
# before exporting a normal build, or Steam's libraries go into that too.
#
#   tools/fetch_godotsteam.sh             fetch it
#   tools/fetch_godotsteam.sh --remove    take it out again
#
# Codeberg is sometimes slow or down, so the zip is kept in
# ${GODOTSTEAM_CACHE:-~/.cache/godotsteam} and only fetched once.
set -euo pipefail

VERSION=4.24
SHA256=d4358888959a03f4df0c71aafbcdca8f34b8cb9d4522aa5c8454f0e9e3debbf7
FILE="godotsteam-$VERSION-gdextension-plugin-4.4.zip"
URL="https://codeberg.org/godotsteam/godotsteam/releases/download/v$VERSION-gde/$FILE"

cd "$(dirname "$0")/.."
if [ "${1:-}" = --remove ]; then
	rm -rf addons/godotsteam
	# Godot's list of plugins to load; it's written again on the next import.
	rm -f .godot/extension_list.cfg
	echo "addons/godotsteam/ is gone"
	exit
fi

cache="${GODOTSTEAM_CACHE:-$HOME/.cache/godotsteam}"
zip="$cache/$FILE"
good() { [ -f "$zip" ] && echo "$SHA256  $zip" | sha256sum -c --status; }
if ! good; then
	mkdir -p "$cache"
	# HTTP/2 downloads from Codeberg tend to be cut off partway.
	curl -fsSL --http1.1 --retry 10 --retry-all-errors --retry-max-time 600 --connect-timeout 15 -o "$zip" "$URL"
	good || { echo "$FILE isn't the file we expect (wrong SHA-256)" >&2; rm -f "$zip"; exit 1; }
fi

rm -rf addons/godotsteam
# Only the platforms the game is made for.
unzip -q "$zip" 'addons/godotsteam/godotsteam.gdextension' 'addons/godotsteam/license.md' \
	'addons/godotsteam/linux64/*' 'addons/godotsteam/win64/*' 'addons/godotsteam/osx/*'
echo "addons/godotsteam/ is now GodotSteam $VERSION"
