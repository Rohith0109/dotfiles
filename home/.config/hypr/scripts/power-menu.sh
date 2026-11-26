#!/usr/bin/env bash
choice=$(printf '󰌾  Lock Screen\n󰤄  Sleep\n󰜉  Restart\n󰐥  Shut Down\n󰍃  Log Out\n' | fuzzel --dmenu --prompt '' --lines 5 --width 22) || exit 0
case "$choice" in
  *Lock*)     loginctl lock-session ;;
  *Sleep*)    systemctl suspend-then-hibernate ;;
  *Restart*)  systemctl reboot ;;
  *Shut*)     systemctl poweroff ;;
  *Log*)      hyprctl dispatch 'hl.dsp.exit()' ;;
esac
