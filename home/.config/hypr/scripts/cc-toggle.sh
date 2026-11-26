#!/usr/bin/env bash
# Control Centre toggle helper:  cc-toggle.sh <wifi|bt|mic> <status|set>
# "set" reads SWAYNC_TOGGLE_STATE (true/false) from swaync.
want=${SWAYNC_TOGGLE_STATE:-true}
case "$1:$2" in
  wifi:status) [[ $(nmcli radio wifi) == enabled ]] && echo true || echo false ;;
  wifi:set)    [[ $want == true ]] && nmcli radio wifi on || nmcli radio wifi off ;;
  bt:status)   [[ $(busctl get-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered 2>/dev/null) == "b true" ]] && echo true || echo false ;;
  bt:set)      if [[ $want == true ]]; then rfkill unblock bluetooth; for i in $(seq 1 40); do bluetoothctl show >/dev/null 2>&1 && break; sleep 0.25; done; bluetoothctl power on >/dev/null; else bluetoothctl power off >/dev/null; fi ;;
  mic:status)  wpctl get-volume @DEFAULT_AUDIO_SOURCE@ | grep -q MUTED && echo false || echo true ;;
  mic:set)     [[ $want == true ]] && wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0 || wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 1 ;;
esac
