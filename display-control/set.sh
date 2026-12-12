#!/bin/bash
# set.sh <value|+N|-N> [display id|all]: change brightness and print an error for the notification if anything failed
# The display comes from $2, else the $display variable the script filter sets, else all displays.
export PATH="/opt/homebrew/bin:$PATH"
cd "$(dirname "$0")" || exit 1

value="${1//[% ]/}"
target="${2:-${display:-all}}"

if [[ ! $value =~ ^[+-]?[0-9]+$ ]]; then
	echo "Not a brightness level: $1"
	exit
fi
if [[ $value != [+-]* ]]; then
	((value > 100)) && value=100
fi

# prints "ok <id> <level>" for an external display it set, so the level cache can be updated, or "error <message>"
set_display() {
	local id=$1 builtin=$2 name=$3 output
	if [[ $builtin == true ]]; then
		./display set "$id" "$value" >/dev/null 2>&1 || echo "error Could not set $name"
	elif ! command -v m1ddc >/dev/null; then
		echo "error brew install m1ddc to control $name"
	else
		# m1ddc exits non-zero when the write fails and prints "Writing N" with the level it wrote
		if [[ $value == [+-]* ]]; then
			output=$(m1ddc display "id=$id" chg luminance "$value" 2>&1)
		else
			output=$(m1ddc display "id=$id" set luminance "$value" 2>&1)
		fi || {
			echo "error $name did not answer over DDC"
			return
		}
		[[ $output =~ Writing\ ([0-9]+) ]] && echo "ok $id ${BASH_REMATCH[1]}"
	fi
}

results=$(
	while IFS=$'\t' read -r id builtin name; do
		set_display "$id" "$builtin" "$name" &
	done < <(./display list | jq -r --arg target "$target" '.[] | select($target == "all" or (.id | tostring) == $target) | [.id, .builtin, .name] | @tsv')
	wait
)

written=$(awk '$1 == "ok" { printf "{\"%s\": %s}\n", $2, $3 }' <<<"$results" | jq -s 'add // {}')
if [[ $written != "{}" ]]; then
	jq -s '.[0] + .[1]' <(cat levels.json 2>/dev/null || echo '{}') <(echo "$written") >levels.json.tmp && mv levels.json.tmp levels.json
fi

sed -n 's/^error //p' <<<"$results"
