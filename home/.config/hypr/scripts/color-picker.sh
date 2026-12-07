#!/usr/bin/env bash
# Waybar colour picker: pick any pixel on screen, copy its hex code, notify with a swatch.
pgrep -x hyprpicker >/dev/null && exit 0          # already picking
hex=$(hyprpicker -f hex -r -z 2>/dev/null) || exit 0
[[ $hex =~ ^#[0-9A-Fa-f]{6}$ ]] || exit 0          # cancelled (Esc / right-click)
hex=${hex^^}
printf '%s' "$hex" | wl-copy
swatch="${XDG_RUNTIME_DIR:-/tmp}/color-picker-swatch.svg"
printf '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect x="2" y="2" width="60" height="60" rx="14" fill="%s" stroke="#ffffff55" stroke-width="2"/></svg>' "$hex" > "$swatch"
notify-send -a "Colour Picker" -i "$swatch" -h string:x-canonical-private-synchronous:colorpicker "$hex" "Copied to clipboard"
