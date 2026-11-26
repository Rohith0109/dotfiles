#!/usr/bin/env bash
# Toggle the macOS-style Wi-Fi / Bluetooth / Sound / Battery / Energy Mode / Keep Awake menu under the pointer:  menu-popover.sh <wifi|bt|sound|battery|power|awake|cc [right]|--preload>
# Fast path: ask the resident app over D-Bus; otherwise start it (first click after login).
APP=(--session --dest local.macos.Menus --object-path /local/macos/Menus)
if [ "${1:-}" = --preload ]; then
    gdbus introspect "${APP[@]}" >/dev/null 2>&1 && exit 0
    set -- --preload
else
    if [ "${2:-}" = right ]; then x=100000; else x=$(hyprctl cursorpos | cut -d, -f1 | tr -d ' '); fi
    gdbus call "${APP[@]}" --method org.gtk.Actions.Activate "$1" "[<int32 ${x:-0}>]" '{}' \
        >/dev/null 2>&1 && exit 0
    set -- "$1" "${x:-0}"
fi
LD_PRELOAD=/usr/lib/libgtk4-layer-shell.so exec uwsm app -- python3 -I \
    "$HOME/.config/hypr/scripts/menus-popover.py" "$@"
