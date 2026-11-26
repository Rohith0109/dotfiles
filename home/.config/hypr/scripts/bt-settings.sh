#!/usr/bin/env bash
# Open Blueman's Bluetooth Settings. blueman-applet (pairing prompts) is not autostarted
# because it always puts a tray icon in Waybar; the manager D-Bus-activates it on demand,
# and we stop it again once the settings window closes.
blueman-manager "$@"
pgrep -x blueman-manager >/dev/null || pkill -f '^(/usr/bin/)?python3? /usr/bin/blueman-applet'
systemctl --user stop blueman-applet.service 2>/dev/null
exit 0
