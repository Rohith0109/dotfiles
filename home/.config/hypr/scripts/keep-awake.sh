#!/usr/bin/env bash
# Keep Awake (like macOS caffeinate / Amphetamine): holds a systemd idle+sleep inhibitor.
# hypridle honours it, so no dim / lock / screen-off / auto-suspend while it's on.
#   keep-awake.sh on [MINUTES]   on indefinitely, or for MINUTES (turns itself off + notifies)
#   keep-awake.sh off | toggle | status | info | waybar
PIDFILE="${XDG_RUNTIME_DIR:-/tmp}/keep-awake.pid"     # process-group id of the holder
UNTILFILE="${XDG_RUNTIME_DIR:-/tmp}/keep-awake.until" # epoch seconds, 0 = until turned off

running() { [[ -f $PIDFILE ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; }
refresh() { pkill -RTMIN+8 waybar 2>/dev/null; }
until_epoch() { cat "$UNTILFILE" 2>/dev/null || echo 0; }

stop() {
    if running; then kill -- -"$(cat "$PIDFILE")" 2>/dev/null || kill "$(cat "$PIDFILE")"; fi
    rm -f "$PIDFILE" "$UNTILFILE"
}

start() {  # $1 = minutes (optional)
    stop
    local mins=${1:-0} dur=infinity until=0
    if [[ $mins =~ ^[0-9]+$ && $mins -gt 0 ]]; then
        dur=$((mins * 60)); until=$(( $(date +%s) + dur ))
    fi
    echo "$until" >"$UNTILFILE"
    # own process group, so "off" can kill the inhibitor and its timer together;
    # when a timer runs out, the holder cleans up after itself and says so.
    setsid bash -c '
        systemd-inhibit --what=idle:sleep --who="Keep Awake" --why="Turned on by user" --mode=block sleep "$1"
        if [[ $(cat "$2" 2>/dev/null) == $$ ]]; then
            rm -f "$2" "$3"; pkill -RTMIN+8 waybar
            notify-send -a "Keep Awake" -i weather-clear-night "Keep Awake ended" "Normal sleep settings restored"
        fi' keep-awake "$dur" "$PIDFILE" "$UNTILFILE" &
    echo $! >"$PIDFILE"
}

case "$1" in
  on)   start "$2"; refresh ;;
  off)  stop; refresh ;;
  toggle)
    if running; then stop; refresh; notify-send -a "Keep Awake" -i weather-clear-night "Keep Awake off" "Normal sleep settings restored"
    else start; refresh; notify-send -a "Keep Awake" -i weather-clear "Keep Awake on" "Screen won't lock or sleep until you turn this off"; fi ;;
  status) running && echo true || echo false ;;
  info)   running && echo "on $(until_epoch)" || echo "off" ;;
  waybar)
    if running; then
        u=$(until_epoch)
        if [[ $u -gt 0 ]]; then tip="Keep Awake: on until $(date -d "@$u" '+%-I:%M %p')"; else tip="Keep Awake: on until you turn it off"; fi
        echo "{\"text\":\"󰅶\",\"class\":\"activated\",\"tooltip\":\"$tip\"}"
    else echo '{"text":"󰛊","class":"deactivated","tooltip":"Keep Awake: off"}'; fi ;;
esac
