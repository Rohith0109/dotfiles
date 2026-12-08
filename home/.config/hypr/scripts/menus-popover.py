#!/usr/bin/env python3
"""macOS-style Wi-Fi, Bluetooth, Sound, Battery, Energy Mode and Keep Awake menus for the Waybar icons.

One resident GTK4 + layer-shell app with two drop-down menus. menu-popover.sh
toggles them over D-Bus (org.gtk.Actions.Activate "wifi"/"bt" with the pointer x),
so each menu opens instantly right under the icon that was clicked.

Wi-Fi:  on/off switch, current network, known + other networks (signal bars, lock),
        click to join (inline password field for new secured networks), Wi-Fi Settings…
BT:     on/off switch (unblocks rfkill first), paired devices, click to connect /
        disconnect, Bluetooth Settings…
Closes on Escape, focus loss, or another click on the same icon.
"""
import json
import os
import re
import subprocess
import sys

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("Gtk4LayerShell", "1.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Pango, Gtk4LayerShell as LS  # noqa: E402
try:
    gi.require_version("GioUnix", "2.0")
    from gi.repository import GioUnix  # noqa: E402
    DesktopAppInfo = GioUnix.DesktopAppInfo
except (ValueError, ImportError):
    DesktopAppInfo = Gio.DesktopAppInfo

APP_ID = "local.macos.Menus"
BAR_SPACE = 38
SHADOW_ROOM = 8
CARD_W = 300

CSS = """
window.menu-window { background: transparent; }
.menu {
  background-color: rgba(30, 30, 36, 0.34);
  background-image: radial-gradient(ellipse at 18% 0%, rgba(255, 255, 255, 0.13), transparent 55%),
                    linear-gradient(180deg, rgba(255, 255, 255, 0.17) 0%, rgba(255, 255, 255, 0.05) 34%, rgba(255, 255, 255, 0.01) 68%, rgba(0, 0, 0, 0.10) 100%);
  border: 1px solid rgba(255, 255, 255, 0.20);
  border-color: rgba(255, 255, 255, 0.26) rgba(255, 255, 255, 0.13) rgba(255, 255, 255, 0.07) rgba(255, 255, 255, 0.13);
  border-radius: 18px;
  backdrop-filter: blur(20px);   /* GTK >= 4.24: asks Hyprland to blur behind (ext-background-effect) */
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.50), inset 0 -1px 0 rgba(0, 0, 0, 0.30),
              inset 0 12px 18px -12px rgba(255, 255, 255, 0.12), inset 0 -12px 18px -12px rgba(0, 0, 0, 0.24),
              0 0 0 1px rgba(0, 0, 0, 0.28), 0 9px 20px -4px rgba(0, 0, 0, 0.28);
  padding: 6px;
  margin: 8px;
}
.menu * { font-family: "Inter", sans-serif; color: #f5f5f7; }
.menu .glyph, .menu .glyph * { font-family: "CaskaydiaCove NF", "Symbols Nerd Font", monospace; }
.m-header { padding: 6px 8px 6px 10px; }
.m-title { font-size: 13px; font-weight: 700; }
.m-header-val { font-size: 13px; font-weight: 500; color: rgba(235, 235, 245, 0.62); }
.m-info { padding: 0 10px 0 10px; }
.m-info label { font-size: 12px; color: rgba(235, 235, 245, 0.62); }
.m-info .m-info-strong { color: #f5f5f7; font-weight: 500; }
.m-section { font-size: 11px; font-weight: 600; color: rgba(235, 235, 245, 0.55); padding: 8px 10px 2px 10px; }
.m-sep { background: rgba(255, 255, 255, 0.12); min-height: 1px; margin: 5px 8px; }
.m-row {
  padding: 4px 8px; margin: 0; min-height: 34px;
  border-radius: 8px; border: none; box-shadow: none; background: transparent;
}
.m-row:hover { background: rgba(255, 255, 255, 0.10); }
.m-name { font-size: 13px; font-weight: 500; }
.m-detail { font-size: 11px; color: rgba(235, 235, 245, 0.55); }
.m-ico {
  min-width: 26px; min-height: 26px; border-radius: 100px;
  background: rgba(255, 255, 255, 0.14); font-size: 14px;
}
.m-ico.on { background: #0a84ff; }
.m-ico.on { color: #ffffff; }
.m-right { font-size: 13px; color: rgba(235, 235, 245, 0.62); }
.m-link { font-size: 13px; }
.m-empty { font-size: 12px; color: rgba(235, 235, 245, 0.55); padding: 6px 10px 8px 10px; }
.m-error { font-size: 11px; color: #ff6961; padding: 2px 10px 4px 10px; }
.m-warn { font-size: 12px; color: #ffd60a; padding: 4px 10px 6px 10px; }
.m-pw { padding: 2px 8px 8px 42px; }
.m-pw entry, .m-pw passwordentry {
  background: rgba(0, 0, 0, 0.22); border: 1px solid rgba(255, 255, 255, 0.16);
  border-radius: 7px; min-height: 28px; font-size: 13px; caret-color: #0a84ff;
}
.m-join {
  background: #0a84ff; border: none; box-shadow: none; border-radius: 7px;
  min-height: 28px; padding: 0 12px; font-size: 12px; font-weight: 600;
}
.m-join:hover { background: #3399ff; }
.menu switch { background: rgba(255, 255, 255, 0.18); border: none; border-radius: 100px; min-height: 22px; }
.menu switch:checked { background: #0a84ff; }
.menu switch slider { background: #ffffff; border-radius: 100px; min-width: 20px; min-height: 20px; margin: 1px; box-shadow: none; }
.m-volume { padding: 2px 10px 8px 6px; }
.m-mute { min-width: 28px; min-height: 28px; padding: 0; border: none; box-shadow: none;
  background: transparent; border-radius: 100px; font-size: 16px; }
.m-mute:hover { background: rgba(255, 255, 255, 0.10); }
.m-volume scale { padding: 0; margin: 0 0 0 4px; }
.m-volume scale trough { background: rgba(255, 255, 255, 0.16); border-radius: 100px; min-height: 22px; border: none; }
.m-volume scale highlight { background: #f5f5f7; border-radius: 100px; min-height: 22px; border: none; }
.m-volume scale slider { background: #ffffff; border-radius: 100px; min-width: 22px; min-height: 22px;
  margin: 0; border: none; box-shadow: 0 1px 4px rgba(0, 0, 0, 0.4); }
.m-volume.muted scale highlight { background: rgba(245, 245, 247, 0.35); }
.cc-tile {
  background: rgba(255, 255, 255, 0.08); border-radius: 14px; padding: 8px;
  border: 1px solid rgba(255, 255, 255, 0.10);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.14);
}
.cc-grid { padding: 2px; }
.cc-item { padding: 2px; border: none; box-shadow: none; background: transparent; border-radius: 10px; min-height: 0; }
.cc-item:hover { background: rgba(255, 255, 255, 0.08); }
.cc-ico {
  min-width: 28px; min-height: 28px; padding: 0; border: none; box-shadow: none;
  border-radius: 100px; background: rgba(255, 255, 255, 0.16); font-size: 14px;
}
.cc-ico:hover { background: rgba(255, 255, 255, 0.24); }
.cc-ico.on { background: #0a84ff; color: #ffffff; }
.cc-ico.on:hover { background: #3399ff; }
.cc-name { font-size: 12px; font-weight: 600; }
.cc-sub { font-size: 11px; color: rgba(235, 235, 245, 0.62); }
.cc-label { font-size: 12px; font-weight: 600; padding: 0 2px 6px 2px; }
.cc-slider-glyph { font-size: 14px; color: rgba(235, 235, 245, 0.75); min-width: 22px; }
.cc-tile scale { padding: 0; margin: 0; }
.cc-tile scale trough { background: rgba(255, 255, 255, 0.16); border-radius: 100px; min-height: 22px; border: none; }
.cc-tile scale highlight { background: #f5f5f7; border-radius: 100px; min-height: 22px; border: none; }
.cc-tile scale slider { background: #ffffff; border-radius: 100px; min-width: 22px; min-height: 22px;
  margin: 0; border: none; box-shadow: 0 1px 4px rgba(0, 0, 0, 0.4); }
.cc-media-btn { min-width: 30px; min-height: 30px; padding: 0; border: none; box-shadow: none;
  background: transparent; border-radius: 100px; font-size: 16px; }
.cc-media-btn:hover { background: rgba(255, 255, 255, 0.12); }
.cc-round { min-width: 40px; min-height: 40px; padding: 0; border: none; box-shadow: none;
  border-radius: 100px; background: rgba(255, 255, 255, 0.10); font-size: 16px; }
.cc-round:hover { background: rgba(255, 255, 255, 0.20); }
scrolledwindow.m-list { background: transparent; }
.m-list > viewport > box { margin-right: 8px; }  /* keep icons clear of the scrollbar */

/* macOS-style overlay scrollbar: no track or arrows, thin rounded thumb */
.menu scrollbar { background: transparent; border: none; box-shadow: none; }
.menu scrollbar button { min-width: 0; min-height: 0; padding: 0; margin: 0; border: none; background: none; opacity: 0; }
.menu scrollbar slider {
  min-width: 5px; min-height: 30px; margin: 3px 2px;
  border: none; border-radius: 100px; background: rgba(255, 255, 255, 0.32);
}
.menu scrollbar.overlay-indicator:not(.hovering) slider { min-width: 4px; background: rgba(255, 255, 255, 0.26); }
.menu scrollbar:hover slider, .menu scrollbar.dragging slider { min-width: 7px; background: rgba(255, 255, 255, 0.50); }
"""

WIFI_BARS = ["󰤟", "󰤢", "󰤥", "󰤨"]   # weak … full
LOCK = "󰌾"
CHECK = "󰄬"
BT_ICONS = {
    "audio-headset": "󰋋", "audio-headphones": "󰋋", "audio-card": "󰓃",
    "input-mouse": "󰍽", "input-keyboard": "󰌌", "input-gaming": "󰊴", "input-tablet": "󰓶",
    "phone": "󰏲", "computer": "󰟀", "video-display": "󰍹", "camera-video": "󰄀",
}
BT_DEFAULT = "󰂯"


def run(argv, done=None, stdin=None):
    """Run argv without blocking the UI; done(ok, stdout, stderr)."""
    flags = Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_PIPE
    if stdin is not None:
        flags |= Gio.SubprocessFlags.STDIN_PIPE
    try:
        proc = Gio.Subprocess.new(argv, flags)
    except GLib.Error as e:
        if done:
            done(False, "", str(e))
        return

    def finished(p, res):
        try:
            _, out, err = p.communicate_utf8_finish(res)
            ok = p.get_successful()
        except GLib.Error as e:
            out, err, ok = "", str(e), False
        if done:
            done(ok, out or "", err or "")

    proc.communicate_utf8_async(stdin, None, finished)


def split_terse(line):
    """nmcli -t output: fields split on ':' with '\\:' escaped."""
    return [f.replace("\\:", ":").replace("\\\\", "\\") for f in re.split(r"(?<!\\):", line)]


def label(text, *classes, xalign=0.0, hexpand=False, wrap=False):
    lbl = Gtk.Label(label=text, xalign=xalign, hexpand=hexpand)
    # Cap every label's *requested* width so text never widens the menu: the card is a
    # fixed CARD_W and labels fill it (messages wrap, names truncate with …).
    lbl.set_max_width_chars(10)
    if wrap or "m-empty" in classes or "m-error" in classes or "m-warn" in classes:
        lbl.set_wrap(True)
        lbl.set_natural_wrap_mode(Gtk.NaturalWrapMode.WORD)
    else:
        lbl.set_ellipsize(Pango.EllipsizeMode.END)
    for c in classes:
        lbl.add_css_class(c)
    return lbl


def icon_bubble(glyph, on):
    lbl = Gtk.Label(label=glyph, halign=Gtk.Align.START, valign=Gtk.Align.CENTER,
                    hexpand=False, justify=Gtk.Justification.CENTER)
    lbl.add_css_class("m-ico")
    lbl.add_css_class("glyph")
    if on:
        lbl.add_css_class("on")
    return lbl


class MenuWindow(Gtk.ApplicationWindow):
    title = ""
    show_header = True
    has_switch = True
    card_w = CARD_W
    settings_label = None
    settings_cmd = None
    tick_ms = 4000

    def build_top(self):
        """Widgets between the header and the scrolling list (e.g. a slider)."""
        return None

    def __init__(self, app):
        super().__init__(application=app)
        self.app = app
        self.add_css_class("menu-window")
        self.set_decorated(False)
        self.set_resizable(False)
        LS.init_for_window(self)
        LS.set_namespace(self, "macos-menu")
        LS.set_layer(self, LS.Layer.OVERLAY)
        LS.set_anchor(self, LS.Edge.TOP, True)
        LS.set_anchor(self, LS.Edge.LEFT, True)
        LS.set_margin(self, LS.Edge.TOP, BAR_SPACE - SHADOW_ROOM)
        LS.set_keyboard_mode(self, LS.KeyboardMode.ON_DEMAND)
        LS.set_exclusive_zone(self, -1)

        self._was_active = False
        self._syncing = False
        self._timer = 0
        self.focus_hidden_at = 0.0   # when focus loss last closed us (see App.toggle)

        self.card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.card.add_css_class("menu")
        self.card.set_size_request(self.card_w, -1)
        self.card.set_hexpand(False)
        self.card.set_halign(Gtk.Align.START)
        self.set_child(self.card)

        header = Gtk.Box(spacing=8, visible=self.show_header)
        header.add_css_class("m-header")
        header.append(label(self.title, "m-title", hexpand=True))
        self.switch = Gtk.Switch(valign=Gtk.Align.CENTER)
        self.switch.connect("notify::active", self._on_switch)
        self.header_val = label("", "m-header-val")
        if self.has_switch:
            header.append(self.switch)
        else:
            header.append(self.header_val)
        self.card.append(header)
        top = self.build_top()
        if top is not None:
            self.card.append(top)
        elif self.show_header:
            self.card.append(self._sep())

        self.body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        scroller = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER,
                                      propagate_natural_height=True, max_content_height=420)
        scroller.add_css_class("m-list")
        scroller.set_child(self.body)
        scroller.set_visible(self.show_header)   # Control Centre has no list
        self.card.append(scroller)

        if self.settings_cmd and GLib.find_program_in_path(self.settings_cmd[0]):
            self.card.append(self._sep())
            settings = Gtk.Button()
            settings.add_css_class("m-row")
            settings.set_child(label(self.settings_label, "m-link"))
            settings.connect("clicked", self._open_settings)
            self.card.append(settings)

        keys = Gtk.EventControllerKey()
        keys.connect("key-pressed", self._on_key)
        self.add_controller(keys)
        self.connect("notify::is-active", self._on_active)

    # ---------- shared ----------
    @staticmethod
    def _sep():
        s = Gtk.Box()
        s.add_css_class("m-sep")
        return s

    def clear_body(self):
        child = self.body.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            self.body.remove(child)
            child = nxt

    def row(self, glyph, on, name, detail=None, right=None, cb=None):
        btn = Gtk.Button()
        btn.add_css_class("m-row")
        btn.set_focus_on_click(False)
        box = Gtk.Box(spacing=10)
        box.append(icon_bubble(glyph, on))
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, valign=Gtk.Align.CENTER, hexpand=True)
        text.append(label(name, "m-name"))
        if detail:
            text.append(label(detail, "m-detail"))
        box.append(text)
        if right:
            r = label(right, "m-right", "glyph")
            r.set_ellipsize(Pango.EllipsizeMode.NONE)
            box.append(r)
        btn.set_child(box)
        if cb:
            btn.connect("clicked", lambda *_: cb())
        return btn

    def set_switch(self, active):
        self._syncing = True
        self.switch.set_active(active)
        self._syncing = False

    def _on_switch(self, sw, _p):
        if not self._syncing:
            self.toggle_power(sw.get_active())

    def _open_settings(self, *_):
        self.set_visible(False)
        run(["uwsm", "app", "--"] + self.settings_cmd)

    def place(self, x):
        """Put the card under pointer x on the focused monitor."""
        try:
            mons = json.loads(subprocess.run(["hyprctl", "-j", "monitors"], capture_output=True,
                                             text=True, timeout=1).stdout)
            mon = next((m for m in mons if m.get("focused")), mons[0])
        except Exception:
            mon = {"name": None, "x": 0, "width": 1920, "scale": 1}
        width = int(mon["width"] / mon.get("scale", 1))
        rel = x - mon.get("x", 0)
        total = self.card_w   # layer width; the card sits SHADOW_ROOM inside it
        left = int(min(max(rel - total / 2, 0), width - total))
        LS.set_margin(self, LS.Edge.LEFT, left)
        display = Gdk.Display.get_default()
        monitors = display.get_monitors()
        for i in range(monitors.get_n_items()):
            gm = monitors.get_item(i)
            if gm.get_connector() == mon.get("name"):
                LS.set_monitor(self, gm)
                break

    def open_at(self, x):
        self.place(x)
        self._was_active = False
        self.on_open()
        self.present()
        if not self._timer:
            self._timer = GLib.timeout_add(self.tick_ms, self._tick)

    def hide_menu(self):
        self.set_visible(False)

    def _tick(self):
        if not self.get_visible():
            self._timer = 0
            return False
        self.refresh()
        return True

    def _on_active(self, *_):
        if os.environ.get("MENUS_DEBUG"):
            print(f"  {self.title}: is-active={self.is_active()} visible={self.get_visible()} "
                  f"was_active={self._was_active}", file=sys.stderr, flush=True)
        if self.is_active():
            self._was_active = True
        elif self._was_active and self.get_visible():
            self.focus_hidden_at = GLib.get_monotonic_time() / 1e6
            self.set_visible(False)

    def _on_key(self, _c, keyval, _code, _state):
        if keyval == Gdk.KEY_Escape:
            self.set_visible(False)
            return True
        return False


class WifiMenu(MenuWindow):
    title = "Wi-Fi"
    settings_label = "Wi-Fi Settings…"
    settings_cmd = ["nm-connection-editor"]

    def __init__(self, app):
        super().__init__(app)
        self.networks = []        # [{ssid, signal, secure, active}]
        self.known = set()
        self.enabled = True
        self.busy = {}            # ssid -> "Connecting…"
        self.pw_for = None
        self.error = {}           # ssid -> message

    def on_open(self):
        self.pw_for, self.error = None, {}
        self.refresh(rescan=True)
        self.render()

    def refresh(self, rescan=False):
        run(["nmcli", "radio", "wifi"], self._got_radio)
        run(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"], self._got_known)
        run(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list",
             "--rescan", "no"], self._got_list)
        if rescan:
            run(["nmcli", "device", "wifi", "rescan"],
                lambda *_: GLib.timeout_add(2500, lambda: (self.refresh(), False)[1]))

    def _got_radio(self, ok, out, _err):
        self.enabled = out.strip() == "enabled"
        self.set_switch(self.enabled)
        self.render()

    def _got_known(self, ok, out, _err):
        self.known = {split_terse(l)[0] for l in out.splitlines()
                      if l.endswith(":802-11-wireless")}
        self.render()

    def _got_list(self, ok, out, _err):
        best = {}
        for line in out.splitlines():
            f = split_terse(line)
            if len(f) < 4 or not f[1]:
                continue
            ssid, sig = f[1], int(f[2] or 0)
            cur = best.get(ssid)
            active = f[0] == "*" or bool(cur and cur["active"])
            if cur is None or sig > cur["signal"]:
                best[ssid] = {"ssid": ssid, "signal": sig,
                              "secure": f[3] not in ("", "--"), "active": active}
            elif active:
                cur["active"] = True
        self.networks = sorted(best.values(), key=lambda n: (-n["active"], -n["signal"]))
        for n in self.networks:
            if n["active"]:
                self.busy.pop(n["ssid"], None)
        self.render()

    def toggle_power(self, on):
        self.enabled = on
        run(["nmcli", "radio", "wifi", "on" if on else "off"],
            lambda *_: GLib.timeout_add(1500, lambda: (self.refresh(rescan=on), False)[1]))
        self.render()

    # ---------- actions ----------
    def click(self, net):
        ssid = net["ssid"]
        if net["active"]:
            return
        self.error.pop(ssid, None)
        if ssid in self.known:
            self.connect_known(ssid)
        elif net["secure"]:
            self.pw_for = None if self.pw_for == ssid else ssid
            self.render()
        else:
            self.join(ssid, None)

    def connect_known(self, ssid):
        self.busy[ssid] = "Connecting…"
        self.render()
        run(["nmcli", "connection", "up", "id", ssid], lambda ok, o, e: self._joined(ssid, ok, e))

    def join(self, ssid, password):
        self.busy[ssid] = "Joining…"
        self.pw_for = None
        self.render()
        if password is None:
            run(["nmcli", "device", "wifi", "connect", ssid],
                lambda ok, o, e: self._joined(ssid, ok, e))
        else:  # password via stdin (--ask) so it never shows up in the process list
            run(["nmcli", "--ask", "device", "wifi", "connect", ssid],
                lambda ok, o, e: self._joined(ssid, ok, e), stdin=password + "\n")

    def _joined(self, ssid, ok, err):
        self.busy.pop(ssid, None)
        if not ok:
            msg = "Couldn't join. Check the password and try again." \
                if re.search(r"secrets|password|802-1x|psk", err, re.I) else "Couldn't join this network."
            self.error[ssid] = msg
            if ssid not in self.known:
                # don't leave a half-made profile behind
                run(["nmcli", "connection", "delete", "id", ssid])
                self.pw_for = ssid
        self.refresh()

    # ---------- drawing ----------
    def render(self):
        self.clear_body()
        if not self.enabled:
            self.body.append(label("Wi-Fi is off.", "m-empty"))
            return
        if not self.networks:
            self.body.append(label("Looking for networks…", "m-empty"))
            return
        current = [n for n in self.networks if n["active"]]
        known = [n for n in self.networks if not n["active"] and n["ssid"] in self.known]
        other = [n for n in self.networks if not n["active"] and n["ssid"] not in self.known]
        for n in current:
            self._net_row(n, detail="Connected")
        if known:
            self.body.append(label("Known Networks", "m-section"))
            for n in known:
                self._net_row(n)
        if other:
            self.body.append(label("Other Networks", "m-section"))
            for n in other:
                self._net_row(n)

    def _net_row(self, n, detail=None):
        bars = WIFI_BARS[min(3, n["signal"] // 25)]
        detail = self.busy.get(n["ssid"], detail)
        right = (LOCK + " " if n["secure"] else "") + (CHECK if n["active"] else "")
        self.body.append(self.row(bars, n["active"], n["ssid"], detail, right.strip() or None,
                                  lambda n=n: self.click(n)))
        if n["ssid"] in self.error:
            self.body.append(label(self.error[n["ssid"]], "m-error"))
        if self.pw_for == n["ssid"]:
            box = Gtk.Box(spacing=6)
            box.add_css_class("m-pw")
            entry = Gtk.PasswordEntry(hexpand=True, show_peek_icon=True,
                                      placeholder_text="Password")
            join = Gtk.Button(label="Join")
            join.add_css_class("m-join")

            def go(*_):
                pw = entry.get_text()
                if pw:
                    self.join(n["ssid"], pw)
            entry.connect("activate", go)
            join.connect("clicked", go)
            box.append(entry)
            box.append(join)
            self.body.append(box)
            GLib.idle_add(lambda: (entry.grab_focus(), False)[1])


class BluetoothMenu(MenuWindow):
    title = "Bluetooth"
    settings_label = "Bluetooth Settings…"
    settings_cmd = [os.path.expanduser("~/.config/hypr/scripts/bt-settings.sh")]

    # one shell call: power state, then "mac|name|icon|connected" per paired device
    PROBE = r"""
    if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then echo POWER=on; else echo POWER=off; fi
    bluetoothctl devices Paired 2>/dev/null | while read -r _ mac name; do
        info=$(bluetoothctl info "$mac" 2>/dev/null)
        icon=$(printf '%s\n' "$info" | sed -n 's/^\s*Icon: //p')
        conn=$(printf '%s\n' "$info" | sed -n 's/^\s*Connected: //p')
        printf '%s|%s|%s|%s\n' "$mac" "$name" "$icon" "$conn"
    done
    """
    POWER_ON = r"""
    rfkill unblock bluetooth
    for i in $(seq 1 40); do bluetoothctl show >/dev/null 2>&1 && break; sleep 0.25; done
    bluetoothctl power on
    """

    def __init__(self, app):
        super().__init__(app)
        self.powered = False
        self.devices = []
        self.busy = {}
        self.switching = False

    def on_open(self):
        self.refresh()
        self.render()

    def refresh(self):
        run(["sh", "-c", self.PROBE], self._got)

    def _got(self, ok, out, _err):
        devs = []
        for line in out.splitlines():
            if line.startswith("POWER="):
                if not self.switching:
                    self.powered = line == "POWER=on"
                continue
            parts = line.split("|")
            if len(parts) == 4:
                devs.append({"mac": parts[0], "name": parts[1] or parts[0],
                             "icon": parts[2], "connected": parts[3] == "yes"})
        devs.sort(key=lambda d: (not d["connected"], d["name"].lower()))
        self.devices = devs
        if not self.switching:
            self.set_switch(self.powered)
        self.render()

    def toggle_power(self, on):
        self.switching, self.powered = True, on
        self.render()
        argv = ["sh", "-c", self.POWER_ON] if on else ["bluetoothctl", "power", "off"]

        def done(*_):
            self.switching = False
            self.refresh()
        run(argv, done)

    def click(self, d):
        mac = d["mac"]
        if mac in self.busy:
            return
        self.busy[mac] = "Disconnecting…" if d["connected"] else "Connecting…"
        self.render()

        def done(ok, _o, _e):
            self.busy.pop(mac, None)
            if not ok:
                self.busy[mac] = "Couldn't connect"
                GLib.timeout_add_seconds(3, lambda: (self.busy.pop(mac, None), self.render(), False)[2])
            self.refresh()
        run(["bluetoothctl", "disconnect" if d["connected"] else "connect", mac], done)

    def render(self):
        self.clear_body()
        if self.switching:
            self.body.append(label("Turning Bluetooth on…" if self.powered else "Turning Bluetooth off…",
                                   "m-empty"))
            return
        if not self.powered:
            self.body.append(label("Bluetooth is off.", "m-empty"))
            return
        if not self.devices:
            self.body.append(label("No paired devices. Pair one in Bluetooth Settings.", "m-empty"))
            return
        self.body.append(label("My Devices", "m-section"))
        for d in self.devices:
            detail = self.busy.get(d["mac"], "Connected" if d["connected"] else None)
            self.body.append(self.row(BT_ICONS.get(d["icon"], BT_DEFAULT), d["connected"],
                                      d["name"], detail, None, lambda d=d: self.click(d)))


class SoundMenu(MenuWindow):
    title = "Sound"
    has_switch = False
    settings_label = "Sound Settings…"
    settings_cmd = ["pavucontrol"]
    tick_ms = 1000   # follow the volume keys while open

    PROBE = "printf 'DEFAULT=%s\\n' \"$(pactl get-default-sink)\"; pactl -f json list sinks"
    OUT_ICONS = {"headphone": "󰋋", "headset": "󰋋", "hdmi": "󰡁", "bluetooth": "󰂰", "speaker": "󰓃"}
    LEVEL_ICONS = ["󰕿", "󰖀", "󰕾"]
    MUTED = "󰝟"

    def __init__(self, app):
        self.sinks, self.default, self.volume, self.muted = [], None, 0, False
        self._pending = None
        super().__init__(app)

    def build_top(self):
        row = Gtk.Box(spacing=4)
        row.add_css_class("m-volume")
        self.mute_btn = Gtk.Button(label=self.LEVEL_ICONS[-1])
        self.mute_btn.add_css_class("m-mute")
        self.mute_btn.add_css_class("glyph")
        self.mute_btn.set_focus_on_click(False)
        self.mute_btn.connect("clicked", lambda *_: self._toggle_mute())
        self.scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
        self.scale.set_draw_value(False)
        self.scale.set_hexpand(True)
        self.scale.connect("value-changed", self._on_scale)
        row.append(self.mute_btn)
        row.append(self.scale)
        self.vol_row = row
        return row

    def on_open(self):
        self.refresh()
        self.render()

    def refresh(self):
        run(["sh", "-c", self.PROBE], self._got)

    @staticmethod
    def _nice(sink):
        props = sink.get("properties", {})
        if props.get("device.bus") == "bluetooth":
            return sink.get("description") or sink["name"]
        port = next((p for p in sink.get("ports", []) if p["name"] == sink.get("active_port")), None)
        name = (port or {}).get("description") or sink.get("description") or sink["name"]
        return re.sub(r"\s+Output$", "", name)

    def _glyph(self, sink):
        props = sink.get("properties", {})
        hay = " ".join([props.get("device.bus", ""), props.get("device.form_factor", ""),
                        sink.get("active_port") or "", sink["name"]]).lower()
        for key, glyph in self.OUT_ICONS.items():
            if key in hay:
                return glyph
        return self.OUT_ICONS["speaker"]

    def _got(self, ok, out, _err):
        first, _, rest = out.partition("\n")
        self.default = first.removeprefix("DEFAULT=").strip()
        try:
            sinks = json.loads(rest or "[]")
        except ValueError:
            return
        shown = []
        for sk in sinks:
            port = next((p for p in sk.get("ports", []) if p["name"] == sk.get("active_port")), None)
            unplugged = port is not None and port.get("availability") == "not available"
            if unplugged and sk["name"] != self.default:
                continue          # e.g. HDMI outputs with nothing connected
            shown.append(sk)
            if sk["name"] == self.default:
                vols = [int(v["value_percent"].rstrip("%")) for v in sk.get("volume", {}).values()]
                self.volume = max(vols) if vols else 0
                self.muted = bool(sk.get("mute"))
        self.sinks = shown
        self._sync_slider()
        self.render()

    def _sync_slider(self):
        if self._pending is None:     # don't fight the user while dragging
            self._syncing = True
            self.scale.set_value(min(self.volume, 100))
            self._syncing = False
        self.mute_btn.set_label(self.MUTED if self.muted or self.volume == 0
                                else self.LEVEL_ICONS[min(2, self.volume // 34)])
        (self.vol_row.add_css_class if self.muted else self.vol_row.remove_css_class)("muted")

    def _on_scale(self, scale):
        if self._syncing:
            return
        first = self._pending is None
        self._pending = int(scale.get_value())
        if first:
            GLib.timeout_add(40, self._flush_volume)

    def _flush_volume(self):
        v, self._pending = self._pending, None
        if v is None:
            return False
        self.volume = v
        if self.muted:
            self.muted = False
            run(["pactl", "set-sink-mute", "@DEFAULT_SINK@", "0"])
        run(["pactl", "set-sink-volume", "@DEFAULT_SINK@", f"{v}%"])
        self._sync_slider()
        return False

    def _toggle_mute(self):
        self.muted = not self.muted
        self._sync_slider()
        run(["pactl", "set-sink-mute", "@DEFAULT_SINK@", "toggle"], lambda *_: self.refresh())

    def pick(self, sink):
        if sink["name"] == self.default:
            return
        self.default = sink["name"]
        self.render()
        run(["pactl", "set-default-sink", sink["name"]], lambda *_: self.refresh())

    def render(self):
        self.clear_body()
        if not self.sinks:
            self.body.append(label("No output devices.", "m-empty"))
            return
        self.body.append(label("Output", "m-section"))
        for sk in self.sinks:
            on = sk["name"] == self.default
            self.body.append(self.row(self._glyph(sk), on, self._nice(sk), None,
                                      CHECK if on else None, lambda sk=sk: self.pick(sk)))


class BatteryMenu(MenuWindow):
    title = "Battery"
    has_switch = False
    tick_ms = 3000

    PROBE = r"""
    upower -i "$(upower -e | grep -m1 BAT)" 2>/dev/null
    echo "@@PROFILE=$(powerprofilesctl get 2>/dev/null)"
    echo "@@PROFILES=$(powerprofilesctl list 2>/dev/null | sed -n 's/^[ *]*\([a-z-]*\):$/\1/p' | tr '\n' ' ')"
    echo "@@TOP"
    top -b -n 2 -d 1 -o %CPU -w 512 -u "$(id -un)" | awk '/^top -/{n++} n==2 && $1 ~ /^[0-9]+$/ {print $1, $9}'
    """
    MODES = [("power-saver", "󰌪", "Low Power", "Slower, saves battery"),
             ("balanced", "󰾅", "Balanced", None),
             ("performance", "󰓅", "High Performance", "Faster, uses more power")]
    THRESHOLD = 8.0   # % CPU per app

    def __init__(self, app):
        self.info, self.profile, self.profiles, self.apps = {}, None, [], None
        self._probing = False
        super().__init__(app)

    def build_top(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        info = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        info.add_css_class("m-info")
        self.source_lbl = label("", "m-info-strong")
        self.time_lbl = label("")
        self.health_lbl = label("")
        for w in (self.source_lbl, self.time_lbl, self.health_lbl):
            info.append(w)
        box.append(info)
        box.append(self._sep())
        return box

    def on_open(self):
        self.apps = None
        self.refresh()
        self.render()

    def refresh(self):
        if not self._probing:
            self._probing = True
            run(["sh", "-c", self.PROBE], self._got)

    # ---------- parsing ----------
    @staticmethod
    def _duration(text):
        """'2.3 hours' / '45.2 minutes' / '27 seconds' -> '2:18'"""
        try:
            val, unit = text.split()
            mins = float(val) * {"hours": 60, "minutes": 1, "seconds": 1 / 60}.get(unit, 0)
        except ValueError:
            return None
        if mins < 1:
            return None
        return f"{int(mins // 60)}:{int(mins % 60):02d}"

    @staticmethod
    def _app_name(pid):
        try:
            unit = open(f"/proc/{pid}/cgroup").read().strip().rsplit("/", 1)[-1]
            comm = open(f"/proc/{pid}/comm").read().strip()
        except OSError:
            return None
        if unit.startswith("app-"):
            ident = unit[4:].replace("\\x2d", "-")
            ident = re.sub(r"^(Hyprland|hyprland|uwsm)-", "", ident)
            ident = re.sub(r"(@.*)?\.(scope|service)$", "", ident)
            ident = re.sub(r"-[0-9a-f]{4,}$", "", ident)
            for cand in (ident, ident.lower()):
                try:
                    info = DesktopAppInfo.new(cand + ".desktop")
                except TypeError:
                    info = None
                if info:
                    return info.get_name()
            return ident.rsplit(".", 1)[-1].replace("-", " ").title()
        return comm

    def _got(self, ok, out, _err):
        self._probing = False
        info, top, in_top = {}, {}, False
        for line in out.splitlines():
            if line.startswith("@@PROFILE="):
                self.profile = line.split("=", 1)[1].strip() or None
            elif line.startswith("@@PROFILES="):
                self.profiles = line.split("=", 1)[1].split()
            elif line == "@@TOP":
                in_top = True
            elif in_top:
                pid, cpu = line.split()
                try:
                    top[pid] = float(cpu.replace(",", "."))
                except ValueError:
                    pass
            elif ":" in line:
                k, v = line.split(":", 1)
                info[k.strip()] = v.strip()
        self.info = info
        per_app = {}
        for pid, cpu in top.items():
            if cpu <= 0.5:
                continue
            name = self._app_name(pid)
            if name:
                per_app[name] = per_app.get(name, 0.0) + cpu
        self.apps = sorted((n for n, c in per_app.items() if c >= self.THRESHOLD),
                           key=lambda n: -per_app[n])[:5]
        self._update_info()
        self.render()

    def _update_info(self):
        i = self.info
        pct = i.get("percentage", "").replace("%", "").split(".")[0]
        self.header_val.set_label(f"{pct}%" if pct else "")
        state = i.get("state", "")
        on_ac = state in ("charging", "fully-charged", "pending-charge")
        self.source_lbl.set_label("Power Source: " + ("Power Adapter" if on_ac else "Battery"))
        if state == "fully-charged" or (on_ac and pct == "100"):
            t = "Fully Charged"
        elif state == "pending-charge":
            t = "Not Charging"
        elif state == "charging":
            d = self._duration(i.get("time to full", ""))
            t = f"{d} until full" if d else "Charging"
        else:
            d = self._duration(i.get("time to empty", ""))
            t = f"{d} remaining" if d else "Calculating time remaining…"
        self.time_lbl.set_label(t)
        try:
            health = float(i["energy-full"].split()[0]) / float(i["energy-full-design"].split()[0]) * 100
            cond = "Normal" if health >= 80 else "Service Recommended"
            self.health_lbl.set_label(f"Condition: {cond} ({min(100, round(health))}% capacity)")
        except (KeyError, ValueError, ZeroDivisionError):
            self.health_lbl.set_label("")

    # ---------- actions ----------
    def set_mode(self, mode):
        if mode == self.profile:
            return
        self.profile = mode
        self.render()
        run(["powerprofilesctl", "set", mode], lambda *_: self.refresh())

    def render(self):
        self.clear_body()
        modes = [m for m in self.MODES if not self.profiles or m[0] in self.profiles]
        if modes:
            self.body.append(label("Energy Mode", "m-section"))
            for key, glyph, name, detail in modes:
                on = key == self.profile
                self.body.append(self.row(glyph, on, name, detail, CHECK if on else None,
                                          lambda k=key: self.set_mode(k)))
        self.body.append(self._sep())
        self.body.append(label("Using Significant Energy", "m-section"))
        if self.apps is None:
            self.body.append(label("Checking…", "m-empty"))
        elif not self.apps:
            self.body.append(label("No Apps Using Significant Energy", "m-empty"))
        else:
            for name in self.apps:
                lbl = label(name, "m-name")
                lbl.set_margin_start(10)
                lbl.set_margin_top(5)
                lbl.set_margin_bottom(5)
                self.body.append(lbl)


class PowerMenu(MenuWindow):
    title = "Energy Mode"
    has_switch = False
    tick_ms = 3000

    PROBE = r"""
    echo "@@PROFILE=$(powerprofilesctl get 2>/dev/null)"
    echo "@@AC=$(cat /sys/class/power_supply/A*/online 2>/dev/null | head -1)"
    powerprofilesctl list 2>/dev/null
    """
    MODES = [("power-saver", "󰌪", "Low Power", "Slower, longer battery life"),
             ("balanced", "󰗑", "Balanced", "Best for everyday use"),
             ("performance", "󱐋", "High Performance", "Fastest, more heat and fan noise")]
    NAMES = {k: n for k, _g, n, _d in MODES}

    def __init__(self, app):
        self.profile, self.profiles, self.on_ac, self.degraded = None, [], False, None
        super().__init__(app)

    def on_open(self):
        self.refresh()
        self.render()

    def refresh(self):
        run(["sh", "-c", self.PROBE], self._got)

    def _got(self, ok, out, _err):
        profiles, current, degraded = [], None, None
        for line in out.splitlines():
            if line.startswith("@@PROFILE="):
                self.profile = line.split("=", 1)[1].strip() or None
            elif line.startswith("@@AC="):
                self.on_ac = line.split("=", 1)[1].strip() == "1"
            else:
                m = re.match(r"^[ *]*([a-z-]+):$", line)
                if m:
                    current = m.group(1)
                    profiles.append(current)
                else:
                    d = re.match(r"^\s*Degraded:\s*(.+)$", line)
                    if d and current == "performance" and d.group(1).strip() != "no":
                        degraded = d.group(1).strip()
        self.profiles, self.degraded = profiles, degraded
        self.header_val.set_label(self.NAMES.get(self.profile, self.profile or ""))
        self.render()

    def set_mode(self, mode):
        if mode == self.profile:
            return
        self.profile = mode
        self.header_val.set_label(self.NAMES.get(mode, mode))
        self.render()
        run(["powerprofilesctl", "set", mode], lambda *_: self.refresh())

    def render(self):
        self.clear_body()
        modes = [m for m in self.MODES if not self.profiles or m[0] in self.profiles]
        for key, glyph, name, detail in modes:
            on = key == self.profile
            if key == "performance" and self.degraded:
                reason = {"lap-detected": "limited: laptop is on your lap",
                          "high-operating-temperature": "limited: running hot"}.get(
                    self.degraded, "limited right now")
                detail = f"{detail} ({reason})"
            self.body.append(self.row(glyph, on, name, detail, CHECK if on else None,
                                      lambda k=key: self.set_mode(k)))
        if self.profile == "power-saver" and self.on_ac:
            self.body.append(label("You're plugged in. Low Power slows things down; "
                                   "Balanced is usually better on the charger.", "m-warn"))


class KeepAwakeMenu(MenuWindow):
    title = "Keep Awake"
    tick_ms = 5000
    SCRIPT = os.path.expanduser("~/.config/hypr/scripts/keep-awake.sh")
    CHOICES = [(30, "30 Minutes"), (60, "1 Hour"), (120, "2 Hours"), (300, "5 Hours"),
               (0, "Until Turned Off")]

    def __init__(self, app):
        self.on, self.until, self.choice = False, 0, None
        super().__init__(app)

    def build_top(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        info = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        info.add_css_class("m-info")
        self.state_lbl = label("", "m-info-strong")
        self.note_lbl = label("", wrap=True)
        info.append(self.state_lbl)
        info.append(self.note_lbl)
        box.append(info)
        box.append(self._sep())
        return box

    def on_open(self):
        self.refresh()
        self.render()

    def refresh(self):
        run([self.SCRIPT, "info"], self._got)

    def _got(self, ok, out, _err):
        parts = out.split()
        self.on = bool(parts) and parts[0] == "on"
        self.until = int(parts[1]) if self.on and len(parts) > 1 and parts[1].isdigit() else 0
        if not self.on:
            self.choice = None
        elif self.until == 0:
            self.choice = 0          # indefinite
        elif self.choice in (None, 0):
            self.choice = -1         # timed, started elsewhere: status line shows the end time
        self.set_switch(self.on)
        self.render()

    def _status(self):
        if not self.on:
            return "Off", "Normal settings: the screen dims, locks, then sleeps when idle."
        if self.until == 0:
            return "On until you turn it off", "Screen won't dim, lock or sleep."
        left = max(0, self.until - int(GLib.get_real_time() / 1e6))
        h, m = divmod((left + 59) // 60, 60)
        end = GLib.DateTime.new_from_unix_local(self.until).format("%-I:%M %p")
        rem = (f"{h} h {m} min left" if m else f"{h} h left") if h else f"{m} min left"
        return f"On until {end}", f"{rem}. Screen won't dim, lock or sleep."

    def toggle_power(self, on):
        self.start(0 if on else None)

    def start(self, minutes):
        """minutes: None = off, 0 = until turned off, N = for N minutes."""
        if minutes is None:
            self.on, self.choice = False, None
            argv = [self.SCRIPT, "off"]
        else:
            self.on, self.choice = True, minutes
            self.until = 0 if minutes == 0 else int(GLib.get_real_time() / 1e6) + minutes * 60
            argv = [self.SCRIPT, "on"] + ([str(minutes)] if minutes else [])
        self.set_switch(self.on)
        self.render()
        run(argv, lambda *_: self.refresh())

    def render(self):
        state, note = self._status()
        self.state_lbl.set_label(state)
        self.note_lbl.set_label(note)
        self.clear_body()
        self.body.append(label("Keep Awake For", "m-section"))
        for minutes, name in self.CHOICES:
            on = self.on and self.choice == minutes
            glyph = "󰔟" if minutes else "󰅶"
            self.body.append(self.row(glyph, on, name, None, CHECK if on else None,
                                      lambda m=minutes: self.start(None if (self.on and self.choice == m) else m)))


class ThrottledScale:
    """Slider that pushes its value through cb(int) at most every 40 ms and
    ignores programmatic updates (set())."""

    def __init__(self, cb):
        self.cb, self.pending, self.syncing = cb, None, False
        self.widget = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
        self.widget.set_draw_value(False)
        self.widget.set_hexpand(True)
        self.widget.connect("value-changed", self._changed)

    def set(self, v):
        if self.pending is None:
            self.syncing = True
            self.widget.set_value(v)
            self.syncing = False

    def _changed(self, w):
        if self.syncing:
            return
        first = self.pending is None
        self.pending = int(w.get_value())
        if first:
            GLib.timeout_add(40, self._flush)

    def _flush(self):
        v, self.pending = self.pending, None
        if v is not None:
            self.cb(v)
        return False


class ControlCentreMenu(MenuWindow):
    """macOS Control Centre: tiles + sliders + now playing. Icon = toggle, name = details."""
    title = "Control Centre"
    show_header = False
    has_switch = False
    card_w = 320   # macOS's Control Centre is a little wider than its menus
    tick_ms = 2000
    SCRIPTS = os.path.expanduser("~/.config/hypr/scripts")

    PROBE = r"""
    echo "WIFI=$(nmcli radio wifi)"
    echo "SSID=$(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | sed -n 's/:802-11-wireless$//p' | head -1)"
    bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && echo BT=on || echo BT=off
    echo "DND=$(swaync-client -D 2>/dev/null)"
    echo "AWAKE=$(~/.config/hypr/scripts/keep-awake.sh info)"
    echo "PROFILE=$(powerprofilesctl get 2>/dev/null)"
    wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null | grep -q MUTED && echo MIC=off || echo MIC=on
    echo "BRIGHT=$(brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d %)"
    echo "VOL=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"
    echo "MIRROR=$(~/.config/hypr/scripts/screen-mirror.sh status)"
    echo "MEDIA=$(playerctl metadata --format '{{status}}|{{xesam:artist}}|{{xesam:title}}' 2>/dev/null)"
    """
    PROFILE_NAMES = {"power-saver": ("󰌪", "Low Power"), "balanced": ("󰗑", "Balanced"),
                     "performance": ("󱐋", "High Performance")}

    def __init__(self, app):
        self.st = {}
        self.items = {}
        super().__init__(app)

    # ---------- building ----------
    def _item(self, key, glyph, name, on_icon, on_name):
        """Icon (toggle) + name/subtitle (details) row inside a tile."""
        row = Gtk.Box(spacing=8)
        ico = Gtk.Button(label=glyph, valign=Gtk.Align.CENTER)
        ico.add_css_class("cc-ico")
        ico.add_css_class("glyph")
        ico.set_focus_on_click(False)
        ico.connect("clicked", lambda *_: on_icon())
        text_btn = Gtk.Button(hexpand=True)
        text_btn.add_css_class("cc-item")
        text_btn.set_focus_on_click(False)
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, valign=Gtk.Align.CENTER)
        name_lbl = label(name, "cc-name")
        sub_lbl = label("", "cc-sub")
        text.append(name_lbl)
        text.append(sub_lbl)
        text_btn.set_child(text)
        text_btn.connect("clicked", lambda *_: on_name())
        row.append(ico)
        row.append(text_btn)
        self.items[key] = (ico, sub_lbl)
        return row

    @staticmethod
    def _tile(*children, spacing=6):
        t = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=spacing, hexpand=True)
        t.add_css_class("cc-tile")
        for c in children:
            t.append(c)
        return t

    def build_top(self):
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        root.add_css_class("cc-grid")

        # row 1: connectivity tile | Do Not Disturb + Keep Awake
        r1 = Gtk.Box(spacing=8, homogeneous=True)
        r1.append(self._tile(
            self._item("wifi", "󰤨", "Wi-Fi", lambda: self._toggle("wifi"), lambda: self._sub("wifi")),
            self._item("bt", "󰂯", "Bluetooth", lambda: self._toggle("bt"), lambda: self._sub("bt")),
            spacing=10))
        right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        right.append(self._tile(self._item("dnd", "󰂛", "Focus",
                                           lambda: self._toggle("dnd"), lambda: self._toggle("dnd"))))
        right.append(self._tile(self._item("awake", "󰅶", "Keep Awake",
                                           lambda: self._toggle("awake"), lambda: self._sub("awake"))))
        r1.append(right)
        root.append(r1)

        # row 2: Energy Mode | Microphone
        r2 = Gtk.Box(spacing=8, homogeneous=True)
        r2.append(self._tile(self._item("power", "󰗑", "Energy Mode",
                                        lambda: self._sub("power"), lambda: self._sub("power"))))
        r2.append(self._tile(self._item("mic", "󰍬", "Microphone",
                                        lambda: self._toggle("mic"), lambda: self._toggle("mic"))))
        root.append(r2)

        # Screen Mirroring (laptop screen shown on the external display)
        root.append(self._tile(self._item("mirror", "󰍺", "Screen Mirroring",
                                          lambda: self._toggle("mirror"), lambda: self._toggle("mirror"))))

        # Display + Sound sliders
        self.bright = ThrottledScale(lambda v: run(["brightnessctl", "-q", "set", f"{max(v, 1)}%"]))
        self.vol = ThrottledScale(self._set_volume)
        for title, glyph, scale, sub in (("Display", "󰃠", self.bright, None),
                                         ("Sound", "󰕾", self.vol, "sound")):
            head = Gtk.Box()
            head.append(label(title, "cc-label", hexpand=True))
            row = Gtk.Box(spacing=6)
            g = Gtk.Label(label=glyph)
            g.add_css_class("cc-slider-glyph")
            g.add_css_class("glyph")
            row.append(g)
            row.append(scale.widget)
            if sub:
                more = Gtk.Button(label="›")
                more.add_css_class("cc-media-btn")
                more.set_tooltip_text("Output devices")
                more.connect("clicked", lambda *_, s=sub: self._sub(s))
                row.append(more)
                self.vol_glyph = g
            root.append(self._tile(head, row, spacing=0))

        # Now Playing (only when a player exists)
        self.media_title = label("", "cc-name")
        self.media_artist = label("", "cc-sub")
        mtext = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, hexpand=True, valign=Gtk.Align.CENTER)
        mtext.append(self.media_title)
        mtext.append(self.media_artist)
        mrow = Gtk.Box(spacing=4)
        mrow.append(mtext)
        self.play_btn = None
        for glyph, cmd in (("󰒮", "previous"), ("󰐊", "play-pause"), ("󰒭", "next")):
            b = Gtk.Button(label=glyph)
            b.add_css_class("cc-media-btn")
            b.add_css_class("glyph")
            b.connect("clicked", lambda *_, c=cmd: run(["playerctl", c], lambda *_: self.refresh()))
            mrow.append(b)
            if cmd == "play-pause":
                self.play_btn = b
        self.media_tile = self._tile(mrow)
        self.media_tile.set_visible(False)
        root.append(self.media_tile)

        # Screenshot · Lock · Power
        r3 = Gtk.Box(spacing=8, halign=Gtk.Align.CENTER)
        for glyph, tip, cmd in (
                ("󰹑", "Screenshot", f"sleep 0.4; {self.SCRIPTS}/screenshot.sh region"),
                ("󰌾", "Lock Screen", "loginctl lock-session"),
                ("󰐥", "Power", f"{self.SCRIPTS}/power-menu.sh")):
            b = Gtk.Button(label=glyph)
            b.add_css_class("cc-round")
            b.add_css_class("glyph")
            b.set_tooltip_text(tip)
            b.connect("clicked", lambda *_, c=cmd: (self.set_visible(False), run(["sh", "-c", c])))
            r3.append(b)
        root.append(r3)
        return root

    # ---------- state ----------
    def on_open(self):
        self.refresh()

    def refresh(self):
        run(["sh", "-c", self.PROBE], self._got)

    def _got(self, ok, out, _err):
        st = {}
        for line in out.splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                st[k] = v.strip()
        self.st = st
        self._paint()

    def _set(self, key, on, sub):
        ico, sub_lbl = self.items[key]
        (ico.add_css_class if on else ico.remove_css_class)("on")
        sub_lbl.set_label(sub)

    def _paint(self):
        st = self.st
        wifi_on = st.get("WIFI") == "enabled"
        self._set("wifi", wifi_on, (st.get("SSID") or "Not Connected") if wifi_on else "Off")
        bt_on = st.get("BT") == "on"
        self._set("bt", bt_on, "On" if bt_on else "Off")
        dnd = st.get("DND") == "true"
        self._set("dnd", dnd, "Do Not Disturb" if dnd else "Off")
        aw = st.get("AWAKE", "off").split()
        if aw and aw[0] == "on":
            until = int(aw[1]) if len(aw) > 1 and aw[1].isdigit() else 0
            sub = "On" if not until else "Until " + GLib.DateTime.new_from_unix_local(until).format("%-I:%M %p")
            self._set("awake", True, sub)
        else:
            self._set("awake", False, "Off")
        glyph, name = self.PROFILE_NAMES.get(st.get("PROFILE", ""), ("󰗑", st.get("PROFILE", "")))
        ico, _ = self.items["power"]
        ico.set_label(glyph)
        self._set("power", st.get("PROFILE") != "balanced", name)
        mic = st.get("MIC") == "on"
        self.items["mic"][0].set_label("󰍬" if mic else "󰍭")
        self._set("mic", mic, "On" if mic else "Muted")
        mir = (st.get("MIRROR") or "none").split()
        if mir[0] == "none":
            self._set("mirror", False, "No external display")
        else:
            self._set("mirror", mir[0] == "on",
                      f"Mirroring to {mir[1]}" if mir[0] == "on" else f"Off · {mir[1]}")
        try:
            self.bright.set(int(st.get("BRIGHT", "0")))
        except ValueError:
            pass
        m = re.search(r"([\d.]+)", st.get("VOL", ""))
        vol = round(float(m.group(1)) * 100) if m else 0
        muted = "MUTED" in st.get("VOL", "")
        self.vol.set(min(vol, 100))
        self.vol_glyph.set_label("󰝟" if muted or vol == 0 else "󰕾")
        media = st.get("MEDIA", "")
        if media:
            status, artist, title = (media.split("|") + ["", "", ""])[:3]
            self.media_title.set_label(title or "Unknown")
            self.media_artist.set_label(artist or status)
            self.play_btn.set_label("󰏤" if status == "Playing" else "󰐊")
        self.media_tile.set_visible(bool(media))

    # ---------- actions ----------
    def _toggle(self, key):
        st, s = self.st, self.SCRIPTS
        if key == "wifi":
            want = st.get("WIFI") != "enabled"
            st["WIFI"] = "enabled" if want else "disabled"
            argv = ["env", f"SWAYNC_TOGGLE_STATE={str(want).lower()}", f"{s}/cc-toggle.sh", "wifi", "set"]
        elif key == "bt":
            want = st.get("BT") != "on"
            st["BT"] = "on" if want else "off"
            argv = ["env", f"SWAYNC_TOGGLE_STATE={str(want).lower()}", f"{s}/cc-toggle.sh", "bt", "set"]
        elif key == "dnd":
            want = st.get("DND") != "true"
            st["DND"] = str(want).lower()
            argv = ["swaync-client", "-dn" if want else "-df"]
        elif key == "awake":
            want = not st.get("AWAKE", "off").startswith("on")
            st["AWAKE"] = "on 0" if want else "off"
            argv = [f"{s}/keep-awake.sh", "on" if want else "off"]
        elif key == "mic":
            want = st.get("MIC") != "on"
            st["MIC"] = "on" if want else "off"
            argv = ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "0" if want else "1"]
        elif key == "mirror":
            mir = (st.get("MIRROR") or "none").split()
            if mir[0] == "none":
                return
            st["MIRROR"] = ("off " if mir[0] == "on" else "on ") + mir[1]
            argv = [f"{s}/screen-mirror.sh", "toggle"]
        else:
            return
        self._paint()
        run(argv, lambda *_: self.refresh())

    def _sub(self, name):
        """Open a detail menu (Wi-Fi list, Sound outputs…) in place of the Control Centre."""
        x = self.cc_x
        self.set_visible(False)
        GLib.timeout_add(60, lambda: (self.app.toggle(name, x), False)[1])

    def _set_volume(self, v):
        if "MUTED" in self.st.get("VOL", ""):
            run(["pactl", "set-sink-mute", "@DEFAULT_SINK@", "0"])
        run(["pactl", "set-sink-volume", "@DEFAULT_SINK@", f"{v}%"], lambda *_: self.refresh())

    def open_at(self, x):
        self.cc_x = x
        super().open_at(x)

    def render(self):
        pass


class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID)
        self.menus = {}
        self.first = sys.argv[1:]   # [--preload] or [wifi|bt, x]

    def do_startup(self):
        Gtk.Application.do_startup(self)
        self.hold()
        provider = Gtk.CssProvider()
        provider.load_from_string(CSS)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_USER)
        for name, cls in (("wifi", WifiMenu), ("bt", BluetoothMenu), ("sound", SoundMenu), ("battery", BatteryMenu), ("power", PowerMenu), ("awake", KeepAwakeMenu),
                          ("cc", ControlCentreMenu)):
            self.menus[name] = cls(self)
            action = Gio.SimpleAction.new(name, GLib.VariantType.new("i"))
            action.connect("activate", lambda _a, param, n=name: self.toggle(n, param.get_int32()))
            self.add_action(action)

    def toggle(self, name, x):
        menu = self.menus[name]
        if os.environ.get("MENUS_DEBUG"):
            print(f"toggle {name}: visible={menu.get_visible()} active={menu.is_active()} "
                  f"mapped={menu.get_mapped()}", file=sys.stderr, flush=True)
        if menu.get_visible():
            menu.hide_menu()
            return
        # Clicking the menu's own icon first takes focus away (which closes it) and only
        # then delivers this toggle: treat that as "close", don't reopen.
        if GLib.get_monotonic_time() / 1e6 - menu.focus_hidden_at < 0.4:
            menu.focus_hidden_at = 0.0
            return
        for other, m in self.menus.items():
            if other != name and m.get_visible():
                m.hide_menu()
        menu.open_at(x)

    def do_activate(self):
        if len(self.first) == 2 and self.first[0] in self.menus:
            name, x = self.first
            self.first = []
            self.toggle(name, int(x))


if __name__ == "__main__":
    GLib.set_prgname("macos-menus")
    App().run([sys.argv[0]])
