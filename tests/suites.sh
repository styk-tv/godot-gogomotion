#!/bin/bash
# Runs all tests on a zip of the addon, in a project that holds nothing else, so that they see what others will get.
#
#     tests/suites.sh gogomotion.zip                                      # without a window
#     tests/suites.sh gogomotion.zip gl_compatibility forward_plus mobile # and what these renderers draw; opens windows
#
# GODOT says where Godot is.
set -uo pipefail
zip=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); shift
here=$(cd "$(dirname "$0")" && pwd)
godot=${GODOT:-godot}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

project() { # $1: its folder, $2: the renderer
	mkdir -p "$work/$1" && unzip -q "$zip" -d "$work/$1" && cp -R "$here" "$work/$1/tests" || exit 1
	printf 'config_version=5\n[application]\nconfig/name="suites %s"\n[physics]\ncommon/physics_interpolation=true\n[rendering]\nrenderer/rendering_method="%s"\n' "$1" "$2" > "$work/$1/project.godot"
	"$godot" --headless --path "$work/$1" --import > "$work/$1.import.log" 2>&1
}

run() { # $1: what it is called, then what Godot is told
	local name=$1; shift
	"$godot" "$@" > "$work/$name.log" 2>&1
	echo $? > "$work/$name.exit"
}

project headless gl_compatibility
run movement --headless --fixed-fps 60 --path "$work/headless" --script tests/run.gd &
run algorithms --headless --fixed-fps 240 --path "$work/headless" --script tests/algorithms.gd &
wait
for renderer in "$@"; do # one after the other: they share the graphics card
	project "$renderer" "$renderer"
	run "$renderer" --audio-driver Dummy --rendering-method "$renderer" --fixed-fps 240 --path "$work/$renderer" --script tests/algorithms.gd -- _G
done

failed=0
for name in movement algorithms "$@"; do
	last=$(grep -E '^[0-9]+ tests, ' "$work/$name.log")
	if [ "$(cat "$work/$name.exit")" = 0 ] && [ -n "$last" ]; then
		echo "ok    $name: $last"
		[ "$name" = movement ] || [ "$name" = algorithms ] || grep -m1 -E 'Using Device' "$work/$name.log" | sed 's/^/        /'
	else
		echo "FAIL  $name: ${last:-it did not finish}"; grep -A12 -E '^FAIL|ERROR' "$work/$name.log" | head -60; failed=1
	fi
done
exit $failed
