#!/bin/bash
# Script filter for mcc: lists the signed in accounts. Picking one opens calendar-picker.sh
# with the account in $account.
. ./common.sh
shopt -s nullglob

# refresh every account's calendar list while you pick, so the picker opens on fresh data
(./.venv/bin/python3 meetings.py --calendar-list) > /dev/null 2>&1 &
disown

# stdin is /dev/null so jq doesn't wait on it when there are no token files yet
jq -n --argjson selection "$(json_or_empty calendars.json)" --argjson list "$(json_or_empty calendar_list.json)" '
  [inputs | .account // empty] as $accounts
  | {skipknowledge: true, items: (
    if $accounts == [] then [{title: "No google accounts signed in", subtitle: "sign in with mcu first", valid: false, autocomplete: "mcu "}]
    else $accounts | map(. as $account
      | (($list[$account].calendars // []) | map({(.key): .name}) | add // {}) as $names
      | [($selection[$account] // ["primary"])[] | if . == "primary" then "main calendar" else $names[.] // . end] as $shown
      | {
        title: $account,
        subtitle: (if $shown == [] then "no calendars shown in mt" else "shows \($shown | join(", "))" end),
        arg: "",
        variables: {account: $account},
        icon: {path: "./icons/cal.png"}
      })
    end
  )}' tokens/*.json < /dev/null
