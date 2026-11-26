#!/usr/bin/env bash
# region | full  — saves to ~/Pictures/Screenshots and copies to clipboard
dir=~/Pictures/Screenshots; mkdir -p "$dir"
file="$dir/Screenshot $(date '+%Y-%m-%d at %H.%M.%S').png"
case "$1" in
  full) grim "$file" ;;
  *)    geom=$(slurp -d -b '#00000066' -c '#0a84ffff' -w 2) || exit 0; grim -g "$geom" "$file" ;;
esac
wl-copy <"$file"
action=$(notify-send -a Screenshot -i "$file" "Screenshot saved" "Copied to clipboard" -A open=Open -A folder="Show in Folder")
case "$action" in open) xdg-open "$file" ;; folder) xdg-open "$dir" ;; esac
