# $displays: external displays from `display list`, $current: {id: input code} for displays DDC could read
[$inputs | split(",")[] | split("=") | select(length == 2) | {name: (.[0] | gsub("^\\s+|\\s+$"; "")), code: (.[1] | gsub("\\s"; ""))}] as $choices |
($displays | length > 1) as $many |
{
  items: (
    if ($displays | length) == 0 then
      [{title: "No external display found", subtitle: "plug in a USB-C, DisplayPort or HDMI monitor", valid: false}]
    elif ($choices | length) == 0 then
      [{title: "No inputs configured", subtitle: "set Inputs in the workflow configuration, e.g. DisplayPort=15, HDMI=17", valid: false}]
    else
      [$displays[] as $display | $choices[] |
        ($current[$display.id | tostring] | tostring) as $now |
        {
          title: (if $many then "\($display.name): \(.name)" else .name end),
          subtitle: (if $now == .code then "current input" else "switch \($display.name) to \(.name) (\(.code))" end),
          match: "\($display.name) \(.name)",
          icon: {type: "fileicon", path: "/System/Library/PreferencePanes/Displays.prefPane"},
          arg: .code,
          variables: {display: ($display.id | tostring), input_name: .name, display_name: $display.name}
        }
      ]
    end
  )
}
