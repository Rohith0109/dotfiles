#!/usr/bin/env bash
# Login check: swaync is a locally patched, pinned package (IgnorePkg). If a library update
# broke it, it won't start and every notification (incl. battery warnings) would be silent.
# Show a Hyprland banner (works without any notification daemon) telling how to fix it.
sleep "${1:-10}"
if gdbus call --session -d org.freedesktop.DBus -o /org/freedesktop/DBus \
        -m org.freedesktop.DBus.NameHasOwner org.freedesktop.Notifications 2>/dev/null | grep -q true; then
    exit 0
fi
why=""
missing=$(ldd /usr/bin/swaync 2>/dev/null | awk '/not found/{print $1}' | tr '\n' ' ')
[ -n "$missing" ] && why=" (missing: $missing)"
hyprctl notify -1 60000 "rgb(ff453a)" "fontsize:15 Notifications are not running: swaync failed to start$why. Fix: cd ~/src/swaync-pkg && makepkg -si" >/dev/null
