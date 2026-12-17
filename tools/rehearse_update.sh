#!/usr/bin/env bash
# Rehearses a real self-update: an old build finds a newer one on a local feed,
# downloads it, installs it over itself and restarts as the new build.
#
#   tools/rehearse_update.sh build <godot> <out_dir>
#       Exports debug builds stamped v0.0.1 (old) and v0.0.2 (new) for Linux and
#       Windows into <out_dir>/<platform>/{old,new}/. Needs the debug templates.
#
#   tools/rehearse_update.sh run <out_dir> <linux|windows> [lock]
#       Installs the old build in a scratch folder and updates it. With "lock"
#       (Windows only) something else holds the old .exe for a while after the
#       game quits, the way antivirus does, so the swap has to wait for it.
#
# Passes when the installed executable is the new build and the new build has
# started (it removes the note the old one left of what it installed).
set -euo pipefail

GAME=saucer-showdown
OLD=v0.0.1
NEW=v0.0.2
LIMIT=180 # seconds the whole update may take

build() {
	local godot=$1 out=$2
	cd "$(dirname "$0")/.."
	mkdir -p "$out"
	BAK=$(cd "$out" && pwd)/project.godot.bak
	cp project.godot "$BAK"
	trap 'cp "$BAK" project.godot && rm -f "$BAK"' EXIT
	for ver in "$OLD" "$NEW"; do
		local which=old
		[[ $ver == "$NEW" ]] && which=new
		sed -i -E "s|^config/version=.*|config/version=\"$ver\"|" project.godot
		mkdir -p "$out/linux/$which" "$out/windows/$which"
		"$godot" --headless --path . --export-debug "Linux" "$out/linux/$which/$GAME.x86_64" >/dev/null 2>&1
		"$godot" --headless --path . --export-debug "Windows Desktop" "$out/windows/$which/$GAME.exe" >/dev/null 2>&1
		test -s "$out/linux/$which/$GAME.x86_64"
		test -s "$out/windows/$which/$GAME.exe"
		chmod +x "$out/linux/$which/$GAME.x86_64"
	done
	echo "Built $OLD and $NEW into $out"
}

run() {
	# Not local: the exit trap needs them.
	local out lock user_dir py
	out=$(cd "$1" && pwd)
	plat=$2
	lock=${3:-}
	if [[ $plat == windows ]]; then
		exe=$GAME.exe
		user_dir="$APPDATA/Godot/app_userdata/Saucer Showdown"
		py=$(command -v python || command -v python3)
	else
		exe=$GAME.x86_64
		user_dir="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Saucer Showdown"
		py=$(command -v python3 || command -v python)
	fi
	work="$out/run-$plat"
	rm -rf "$work"
	mkdir -p "$work/install" "$work/feed"
	cp "$out/$plat/old/$exe" "$work/install/$exe"
	rm -rf "$user_dir/update"

	# The feed: a "latest release" reply and the new build's zip, over HTTP.
	local zip="$GAME-$NEW-$plat.zip" port=$((20000 + RANDOM % 20000))
	(cd "$out/$plat/new" && rm -f "$work/feed/$zip" && "$py" -c "import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], 'w', zipfile.ZIP_DEFLATED); z.write(sys.argv[2]); z.close()" "$work/feed/$zip" "$exe")
	local size sha
	size=$(wc -c < "$work/feed/$zip" | tr -d ' ')
	sha=$(sha256sum "$work/feed/$zip" | cut -d' ' -f1)
	cat > "$work/feed/latest.json" <<-EOF
	{"tag_name": "$NEW", "assets": [{"name": "$zip", "size": $size, "digest": "sha256:$sha",
	  "browser_download_url": "http://127.0.0.1:$port/$zip"}]}
	EOF
	"$py" -m http.server "$port" --bind 127.0.0.1 --directory "$work/feed" >"$work/http.log" 2>&1 &
	server=$!

	cleanup() {
		if [[ $plat == windows ]]; then
			taskkill //F //IM "$exe" >/dev/null 2>&1 || true
		else
			pkill -f "$work/install/$exe" 2>/dev/null || true
		fi
		kill "$server" 2>/dev/null || true
	}
	trap cleanup EXIT
	sleep 1

	if [[ $lock == lock ]]; then
		[[ $plat == windows ]] || { echo "lock is only for Windows"; exit 2; }
		# Hold the old .exe open, denying writes, until 10 s after the game quits.
		local winexe
		winexe=$(cygpath -w "$work/install/$exe")
		powershell -NoProfile -Command "
			\$f = [IO.File]::Open('$winexe', 'Open', 'Read', 'Read')
			while (-not (Get-Process '$GAME' -ErrorAction SilentlyContinue)) { Start-Sleep -Milliseconds 200 }
			while (Get-Process '$GAME' -ErrorAction SilentlyContinue) { Start-Sleep -Milliseconds 200 }
			Start-Sleep -Seconds 10
			\$f.Close()
			Write-Host 'Lock released'" &
		sleep 2
	fi

	local new_sha
	new_sha=$(sha256sum "$out/$plat/new/$exe" | cut -d' ' -f1)
	echo "Updating $OLD to $NEW on $plat${lock:+ with the old .exe locked}"
	"$work/install/$exe" --headless -- "--update-feed=http://127.0.0.1:$port/latest.json" --update-auto \
		>"$work/old.log" 2>&1 &

	local start=$SECONDS
	while true; do
		if [[ $(sha256sum "$work/install/$exe" | cut -d' ' -f1) == "$new_sha" ]] \
				&& [[ ! -e "$user_dir/update/pending" ]]; then
			echo "PASSED: the new build replaced the old one and started, in $((SECONDS - start)) s"
			return 0
		fi
		if (( SECONDS - start > LIMIT )); then
			echo "FAILED: no update after $LIMIT s"
			echo "-- installed exe is new: $([[ $(sha256sum "$work/install/$exe" | cut -d' ' -f1) == "$new_sha" ]] && echo yes || echo no)"
			echo "-- pending note: $(cat "$user_dir/update/pending" 2>/dev/null || echo none)"
			echo "-- update folder:"; ls -laR "$user_dir/update" 2>/dev/null || echo "   missing"
			echo "-- old build's output:"; cat "$work/old.log"
			echo "-- feed requests:"; cat "$work/http.log"
			return 1
		fi
		sleep 1
	done
}

case "${1:-}" in
	build) build "$2" "$3" ;;
	run) run "$2" "$3" "${4:-}" ;;
	*) sed -n '2,15p' "$0"; exit 2 ;;
esac
