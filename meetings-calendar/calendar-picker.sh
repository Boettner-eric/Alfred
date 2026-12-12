#!/bin/bash
# Script filter opened from mcc for the account in $account: lists its calendars, checked if
# mt shows them. Enter runs toggle-calendar.sh with Alfred kept open, and rerun redraws the
# list in place, like the obsidian workflow: uids keep the selection on the toggled row.
. ./common.sh

# the first time an account is opened there is no saved list yet, so fetch it now
if ! json_or_empty calendar_list.json | jq -e --arg account "$account" 'has($account)' > /dev/null; then
	./.venv/bin/python3 meetings.py --calendar-list "$account" > /dev/null 2>&1
fi

jq -n --arg account "$account" --argjson selection "$(json_or_empty calendars.json)" --argjson list "$(json_or_empty calendar_list.json)" '
  ($selection[$account] // ["primary"]) as $chosen
  | $list[$account].calendars as $calendars
  # no rerun when the list failed to load, so the fetch is not retried every 0.1 seconds
  | if $calendars == null then {items: [{
      title: "⚠️ Couldn'"'"'t load calendars for \($account)",
      subtitle: "if its sign in expired, reauthorize it with mcu",
      valid: false,
      autocomplete: "mcu "
    }]}
    else {rerun: 0.1, skipknowledge: true, variables: {account: $account}, items: ($calendars | map(
      (.key | IN($chosen[])) as $checked
      | {
        uid: "calendar-\($account)-\(.key)",
        title: .name,
        subtitle: ([
          (if $checked then "shown in mt" else "hidden from mt" end),
          (if .key == "primary" then "main calendar" else empty end),
          (if .upcoming == 0 then "nothing in the next 14 days" else empty end),
          (if .access == "freeBusyReader" then "busy/free only, events show as Busy or Free" else empty end)
        ] | join(" · ")),
        arg: .key,
        match: .name,
        icon: {path: "./icons/\(if $checked then "checked" else "unchecked" end).png"}
      }))}
    end'
