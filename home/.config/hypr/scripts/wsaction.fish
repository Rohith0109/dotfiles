#!/usr/bin/env fish

if test "$argv[1]" = '-g'
    set group
    set -e $argv[1]
end

if test (count $argv) -ne 2
    echo 'Wrong number of arguments. Usage: ./wsaction.fish [-g] <dispatcher> <workspace>'
    exit 1
end

set -l active_ws (hyprctl activeworkspace -j | jq -r '.id')

if set -q group
    set -l target (math "($argv[2] - 1) * 10 + $active_ws % 10")
else
    set -l target (math "floor(($active_ws - 1) / 10) * 10 + $argv[2]")
end
# Hyprland 0.57+: dispatch takes Lua (the hyprland.lua binds do this natively now)
switch $argv[1]
    case workspace
        hyprctl dispatch "hl.dsp.focus({ workspace = \"$target\" })"
    case movetoworkspace
        hyprctl dispatch "hl.dsp.window.move({ workspace = \"$target\" })"
end
