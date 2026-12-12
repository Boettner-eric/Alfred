#!/bin/bash
# set.sh <value|+N|-N|up|down|auto>: change the keyboard backlight and print an error for the notification if it failed
cd "$(dirname "$0")" || exit 1

value="${1//[% ]/}"
# macOS's own HUD only for the hotkeys (their Args set hud=1): the Alfred list already shows the level.
# show_hud (workflow config, on by default) turns it off; it needs Alfred's Accessibility permission
hud=$([[ ${hud:-0} == 1 && ${show_hud:-1} == 1 ]] && echo --hud)
if [[ $value == auto ]]; then
	./keyboard auto toggle >/dev/null 2>&1 || echo "Could not change keyboard auto-brightness"
elif [[ $value == up || $value == down ]]; then
	# one step of the brightness keys (6.25%)
	./keyboard key "$value" $hud >/dev/null 2>&1 || echo "Could not set keyboard brightness"
elif [[ $value =~ ^[+-]?[0-9]+$ ]]; then
	./keyboard set "$value" $hud >/dev/null 2>&1 || echo "Could not set keyboard brightness"
else
	echo "Not a brightness level: $1"
fi
