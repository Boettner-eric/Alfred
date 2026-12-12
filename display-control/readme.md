# Display Control

- set brightness on the built-in display and external monitors, one at a time or all at once
- switch an external monitor's input (DisplayPort, HDMI, USB-C)
- hotkeys and a url trigger for brighter/dimmer

# Setup

- install m1ddc `brew install m1ddc` (DDC/CI for external monitors on Apple Silicon)
- `make install` to build the display helper (needs Xcode or the command line tools for `swiftc`) and create the alfred symlink
- set your trigger keywords
- set your monitor's input codes in the workflow configuration (`m1ddc get input` prints the current one)
- optionally bind the brighter/dimmer hotkeys

# Usage

- `br` -> list displays and their brightness
- `br 60` / `br 60%` -> set a display (or all displays) to 60%
- `br +10` / `br -10` -> step brightness up or down
- Alfred stays open after each change and the list refreshes, so you can keep adjusting
- `input` -> switch an external monitor's input
- `alfred://runtrigger/display-control/brightness/?argument=60` -> set all displays from a url (use `%2B10` for `+10`)

# Mods

- `⌘` -> brighter by the hotkey step (on a display row, or all displays)
- `⌥` -> dimmer by the hotkey step

# Notes

- the built-in display goes through macOS's private DisplayServices framework; external monitors go through DDC/CI with [m1ddc](https://github.com/waydabber/m1ddc)
- with "Automatically adjust brightness" on, macOS may drift the built-in display away from the level you set
- external levels are cached in `levels.json` for 5 seconds so the refreshing list doesn't flood the monitor with DDC reads
- DDC works over USB-C and DisplayPort; some docks and HDMI adapters don't pass it through
- some LG monitors take inputs on a different control: pick "LG alternate" under Input Control
