#!/usr/bin/env fish

set connected (hyprctl monitors -j | python3 -c "import json,sys; ms=json.load(sys.stdin); print(any(m['name']=='DP-1' for m in ms))")
if test "$connected" = "False"
    notify-send -u critical "Display Toggle" "External monitor not connected" -a "Hyprland"
    exit 1
end

set mirrored (hyprctl monitors -j | python3 -c "import json,sys; ms=json.load(sys.stdin); print(next((m.get('mirrorOf','')!='' for m in ms if m['name']=='eDP-1'), False))")

if test "$mirrored" = "True"
    hyprctl eval 'hl.monitor({ output = "eDP-1", mode = "1920x1080@60.01", position = "0x0", scale = 1 })'
    notify-send "Display Toggle" "Mirror off — dual display" -a "Hyprland"
else
    hyprctl eval 'hl.monitor({ output = "eDP-1", mode = "1920x1080@60.01", position = "0x0", scale = 1, mirror = "DP-1" })'
    notify-send "Display Toggle" "Mirroring DP-1" -a "Hyprland"
end
