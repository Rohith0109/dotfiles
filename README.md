# dotfiles: macOS-style Hyprland desktop (Arch Linux)

A Hyprland 0.57+ desktop made to look and feel like macOS. It has a Quickshell Spotlight (Super+Space: apps, files, calculator, web), a Waybar menu bar, an nwg-dock dock, an nwg-drawer Launchpad, a patched swaync notification centre, a custom Control Centre and Wi-Fi/Bluetooth/Sound/Battery menus, glass blur with depth, a Quickshell desktop clock, and a left Alt⇄Ctrl swap.

## New machine

```sh
# 1. Install Arch (base, linux, linux-firmware, networkmanager) and create your user.
# 2. Log in as that user, then (the repo is private, so log in to GitHub first):
sudo pacman -S --needed git github-cli
gh auth login
git clone https://github.com/Rohith0109/dotfiles ~/dotfiles
cd ~/dotfiles
./install.sh               # desktop only
./install.sh --with-apps   # desktop + every app from the original machine
# 3. Reboot and pick "Hyprland (uwsm-managed)" in SDDM.
```

`install.sh` can be run again safely. Anything it would overwrite is moved to `~/.local/share/dotfiles-backup/<time>/`.

| Step | What it does |
|---|---|
| Packages | `packages/desktop-repo.txt` (pacman) and `packages/desktop-aur.txt` (yay; yay is bootstrapped if missing) |
| swaync | builds `pkgbuilds/swaync` (slide-out animation, calendar widget, top-aligned icons) and pins it with `IgnorePkg = swaync` |
| /etc | copies `system/`: keyd Alt/Ctrl swap, zram (RAM/2, zstd), earlyoom, the pacman hook that checks the pinned swaync |
| Services | NetworkManager, bluetooth, keyd, earlyoom, and sddm (only if no other login screen is set up); masks dunst so swaync owns notifications |
| Links | symlinks every path in `links.txt` to `home/<path>` and sets the wallpaper |
| Qt look | Spotlight file index (baloo, filenames in the usual folders); writes `~/.config/qtengine/config.json`, Dolphin/kdeglobals colour scheme (WhiteSur dark via Kvantum), Finder-style Dolphin sidebar, Dolphin as the default folder opener |

### Installing over another Hyprland setup (e.g. Illogical Impulse / end-4)

- Its configs (`~/.config/hypr`, fish, foot, starship, fastfetch, btop) are **moved** to
  `~/.local/share/dotfiles-backup/<time>/`, not deleted. Its Quickshell config
  (`~/.config/quickshell/ii`) is left in place but no longer started.
- Packages it already provides under its own build (its quickshell, `hyprland-git`, …)
  are skipped instead of causing pacman conflicts.
- Hyprland must be **0.57 or newer** (this config is Lua). The installer warns if not.
- To go back: `cp -a ~/.local/share/dotfiles-backup/<time>/.config/hypr ~/.config/` etc.
  after removing the symlinks.

## Day to day

The configs are **symlinks into this repo**, so an edit you make in `~/.config/hypr`, `~/.config/waybar` and so on is already an edit to `~/dotfiles`. To save a change:

```sh
cd ~/dotfiles && git add -A && git commit -m "…" && git push
```

On another machine that already has the repo: `git pull` (links pick up the change immediately; restart the bar/dock with Ctrl+Super+Alt+R).

To track a new config: move it into `home/`, add its path to `links.txt`, then run `./install.sh --link-only`.

## Layout

```
home/                 mirrors $HOME (only what links.txt names is linked)
  .config/hypr/       hyprland.lua (THE config), hypridle.conf, hyprlock.conf, scripts/
  .config/waybar, swaync, nwg-dock-hyprland, nwg-drawer, swayosd, quickshell/deskclock
  .config/fish, foot, btop, fastfetch, starship.toml, uwsm
  .config/systemd/user/…  swaync only under Hyprland, compositor kept out of swap
  .config/autostart/…     hides duplicate nm-applet / blueman tray icons
  .local/share/…          dock indicator images, wallpaper
system/               files installed to / with sudo
pkgbuilds/swaync/     patched swaync package recipe
packages/             desktop-*.txt (curated) and all-*.txt (full snapshot of the original machine)
```

## Things to check on different hardware

- **Monitors:** `hyprctl monitors` lists the output names. Edit the `monitors` section near the top of `~/.config/hypr/hyprland.lua` (written for `eDP-1` with `HDMI-A-2` on the right). Odd workspaces go to the laptop and even ones to the external screen.
- **Alt/Ctrl swap:** set in two places, `kb_options = "ctrl:swap_lalt_lctl"` in hyprland.lua and `/etc/keyd/default.conf`. On the original machine only the Hyprland one actually swapped the left keys, so test both sides.
- **GPU:** the original is Intel. Glass blur uses 4 passes, so lower `passes` if it stutters.
- **Old `.conf` files** in `~/.config/hypr/hyprland/` are inactive: Hyprland 0.57 reads only `hyprland.lua`. They are kept for reference.
- After editing hyprland.lua: `Hyprland --verify-config -c ~/.config/hypr/hyprland.lua`.

## Known gaps

Not installed on the original machine, but referenced by the config (uncomment them in `packages/desktop-repo.txt` to get them): gnome-keyring, polkit-gnome (needed for GUI password prompts), gammastep, geoclue, ydotool. The `sweet-cursors` cursor theme is also missing, so the default cursor is used.

`davinci-resolve` (in `all-aur.txt`) needs its zip downloaded by hand from Blackmagic before the AUR build works.
