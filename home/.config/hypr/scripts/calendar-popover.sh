#!/usr/bin/env bash
# Toggle the menu-bar calendar popover (Waybar clock on-click).
# Fast path: poke the resident app over D-Bus; otherwise start it (first click after login).
if [ "${1:-}" = --preload ]; then   # login/restart: start hidden; never toggle an existing one
    gdbus introspect --session --dest local.macos.Calendar --object-path /local/macos/Calendar >/dev/null 2>&1 && exit 0
else
gdbus call --session --dest local.macos.Calendar --object-path /local/macos/Calendar \
    --method org.freedesktop.Application.Activate '{}' >/dev/null 2>&1 && exit 0
fi
LD_PRELOAD=/usr/lib/libgtk4-layer-shell.so exec uwsm app -- python3 -I \
    "$HOME/.config/hypr/scripts/calendar-popover.py" "$@"
