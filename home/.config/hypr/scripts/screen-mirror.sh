#!/usr/bin/env bash
# Screen Mirroring: show the laptop screen (eDP-1) on the external display.
#   screen-mirror.sh on|off|toggle   change it (notifies)
#   screen-mirror.sh status          prints "on <ext>", "off <ext>" or "none"
# Hyprland 0.57 (Lua): an hl.monitor() eval merges into the existing rule, so
# "off" must pass mirror = "" explicitly and an explicit position — position
# "auto" put the external at 0x0 and Hyprland disabled the laptop panel.
set -u
INTERNAL=eDP-1

# -> "<ext name> <mirroring 0|1> <internal logical width>" or nothing
probe() {
    hyprctl monitors all -j | python3 -I -c '
import json, sys
ms = json.load(sys.stdin)
internal = next((m for m in ms if m["name"] == sys.argv[1]), None)
ext = next((m for m in ms if not m["name"].startswith("eDP") and not m["disabled"]), None)
if ext and internal:
    on = ext.get("mirrorOf", "none") not in ("none", "", None)
    print(ext["name"], int(on), round(internal["width"] / internal["scale"]))
' "$INTERNAL"
}

notify() { notify-send -a "Displays" -i video-display "Screen Mirroring" "$1" 2>/dev/null || true; }

read -r EXT MIRRORED IW <<<"$(probe)"
cmd=${1:-toggle}

if [ -z "${EXT:-}" ]; then
    [ "$cmd" = status ] && { echo none; exit 0; }
    notify "No external display connected"
    exit 1
fi

if [ "$cmd" = toggle ]; then
    [ "$MIRRORED" = 1 ] && cmd=off || cmd=on
fi

case "$cmd" in
status)
    [ "$MIRRORED" = 1 ] && echo "on $EXT" || echo "off $EXT" ;;
on)
    hyprctl eval "hl.monitor({ output = \"$EXT\", mode = \"preferred\", position = \"${IW}x0\", scale = 1, mirror = \"$INTERNAL\" })" >/dev/null
    notify "Mirroring the built-in display on $EXT" ;;
off)
    hyprctl eval "hl.monitor({ output = \"$EXT\", mode = \"preferred\", position = \"${IW}x0\", scale = 1, mirror = \"\" })" >/dev/null
    # even workspaces belong on the external display (workspace rules in hyprland.lua)
    sleep 0.5
    for ws in 2 4 6 8 10; do
        hyprctl workspaces -j | python3 -I -c 'import json,sys; sys.exit(0 if any(w["name"]==sys.argv[1] for w in json.load(sys.stdin)) else 1)' "$ws" \
            && hyprctl dispatch "hl.dsp.workspace.move({ workspace = \"$ws\", monitor = \"$EXT\" })" >/dev/null
    done
    notify "Mirroring off — $EXT is a separate display" ;;
*)
    echo "usage: $0 on|off|toggle|status" >&2; exit 2 ;;
esac
exit 0
