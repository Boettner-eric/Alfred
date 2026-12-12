#!/bin/bash
# keyboard brightness script filter: the level typed in $1, or the auto-brightness toggle
cd "$(dirname "$0")" || exit 1

if [[ ! -x ./keyboard ]]; then
	echo '{"items": [{"title": "Keyboard helper not built", "subtitle": "run make install in the keyboard-brightness folder", "valid": false}]}'
	exit
fi

if ! state=$(./keyboard get 2>&1); then
	/opt/homebrew/bin/jq -n --arg error "$state" '{items: [{title: "Keyboard backlight unavailable", subtitle: $error, valid: false}]}'
	exit
fi


/opt/homebrew/bin/jq -n --argjson state "$state" --arg query "$1" -f alfred.jq
