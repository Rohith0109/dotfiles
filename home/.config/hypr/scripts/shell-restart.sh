#!/usr/bin/env bash
# Restart the menu bar, dock, Launchpad and notification centre
pkill -f '^(/usr/bin/)?python3 -I .*(edge-reveal|bar-dock-visibility).py'; pkill -x waybar; pkill -x swaync; pkill -f '^(/usr/bin/)?nwg-dock-hyprland'; pkill -f '^(/usr/bin/)?nwg-drawer'; pkill -x swayosd-server; pkill -f '^(/usr/bin/)?bash [^ ]*battery-alert\.sh$'; pkill -f '^(/usr/bin/)?python3 -I [^ ]*calendar-popover\.py'; pkill -f '^(/usr/bin/)?python3 -I [^ ]*menus-popover\.py'
sleep 0.3
uwsm app -- swaync & disown
uwsm app -- waybar & disown
sleep 1; uwsm app -- python3 -I ~/.config/hypr/scripts/bar-dock-visibility.py & disown
uwsm app -- swayosd-server & disown
uwsm app -- ~/.config/hypr/scripts/battery-alert.sh & disown
uwsm app -- nwg-dock-hyprland -r -i 48 -mb 6 -lp start -ico /home/rohith0109/.config/nwg-dock-hyprland/launchpad.svg -c "nwg-drawer" & disown
uwsm app -- nwg-drawer -r -wm uwsm -fm dolphin -term foot -ovl -nofs -nocats -c 7 -is 80 -spacing 36 & disown
pgrep -x hypridle >/dev/null || { uwsm app -- hypridle & disown; }
pgrep -x swaybg >/dev/null || { uwsm app -- swaybg -m fill -i "$(cat ~/.local/state/caelestia/wallpaper/path.txt)" & disown; }
~/.config/hypr/scripts/menu-popover.sh --preload >/dev/null 2>&1 & disown
