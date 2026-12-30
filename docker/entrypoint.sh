#!/bin/sh
set -eu

fail() {
	echo "$1" >&2
	exit 2
}

case "${1-}" in
run | serve | playtest | connect | edit | extension | export | exec | info | help | version | --help | -h | --version)
	exec kinemium "$@"
	;;
esac

mode=
map=
window=
skip=
for arg in "$@"; do
	if [ -n "$skip" ]; then
		skip=
		continue
	fi
	case "$arg" in
	--server | --client | --singleplayer | --editor) mode=${arg#--} ;;
	--map)
		map=given
		skip=1
		;;
	*.kine | *.KINE) map=given ;;
	--window) window=1 ;;
	esac
done

mode_given=$mode
[ -n "$mode" ] || mode=${KINEMIUM_MODE:-server}
case "$mode" in
server | client | singleplayer | editor) ;;
*) fail "KINEMIUM_MODE must be server, client, singleplayer or editor" ;;
esac

variable() {
	echo "KINEMIUM_$(echo "$1" | tr 'a-z-' 'A-Z_')"
}

for flag in game-library physics-max-dt physics-substeps volume ui-scale window-size \
	swapchain-images present-mode shadows aa render-scale quality backend max-fps \
	native-extension-dir exit-after script project username port address scene; do
	eval "value=\${$(variable "$flag"):-}"
	[ -z "$value" ] || set -- "--$flag" "$value" "$@"
done

switch() {
	eval "value=\${$(variable "$1"):-}"
	case "$value" in
	'') option= ;;
	1 | true | yes | on) option="--$1" ;;
	0 | false | no | off) option=$2 ;;
	*) fail "$(variable "$1") must be true or false" ;;
	esac
}

for pair in vsync:--no-vsync potato:--no-potato dynamic-resolution:--no-dynamic-resolution \
	bloom:--no-bloom ambient-occlusion:--no-ambient-occlusion \
	screen-reflections:--no-screen-reflections fullscreen:--windowed borderless:--bordered \
	lock-window-size:--unlock-window-size mute:--unmute crash-reporting:--no-crash-reporting \
	update:--no-update fail-on-error: no-native-extensions: no-sync: window:; do
	switch "${pair%%:*}" "${pair#*:}"
	[ -z "$option" ] || set -- "$option" "$@"
	[ "$option" != --window ] || window=1
done

if [ -z "$map" ]; then
	map=${KINEMIUM_MAP:-}
	if [ -z "$map" ] && [ -e /game/default.project.json ]; then
		map=/game
	fi
	if [ -z "$map" ]; then
		for file in /game/*.kine; do
			[ -e "$file" ] || continue
			[ -z "$map" ] || fail "/game has several .kine files. Choose one with KINEMIUM_MAP or --map"
			map=$file
		done
	fi
	if [ -n "$map" ]; then
		set -- --map "$map" "$@"
	elif [ "$mode" = server ] || [ "$mode" = singleplayer ]; then
		fail "No game to run. Mount a .kine file or a project folder in /game, or set KINEMIUM_MAP or --map"
	fi
fi

[ -n "$mode_given" ] || set -- "--$mode" "$@"
if [ "$mode" != server ] && [ "$mode" != editor ] && [ -z "$window" ]; then
	set -- --headless "$@"
fi

exec kinemium "$@"
