#!/bin/sh
# Spotlight (Super+Space): KRunner, centred (krunnerrc FreeFloating=true).
# KRunner's own toggleDisplay won't reopen it on Hyprland, so toggle by hand.
k() { busctl --user call org.kde.krunner /App org.kde.krunner.App "$1"; }
if hyprctl layers -j | grep -q '"namespace": "krunner"'; then k toggleDisplay; else k display; fi
