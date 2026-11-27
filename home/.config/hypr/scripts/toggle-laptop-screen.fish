#!/usr/bin/env fish

# Find the first connected, enabled external monitor (anything that isn't the laptop panel)
set ext (hyprctl monitors all -j | python3 -c "import json,sys; ms=json.load(sys.stdin); print(next((m['name'] for m in ms if not m['name'].startswith('eDP') and not m['disabled']), ''))")

# Safety check: only proceed if an external monitor is connected
if test -z "$ext"
    notify-send -u critical "Display Toggle" "External monitor not connected" -a "Hyprland"
    exit 1
end

set disabled (hyprctl monitors all -j | python3 -c "import json,sys; ms=json.load(sys.stdin); print(next((m['disabled'] for m in ms if m['name']=='eDP-1'), True))")

if test "$disabled" = "True"
    # Re-enable laptop screen, move workspaces 6-10 back to it, ensure 1-5 stay on external
    hyprctl eval 'hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 1, disabled = false })'
    sleep 1
    for ws in 6 7 8 9 10
        hyprctl dispatch "hl.dsp.workspace.move({ workspace = \"$ws\", monitor = \"eDP-1\" })"
    end
    for ws in 1 2 3 4 5
        hyprctl dispatch "hl.dsp.workspace.move({ workspace = \"$ws\", monitor = \"$ext\" })"
    end
else
    # Disable laptop screen and move workspaces 6-10 to external
    for ws in 6 7 8 9 10
        hyprctl dispatch "hl.dsp.workspace.move({ workspace = \"$ws\", monitor = \"$ext\" })"
    end
    hyprctl eval 'hl.monitor({ output = "eDP-1", disabled = true })'
end
