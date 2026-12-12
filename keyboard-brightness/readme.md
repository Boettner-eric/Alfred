# Keyboard Brightness

- set the keyboard backlight to an exact level or step it up and down
- toggle ambient light auto-brightness
- hotkeys and a url trigger for brighter/dimmer

# Setup

- `make install` to build the keyboard helper (needs Xcode or the command line tools for `swiftc`) and create the alfred symlink
- set your trigger keyword
- optionally bind the brighter/dimmer hotkeys: they step like the brightness keys and show macOS's HUD (needs Alfred's Accessibility permission; turn off with Show HUD)

# Usage

- `keybr` -> current level and the auto-brightness toggle
- `keybr 60` / `keybr 60%` -> set the backlight to 60%
- `keybr +10` / `keybr -10` -> step the backlight up or down
- Alfred stays open after each change and the list refreshes, so you can keep adjusting
- `keybr auto` -> turn auto-brightness on or off
- `alfred://runtrigger/keyboard-brightness/brightness/?argument=60` -> set the level from a url (use `%2B10` for `+10`)

# Mods

- `⌘` -> one step brighter, like the brightness key (6.25%)
- `⌥` -> one step dimmer, like the brightness key (6.25%)

# Notes

- uses macOS's private CoreBrightness `KeyboardBrightnessClient`, the same class the brightness keys go through
- changes are instant: the helper skips the 350ms fade the keys and the plain setter use
- with auto-brightness on, macOS turns the backlight off in a bright room and may move it away from the level you set

# Credit

Replaces [keyboard-brightness](https://alfred.app/workflows/zeitlings/keyboard-brightness/), which simulates the brightness keys and so can only step the level. This one steps like the keys too, but also sets exact levels.
