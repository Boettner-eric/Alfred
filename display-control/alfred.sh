#!/bin/bash
# brightness script filter: one row per display, plus "all displays", for the level typed in $1
export PATH="/opt/homebrew/bin:$PATH"
cd "$(dirname "$0")" || exit 1

if [[ ! -x ./display ]]; then
	echo '{"items": [{"title": "Display helper not built", "subtitle": "run make install in the display-control folder", "valid": false}]}'
	exit
fi

displays=$(./display list)
has_ddc=$(command -v m1ddc >/dev/null && echo true || echo false)
step="${brightness_step:-10}"
[[ $step =~ ^[0-9]+$ ]] || step=10

# Alfred reruns this every 0.1s while open, so DDC levels come from levels.json (set.sh updates it on
# every write) and are only read from the monitors once the cache is 5s old. Reads run in parallel.
if [[ -f levels.json ]] && (($(date +%s) - $(stat -f %m levels.json) < 5)); then
	levels=$(cat levels.json)
else
	levels=$(
		if $has_ddc; then
			for id in $(jq -r '.[] | select(.builtin | not) | .id' <<<"$displays"); do
				(
					value=$(m1ddc display "id=$id" get luminance 2>/dev/null)
					[[ $value =~ ^[0-9]+$ ]] && echo "{\"$id\": $value}"
				) &
			done
			wait
		fi | jq -s 'add // {}'
	)
	echo "$levels" >levels.json
fi

jq -n --argjson displays "$displays" --argjson levels "$levels" --argjson has_ddc "$has_ddc" \
	--argjson step "$step" --arg query "$1" -f alfred.jq
