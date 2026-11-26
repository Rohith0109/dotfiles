#!/usr/bin/env bash
# Rebuild the macOS-style Hyprland desktop on a fresh Arch install.
#
#   ./install.sh              packages + patched swaync + /etc files + services + links
#   ./install.sh --with-apps  same, plus every other app from packages/all-*.txt
#   ./install.sh --link-only  only (re)create the config symlinks (no sudo, no packages)
#
# Safe to re-run: packages use --needed, links that already point here are skipped,
# and anything it would replace is moved to ~/.local/share/dotfiles-backup/<time>/.
set -euo pipefail

DOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.local/share/dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
MODE="full"; WITH_APPS=0
for a in "$@"; do
    case "$a" in
        --link-only) MODE="link" ;;
        --with-apps) WITH_APPS=1 ;;
        -h|--help)   sed -n '2,10p' "$0"; exit 0 ;;
        *) echo "unknown option: $a" >&2; exit 1 ;;
    esac
done

say()  { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }
list() { grep -vE '^\s*(#|$)' "$1" | awk '{print $1}'; }   # strip comments / blank lines
# Drop packages the system already provides under another build (e.g. Illogical Impulse's
# own quickshell, or hyprland-git): installing ours would hit a pacman conflict prompt.
needed() {
    local p base
    for p in "$@"; do
        base="${p%-git}"
        if pacman -T "$p" >/dev/null || { [ "$base" != "$p" ] && pacman -T "$base" >/dev/null; }; then
            if pacman -Qq "$p" >/dev/null 2>&1; then echo "$p"   # same package: let --needed handle it
            else warn "skipping $p: ${base} is already installed as a different build" >&2; fi
        else
            echo "$p"
        fi
    done
}

[ "$(id -u)" -ne 0 ] || { echo "Run as your normal user, not root (sudo is used where needed)." >&2; exit 1; }

# ---------------------------------------------------------------- links --
link_configs() {
    say "Linking configs from $DOT/home"
    while read -r rel; do
        src="$DOT/home/$rel"; dst="$HOME/$rel"
        [ -e "$src" ] || { warn "missing in repo: $rel"; continue; }
        if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$(readlink -f "$src")" ]; then
            continue                                     # already linked
        fi
        if [ -e "$dst" ] || [ -L "$dst" ]; then
            mkdir -p "$BACKUP/$(dirname "$rel")"
            mv "$dst" "$BACKUP/$rel"
            echo "  backed up old $rel"
        fi
        mkdir -p "$(dirname "$dst")"
        ln -s "$src" "$dst"
        echo "  linked $rel"
    done < <(list "$DOT/links.txt")

    # wallpaper used by swaybg at login
    local state="$HOME/.local/state/caelestia/wallpaper/path.txt"
    if [ ! -s "$state" ] || [ ! -e "$(cat "$state")" ]; then
        mkdir -p "$(dirname "$state")"
        echo "$HOME/.local/share/wallpapers/Allocraft-Wallpaper-4K.png" > "$state"
        echo "  wallpaper path set"
    fi
    systemctl --user daemon-reload 2>/dev/null || true
    systemctl --user mask dunst.service 2>/dev/null || true   # swaync owns notifications
    qt_look
}

# ------------------------------------------------- Qt apps / Dolphin look --
# Settings files that apps rewrite themselves (so they can't be symlinks): written here.
qt_look() {
    say "Qt apps / Dolphin: WhiteSur dark (Kvantum), Finder-style sidebar"
    local q="$HOME/.config/qtengine/config.json"
    mkdir -p "$(dirname "$q")"
    [ -f "$q" ] && cp "$q" "$q.bak-$(date +%Y%m%d)"
    cat > "$q" <<EOF
{
    "theme": {
        "colorScheme": "$HOME/.local/share/color-schemes/WhiteSurDark.colors",
        "iconTheme": "WhiteSur-dark",
        "style": "kvantum",
        "font": { "family": "Inter", "size": 11, "weight": -1 },
        "fontFixed": { "family": "JetBrainsMono Nerd Font", "size": 11, "weight": -1 }
    },
    "misc": { "menusHaveIcons": false, "singleClickActivate": false, "shortcutsForContextMenus": true }
}
EOF
    command -v kwriteconfig6 >/dev/null || { warn "kwriteconfig6 missing (install dolphin first)"; return 0; }
    local k=kwriteconfig6 d="$HOME/.config/dolphinrc" g="$HOME/.config/kdeglobals"
    # KDE apps pick their palette from their own colour-scheme setting, which overrides
    # qtengine — without these, Dolphin falls back to a light scheme.
    $k --file "$g" --group General  --key ColorScheme WhiteSurDark
    $k --file "$g" --group Icons    --key Theme WhiteSur-dark
    $k --file "$g" --group KDE      --key widgetStyle kvantum
    $k --file "$d" --group UiSettings --key ColorScheme WhiteSurDark
    $k --file "$d" --group MainWindow --key MenuBar Disabled
    $k --file "$d" --group General  --key ShowFullPath false
    $k --file "$d" --group General  --key EditableUrl false
    $k --file "$d" --group General  --key ShowStatusBar Disabled
    $k --file "$d" --group General  --key ShowZoomSlider false
    $k --file "$d" --group General  --key ShowSelectionToggle false
    $k --file "$d" --group IconsMode --key IconSize 64
    $k --file "$d" --group IconsMode --key PreviewSize 64
    $k --file "$d" --group PlacesPanel --key IconSize 16
    command -v xdg-mime >/dev/null && xdg-mime default org.kde.dolphin.desktop inode/directory
    # Spotlight (Super+Space) = KRunner: centred, WhiteSur-dark Plasma theme
    $k --file "$HOME/.config/plasmarc"  --group Theme   --key name WhiteSur-dark
    $k --file "$HOME/.config/krunnerrc" --group General --key FreeFloating true
    $k --file "$HOME/.config/krunnerrc" --group General --key ActivateWhenTypingOnDesktop false
    # File results: filenames only, in the usual folders (not all of ~)
    local b="$HOME/.config/baloofilerc"
    if ! grep -q '^folders' "$b" 2>/dev/null; then
        cat > "$b" <<'BALOO'
[Basic Settings]
Indexing-Enabled=true

[General]
exclude folders[$e]=$HOME/
folders[$e]=$HOME/Desktop/,$HOME/Documents/,$HOME/Downloads/,$HOME/Pictures/,$HOME/Music/,$HOME/Videos/,$HOME/projects/,$HOME/obsidian/
only basic indexing=true
BALOO
        systemctl --user start kde-baloo.service 2>/dev/null || true
    fi
    # Finder-like sidebar: favourites, hide Remote / Recent / Tags / Search groups.
    # The file only exists after Dolphin has run once; re-run --link-only after that.
    local x="$HOME/.local/share/user-places.xbel"
    if [ -f "$x" ] && ! grep -q "file://$HOME/Downloads\"" "$x"; then
        cp "$x" "$x.bak-$(date +%Y%m%d)"
        python3 - "$x" "$HOME" <<'PY'
import sys
p, home = sys.argv[1], sys.argv[2]
s = open(p).read()
for g in ("Remote", "RecentlySaved", "Tags", "SearchFor"):
    s = s.replace(f"<GroupState-{g}-IsHidden>false", f"<GroupState-{g}-IsHidden>true")
items = [("Desktop","user-desktop"),("Documents","folder-documents"),("Downloads","folder-download"),
         ("Pictures","folder-pictures"),("Music","folder-music"),("Videos","folder-videos")]
bm = "".join(f''' <bookmark href="file://{home}/{n}">
  <title>{n}</title>
  <info>
   <metadata owner="http://freedesktop.org">
    <bookmark:icon name="{i}"/>
   </metadata>
  </info>
 </bookmark>
''' for n, i in items)
anchor = ' <bookmark href="remote:/">'
s = s.replace(anchor, bm + anchor, 1) if anchor in s else s.replace("</xbel>", bm + "</xbel>")
open(p, "w").write(s)
PY
        echo "  sidebar favourites added"
    elif [ ! -f "$x" ]; then
        warn "open Dolphin once, then run ./install.sh --link-only to set its sidebar"
    fi
}

if [ "$MODE" = "link" ]; then
    link_configs
    say "Done (links only)."
    exit 0
fi

command -v pacman >/dev/null || { echo "This installer is for Arch Linux (pacman)." >&2; exit 1; }

# ------------------------------------------------------------- packages --
say "Installing desktop packages (official repos)"
sudo pacman -Syu --needed --noconfirm base-devel git
sudo pacman -S --needed --noconfirm $(needed $(list "$DOT/packages/desktop-repo.txt"))

if ! command -v yay >/dev/null; then
    say "Bootstrapping yay (AUR helper)"
    tmp=$(mktemp -d)
    git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    (cd "$tmp/yay-bin" && makepkg -si --noconfirm)
    rm -rf "$tmp"
fi

say "Installing desktop packages (AUR)"
yay -S --needed --noconfirm $(needed $(list "$DOT/packages/desktop-aur.txt"))

# hyprland.lua needs the Lua config API (Hyprland 0.57+)
hv=$(Hyprland --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)
if [ -z "$hv" ] || [ "$(printf '%s\n' 0.57 "$hv" | sort -V | head -1)" != "0.57" ]; then
    warn "Hyprland ${hv:-not found} is older than 0.57 — hyprland.lua will NOT load."
    warn "Upgrade Hyprland (sudo pacman -S hyprland, or update hyprland-git) before logging in."
fi

if [ "$WITH_APPS" = 1 ]; then
    say "Installing all other apps from the original machine"
    # skip anything no longer in the repos instead of failing the whole run
    mapfile -t repo < <(list "$DOT/packages/all-repo.txt")
    avail=(); for p in "${repo[@]}"; do pacman -Si "$p" >/dev/null 2>&1 && avail+=("$p") || warn "not in repos: $p"; done
    sudo pacman -S --needed --noconfirm "${avail[@]}"
    yay -S --needed --noconfirm $(list "$DOT/packages/all-aur.txt") || warn "some AUR apps failed (davinci-resolve needs its zip downloaded by hand)"
fi

# ------------------------------------------------- patched swaync (pinned) --
say "Building the patched swaync (slide-out animation, calendar widget)"
(cd "$DOT/pkgbuilds/swaync" && makepkg -fsiC --noconfirm)
rm -rf "$DOT/pkgbuilds/swaync/"{src,pkg} "$DOT/pkgbuilds/swaync/"*.tar.gz "$DOT/pkgbuilds/swaync/"*.pkg.tar.zst
if ! grep -qE '^IgnorePkg\s*=.*\bswaync\b' /etc/pacman.conf; then
    if grep -qE '^IgnorePkg\s*=' /etc/pacman.conf; then
        sudo sed -i -E '0,/^IgnorePkg\s*=/s/^(IgnorePkg\s*=.*)$/\1 swaync/' /etc/pacman.conf
    else
        sudo sed -i '/^\[options\]/a IgnorePkg = swaync' /etc/pacman.conf
    fi
    echo "  pinned swaync in /etc/pacman.conf (IgnorePkg)"
fi

# ------------------------------------------------------------ /etc files --
say "Installing system files (keyd, zram, earlyoom, pacman hook)"
(cd "$DOT/system" && find . -type f) | while read -r f; do
    f="${f#./}"
    if [ -e "/$f" ] && ! sudo cmp -s "$DOT/system/$f" "/$f"; then
        sudo cp -a "/$f" "/$f.orig-$(date +%Y%m%d)"
        echo "  kept original as /$f.orig-$(date +%Y%m%d)"
    fi
    mode=644; [[ "$f" == */scripts/* ]] && mode=755
    sudo install -Dm"$mode" "$DOT/system/$f" "/$f"
    echo "  /$f"
done

# --------------------------------------------------------------- services --
say "Enabling services"
sudo systemctl enable NetworkManager bluetooth keyd earlyoom
# Only one display manager can own display-manager.service. Keep an existing one
# (GDM, LightDM, plasmalogin, …) — Hyprland shows up in its session list too.
if dm=$(readlink /etc/systemd/system/display-manager.service 2>/dev/null); then
    echo "  keeping existing login screen: $(basename "$dm") (pick Hyprland in its session menu)"
else
    sudo systemctl enable sddm
fi
sudo systemctl daemon-reload   # zram-generator picks up its config on next boot

link_configs

cat <<'EOF'

==> All done. Reboot, pick "Hyprland (uwsm-managed)" in SDDM and log in.

Check on a new machine:
  * Monitor names: `hyprctl monitors` — edit the MONITORS section at the top of
    ~/.config/hypr/hyprland.lua (this setup uses eDP-1 + HDMI-A-2).
  * Alt/Ctrl swap: test both sides; it is set in hyprland.lua (kb_options) and keyd.
  * Validate config after edits:  Hyprland --verify-config -c ~/.config/hypr/hyprland.lua
EOF
