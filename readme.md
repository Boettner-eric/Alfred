# Alfred

This is a collection of alfred workflows that I have written to speed up my daily productivity.
Feel free to create an issue or open a pull request.

## Workflows

- [Arc Bookmarks](./arc-tabs/) - jump to arc webpages quickly
- [Audio Source Switcher](./audio-source/) - switch between audio devices, globally mute input and set scenes
- [Bookmarks](./bookmarks/) - jump to webpages quickly
- [Bluetooth Connector](./bluetooth-connector/) - connect/disconnect bluetooth devices and use a hotkey to connect airpods
- [Display Control](./display-control/) - set brightness on built-in and external displays and switch monitor inputs
- [Calendar](./meetings-calendar/) - view upcoming events and join meetings from Alfred
- [Keyboard Brightness](./keyboard-brightness/) - set the keyboard backlight to a level and toggle auto-brightness
- [Gitlab](./gitlab/) - view MRs, user profiles and repos in your org's gitlab instance
- [Github](./github/) - view repos and prs for a github user
- [Obsidian](./obsidian/) - check off tasks and habits in today's daily note and view reminders
- [Spelling](./spelling/) - find the closest word to the selected text and replace it
- [Slack Status](./slack/) - change your slack status
- [Warp](./warp/) - open any warp directory in your chosen application
- [Workflow Manager](./workflow-manager/) - open alfred workflows in an IDE/terminal

## Development

Alfred reorders `info.plist` every time it saves. A git clean filter normalizes the order so only real changes show up in diffs; enable it once per clone:

```sh
git config filter.alfred-plist.clean 'python3 "$(git rev-parse --show-toplevel)/scripts/normalize-plist.py"'
```

## Helpful references

- [Alfred.applescript](https://gist.github.com/Boettner-eric/77baef8e2797577cc101ebc15a994b6d) gist for setting alfred config values inside a workflow

## External Repos

I also use a few other alfred workflows that I have modified or downloaded from alfred's workflow gallery

- [Alfred Theme Switcher (Fork)](https://github.com/Boettner-eric/alfred-theme-switcher)
- [Bluetooth battery](https://alfred.app/workflows/zeitlings/bluetooth-device-battery/)
- [Window switcher](https://alfred.app/workflows/alfredapp/window-switcher/)
- ~~[Airpods connector](https://github.com/mariuskiessling/alfred-airpods-connector)~~ (deprecated)

### Credits

- [Alfred](https://www.alfredapp.com/) by Running with Crayons
- Icons by [Icons8](https://icons8.com/)
- [switchaudio-osx](https://github.com/deweller/switchaudio-osx)
