#!/usr/bin/env bash
# Runs test scripts all at once and fails if any of them failed. Each test's
# output is held back and printed whole when it finishes, so logs don't mix.
# The tests share no state (each has its own scratch file, the network tests
# take free ports at random), but the project must be imported first and the
# relay server fetched (tools/update_relay.sh --server), or two tests would
# fetch it at the same time.
#
#   tools/run_tests.sh <godot> sim net menus     runs tests/test_sim.gd, ...
set -uo pipefail

godot="$1"
shift
logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT

pids=() # in the order of the names: macOS's bash 3.2 has no associative arrays
for name in "$@"; do
	"$godot" --headless --path . --script "tests/test_$name.gd" >"$logs/$name.log" 2>&1 &
	pids+=($!)
done

failed=()
i=0
for name in "$@"; do
	pid=${pids[$i]}
	i=$((i + 1))
	if wait "$pid"; then
		echo "::group::test_$name passed"
		cat "$logs/$name.log"
		echo "::endgroup::"
	else
		failed+=("$name")
		echo "::error::test_$name failed"
		cat "$logs/$name.log"
	fi
done

if ((${#failed[@]})); then
	echo "Failed: ${failed[*]}"
	exit 1
fi
echo "All passed: $*"
