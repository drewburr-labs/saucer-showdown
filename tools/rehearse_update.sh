#!/usr/bin/env bash
# Rehearses a real self-update: an old build finds a newer one on a local feed,
# downloads it, installs it over itself and restarts as the new build.
#
#   tools/rehearse_update.sh build <godot> <out_dir>
#       Exports debug builds stamped v0.0.1 (old) and v0.0.2 (new) for Linux,
#       Windows and macOS into <out_dir>/<platform>/{old,new}/. Needs the debug
#       templates.
#
#   tools/rehearse_update.sh run <out_dir> <linux|windows|macos> [lock]
#       Installs the old build in a scratch folder and updates it. With "lock"
#       (Windows only) something else holds the old .exe for a while after the
#       game quits, the way antivirus does, so the swap has to wait for it.
#
# Passes when the installed game is the new build and the new build has started
# (it removes the note the old one left of what it installed). On macOS it runs
# in a window, because a headless app restarts another way than players' do, and
# leaves a screenshot of the new build in <out_dir>/run-macos/screen.png.
set -euo pipefail

GAME=saucer-showdown
OLD=v0.0.1
NEW=v0.0.2
LIMIT=180 # seconds the whole update may take
MAC_APP="Saucer Showdown.app"

# Older macOS has only shasum.
command -v sha256sum >/dev/null || sha256sum() { shasum -a 256 "$@"; }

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
		mkdir -p "$out/linux/$which" "$out/windows/$which" "$out/macos/$which"
		"$godot" --headless --path . --export-debug "Linux" "$out/linux/$which/$GAME.x86_64" >/dev/null 2>&1
		"$godot" --headless --path . --export-debug "Windows Desktop" "$out/windows/$which/$GAME.exe" >/dev/null 2>&1
		"$godot" --headless --path . --export-debug "macOS" "$out/macos/$which/$GAME.zip" >/dev/null 2>&1
		test -s "$out/linux/$which/$GAME.x86_64"
		test -s "$out/windows/$which/$GAME.exe"
		test -s "$out/macos/$which/$GAME.zip"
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
	elif [[ $plat == macos ]]; then
		exe="$MAC_APP/Contents/MacOS/Saucer Showdown"
		user_dir="$HOME/Library/Application Support/Godot/app_userdata/Saucer Showdown"
		py=$(command -v python3)
	else
		exe=$GAME.x86_64
		user_dir="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Saucer Showdown"
		py=$(command -v python3 || command -v python)
	fi
	work="$out/run-$plat"
	rm -rf "$work"
	mkdir -p "$work/install" "$work/feed"
	# `marker` is the file that tells the builds apart: on macOS the game's data
	# is beside the executable instead of in it.
	local marker=$exe new_dir="$out/$plat/new" mode=(--headless)
	if [[ $plat == macos ]]; then
		marker="$MAC_APP/Contents/Resources/Saucer Showdown.pck"
		mode=()
		ditto -x -k "$out/macos/old/$GAME.zip" "$work/install"
		new_dir="$work/new"
		ditto -x -k "$out/macos/new/$GAME.zip" "$new_dir"
	else
		cp "$out/$plat/old/$exe" "$work/install/$exe"
	fi
	rm -rf "$user_dir/update"

	# The feed: a "latest release" reply and the new build's zip, over HTTP.
	local zip="$GAME-$NEW-$plat.zip" port=$((20000 + RANDOM % 20000))
	if [[ $plat == macos ]]; then
		cp "$out/macos/new/$GAME.zip" "$work/feed/$zip"
	else
		(cd "$new_dir" && rm -f "$work/feed/$zip" && "$py" -c "import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], 'w', zipfile.ZIP_DEFLATED); z.write(sys.argv[2]); z.close()" "$work/feed/$zip" "$exe")
	fi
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
	new_sha=$(sha256sum "$new_dir/$marker" | cut -d' ' -f1)
	echo "Updating $OLD to $NEW on $plat${lock:+ with the old .exe locked}"
	"$work/install/$exe" ${mode[@]+"${mode[@]}"} -- "--update-feed=http://127.0.0.1:$port/latest.json" --update-auto \
		>"$work/old.log" 2>&1 &

	local start=$SECONDS
	while true; do
		# The game is missing for a moment while it's swapped.
		if [[ $(sha256sum "$work/install/$marker" 2>/dev/null | cut -d' ' -f1) == "$new_sha" ]] \
				&& [[ ! -e "$user_dir/update/pending" ]]; then
			echo "PASSED: the new build replaced the old one and started, in $((SECONDS - start)) s"
			[[ $plat != macos ]] || check_mac_app
			return 0
		fi
		if (( SECONDS - start > LIMIT )); then
			echo "FAILED: no update after $LIMIT s"
			echo "-- installed game is new: $([[ $(sha256sum "$work/install/$marker" | cut -d' ' -f1) == "$new_sha" ]] && echo yes || echo no)"
			echo "-- pending note: $(cat "$user_dir/update/pending" 2>/dev/null || echo none)"
			echo "-- update folder:"; ls -laR "$user_dir/update" 2>/dev/null || echo "   missing"
			echo "-- old build's output:"; cat "$work/old.log"
			echo "-- feed requests:"; cat "$work/http.log"
			return 1
		fi
		sleep 1
	done
}

# The updated app still has a valid signature (Apple chips refuse to run one
# that doesn't), and is still running a while after it started.
check_mac_app() {
	codesign --verify --deep --strict --verbose=2 "$work/install/$MAC_APP"
	sleep 10
	pgrep -f "$work/install/$MAC_APP" >/dev/null || { echo "FAILED: the new build quit"; return 1; }
	screencapture -x "$work/screen.png" || echo "(no screenshot)"
	echo "PASSED: the updated app is signed and running"
}

case "${1:-}" in
	build) build "$2" "$3" ;;
	run) run "$2" "$3" "${4:-}" ;;
	*) sed -n '2,19p' "$0"; exit 2 ;;
esac
