#!/bin/bash
# Enter in the calendar picker: adds or removes calendar $1 for $account in calendars.json,
# then marks the meetings cache stale so the next mt fetches with the new selection.
. ./common.sh

json_or_empty calendars.json | jq --arg account "$account" --arg key "$1" '
  .[$account] = ((.[$account] // ["primary"]) | if index($key) then . - [$key] else . + [$key] end)
' > calendars.json.tmp && mv calendars.json.tmp calendars.json

jq '.variables.cache_time = 0 | del(.variables.refresh_started)' meetings.json > meetings.json.tmp.$$ && mv meetings.json.tmp.$$ meetings.json
