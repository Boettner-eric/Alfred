# $state: output of `keyboard get` ({brightness, auto}), $query: what was typed after the keyword
($query | gsub("[%\\s]"; "")) as $q |
($q | test("^[+-]?[0-9]{1,3}$")) as $valid |

def clamp: if . < 0 then 0 elif . > 100 then 100 else . end;

def target:
  if $q | test("^[+-]") then $state.brightness + ($q | tonumber) else $q | tonumber end | clamp;

# ⌘↩ / ⌥↩ take one step of the brightness keys (16 steps of 6.25%, snapping to them from in between)
# and keep Alfred open; the rerun below shows the new level. The level is rounded, hence the ±1.
def steps:
  ((($state.brightness + 1) / 6.25 | floor) + 1) * 6.25 | [., 100] | min | round as $up |
  ((($state.brightness - 1) / 6.25 | ceil) - 1) * 6.25 | [., 0] | max | round as $down |
  {
    cmd: {valid: true, arg: "up", subtitle: "one step brighter (\($up)%)"},
    alt: {valid: true, arg: "down", subtitle: "one step dimmer (\($down)%)"}
  };

def auto_row:
  {
    uid: "keyboard-auto",
    title: "Auto-brightness: \(if $state.auto then "on" else "off" end)",
    subtitle: "turn \(if $state.auto then "off: keep the level you set" else "on: follow ambient light" end)",
    icon: {path: "icon.png"},
    arg: "auto",
    mods: {cmd: {valid: false, subtitle: "⌘↩ / ⌥↩ step the level on the keyboard row"}, alt: {valid: false, subtitle: "⌘↩ / ⌥↩ step the level on the keyboard row"}}
  };

{
  # rerun refreshes the level after a step that keeps Alfred open; uids keep the selection,
  # skipknowledge keeps the row order instead of ranking by usage
  rerun: 0.1,
  skipknowledge: true,
  items: (
    if $q == "" then
      [{
        uid: "keyboard-level",
        title: "Keyboard \($state.brightness)%",
        subtitle: "type a level: 60, +10, -10 · ⌘↩ brighter · ⌥↩ dimmer",
        icon: {path: "icon.png"},
        valid: false,
        mods: steps
      }, auto_row]
    elif $valid then
      [{
        uid: "keyboard-level",
        title: "Keyboard → \(target)%",
        subtitle: "currently \($state.brightness)%\(if $state.auto then " · auto-brightness may change it" else "" end)",
        icon: {path: "icon.png"},
        arg: $q,
        mods: steps
      }]
    elif "auto" | startswith($q | ascii_downcase) then
      [auto_row]
    else
      [{title: "Brightness takes 0-100, +N or -N", subtitle: "or auto to toggle auto-brightness", valid: false}]
    end
  )
}
