#!/usr/bin/env bash
# Low-battery notifications (macOS-style). Polls sysfs every 30 s.
#   20 %  -> "Low Battery" (normal, auto-dismiss)
#   10 %  -> "Battery Very Low" (critical, stays until dismissed, sound)
#    5 %  -> "Plug in now" (critical, sound) — UPower hibernates/powers off at 2 %
# Re-arms once the charger is connected. Plugging/unplugging also gives a short toast.
set -u
bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1)
[ -n "$bat" ] || exit 0

sound=/usr/share/sounds/freedesktop/stereo/dialog-warning.oga
tag=string:x-canonical-private-synchronous:battery   # replaces the previous battery popup
last_level=100     # lowest threshold already notified for this discharge
last_status=""

have_daemon() {  # is any notification daemon (swaync) running?
    gdbus call --session -d org.freedesktop.DBus -o /org/freedesktop/DBus \
        -m org.freedesktop.DBus.NameHasOwner org.freedesktop.Notifications 2>/dev/null | grep -q true
}

notify() {  # urgency title body icon
    if have_daemon; then
        notify-send -a "Battery" -u "$1" -i "$4" -h "$tag" "$2" "$3"
    else
        # swaync not running (e.g. the pinned build broke after an update): Hyprland's own
        # on-screen notification still works, so battery warnings are never silent.
        local colour="rgb(0a84ff)" ms=8000
        [ "$1" = critical ] && colour="rgb(ff453a)" && ms=30000
        hyprctl notify -1 "$ms" "$colour" "fontsize:16 $2${3:+ — $3}" >/dev/null 2>&1
    fi
    [ "$1" = critical ] && [ -f "$sound" ] && pw-play "$sound" >/dev/null 2>&1 &
}

while :; do
    cap=$(<"$bat/capacity"); status=$(<"$bat/status")

    if [ "$status" = Discharging ]; then
        if   [ "$cap" -le 5 ]  && [ "$last_level" -gt 5 ];  then
            notify critical "Plug In Now — ${cap}%" "Your laptop will hibernate at 2%." battery-empty
            last_level=5
        elif [ "$cap" -le 10 ] && [ "$last_level" -gt 10 ]; then
            notify critical "Battery Very Low — ${cap}%" "Connect your charger soon." battery-caution
            last_level=10
        elif [ "$cap" -le 20 ] && [ "$last_level" -gt 20 ]; then
            notify normal "Low Battery — ${cap}%" "Consider plugging in." battery-low
            last_level=20
        fi
    else
        last_level=100
    fi

    if [ -n "$last_status" ] && [ "$status" != "$last_status" ]; then
        case "$status" in
            Charging) [ "$last_status" = Discharging ] && notify low "Charging — ${cap}%" "" battery-good-charging ;;
            Discharging) notify low "On Battery — ${cap}%" "" battery-good ;;
        esac
    fi
    last_status=$status
    sleep 30
done
