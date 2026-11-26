#!/usr/bin/env bash
conf=~/.config/hypr/hyprland.conf
sed -i 's#^source = \$hl/caelestia-shell.conf#source = $hl/macos.conf#' "$conf"
qs -c caelestia kill 2>/dev/null; sleep 0.3
exec ~/.config/hypr/scripts/shell-restart.sh
