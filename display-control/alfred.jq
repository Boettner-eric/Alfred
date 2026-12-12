# $displays: output of `display list`, $levels: {id: brightness} for external displays DDC could read,
# $query: what was typed after the keyword, $step: the ⌘↩ / ⌥↩ step
($query | gsub("[%\\s]"; "")) as $q |
($q | test("^[+-]?[0-9]{1,3}$")) as $valid |
($q | test("^[+-]")) as $relative |

def icon:
  if .builtin then {path: "icons/macbook.png"}
  else {type: "fileicon", path: "/System/Library/PreferencePanes/Displays.prefPane"} end;

def level: if .builtin then .brightness else $levels[.id | tostring] end;

def clamp: if . < 0 then 0 elif . > 100 then 100 else . end;

def target($current):
  if $relative then
    if $current == null then $q else ($current + ($q | tonumber)) | clamp | tostring end
  else $q | tonumber | clamp | tostring end;

def describe:
  level as $current |
  if $current == null then "brightness unknown (DDC read failed)" else "\($current)%" end;

# ⌘↩ / ⌥↩ step brightness and keep Alfred open; the rerun shows the new level
def steps($display; $current):
  def preview($delta): if $current == null then "" else " (\(($current + $delta) | clamp)%)" end;
  {
    cmd: {valid: true, arg: "+\($step)", subtitle: "brighter by \($step)%\(preview($step))", variables: {display: $display}},
    alt: {valid: true, arg: "-\($step)", subtitle: "dimmer by \($step)%\(preview(-$step))", variables: {display: $display}}
  };

def row:
  level as $current |
  (.id | tostring) as $id |
  if (.builtin | not) and ($has_ddc | not) then
    {uid: "display-\($id)", title: .name, subtitle: "brew install m1ddc to control external displays", icon: icon, valid: false}
  elif $valid then
    {
      uid: "display-\($id)",
      title: "\(.name) → \(target($current))%",
      subtitle: "currently \(describe)",
      icon: icon,
      arg: $q,
      variables: {display: $id},
      mods: steps($id; $current)
    }
  else
    {
      uid: "display-\($id)",
      title: "\(.name) \(describe)",
      subtitle: "type a level: 60, +10, -10 · ⌘↩ brighter · ⌥↩ dimmer",
      icon: icon,
      valid: false,
      mods: steps($id; $current)
    }
  end;

[$displays[] | select(.builtin or $has_ddc)] as $controllable |
($controllable | map("\(.name) \(level // "?")%") | join(" · ")) as $summary |
{
  # rerun refreshes levels after a step that keeps Alfred open; uids keep the selection,
  # skipknowledge keeps the row order instead of ranking by usage
  rerun: 0.1,
  skipknowledge: true,
  items: (
    (if $query != "" and ($valid | not) then
      [{title: "Brightness takes 0-100, +N or -N", subtitle: "e.g. 60, 60%, +10, -10", valid: false}]
    elif ($controllable | length) > 1 then
      [{
        uid: "display-all",
        title: (if $valid then "All displays → \(if $relative then "\($q)%" else "\(target(null))%" end)" else "All displays" end),
        subtitle: $summary,
        valid: $valid,
        arg: $q,
        variables: {display: "all"},
        mods: steps("all"; null)
      }]
    else [] end)
    + (if $query != "" and ($valid | not) then [] else [$displays[] | row] end)
  )
}
