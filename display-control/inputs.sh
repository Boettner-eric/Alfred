#!/bin/bash
# input script filter: one row per external display and configured input ($inputs: "DisplayPort=15, HDMI=17")
export PATH="/opt/homebrew/bin:$PATH"
cd "$(dirname "$0")" || exit 1

if [[ ! -x ./display ]]; then
	echo '{"items": [{"title": "Display helper not built", "subtitle": "run make install in the display-control folder", "valid": false}]}'
	exit
fi
if ! command -v m1ddc >/dev/null; then
	echo '{"items": [{"title": "m1ddc is not installed", "subtitle": "brew install m1ddc", "valid": false}]}'
	exit
fi

control="${input_control:-input}"
displays=$(./display list | jq '[.[] | select(.builtin | not)]')

current=$(
	for id in $(jq -r '.[].id' <<<"$displays"); do
		(
			value=$(m1ddc display "id=$id" get "$control" 2>/dev/null)
			[[ $value =~ ^[0-9]+$ ]] && echo "{\"$id\": $value}"
		) &
	done
	wait | jq -s 'add // {}'
)

jq -n --argjson displays "$displays" --argjson current "$current" --arg inputs "${inputs:-DisplayPort=15, HDMI=17, USB-C=27}" -f inputs.jq
