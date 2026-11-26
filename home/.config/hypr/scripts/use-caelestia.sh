#!/usr/bin/env bash
# Switch back to the Caelestia shell (run use-macos.sh to return)
conf=~/.config/hypr/hyprland.conf
sed -i 's#^source = \$hl/macos.conf#source = $hl/caelestia-shell.conf#' "$conf"
pkill -f '^(/usr/bin/)?python3 -I .*(edge-reveal|bar-dock-visibility).py'; pkill -x waybar; pkill -x swaync; pkill -f '^(/usr/bin/)?nwg-dock-hyprland'; pkill -f '^(/usr/bin/)?nwg-drawer'; pkill -x hypridle; pkill -x swaybg; pkill -x swayosd-server
sleep 0.3; uwsm app -- caelestia shell -d & disown
