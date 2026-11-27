#!/usr/bin/env python3
"""macOS-style calendar popover for the Waybar clock.

Resident GTK4 + layer-shell app. First launch shows it; afterwards
calendar-popover.sh toggles it over D-Bus (org.freedesktop.Application.Activate),
so opening is instant. Closes on Escape, focus loss, or another clock click.

Keys: Esc close · ←/→ or PgUp/PgDn month · t today. Scroll over the grid = month.
"""
import calendar
import datetime as dt
import sys

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("Gtk4LayerShell", "1.0")
from gi.repository import Gdk, GLib, Gtk, Gtk4LayerShell as LS  # noqa: E402

APP_ID = "local.macos.Calendar"
BAR_SPACE = 38      # Waybar 30 px + 8 px gap (same as the Control Centre)
EDGE = 8            # right gap, matches the Control Centre
SHADOW_ROOM = 8     # transparent margin around the card for its shadow

CSS = """
window.cal-window { background: transparent; }
.cal {
  background: rgba(58, 58, 64, 0.42);
  border: 1px solid rgba(255, 255, 255, 0.16);
  border-radius: 18px;
  backdrop-filter: blur(20px);   /* GTK >= 4.24: asks Hyprland to blur behind (ext-background-effect) */
  box-shadow: 0 4px 12px rgba(0, 0, 0, 0.22);
  padding: 14px 14px 12px 14px;
  margin: 8px;
}
.cal * { font-family: "Inter", sans-serif; color: #f5f5f7; }
.cal-month { font-size: 17px; font-weight: 700; }
.cal-year  { font-size: 17px; font-weight: 400; color: rgba(235, 235, 245, 0.62); }
.cal-sub   { font-size: 12px; color: rgba(235, 235, 245, 0.62); margin-bottom: 8px; }
.cal-nav {
  min-width: 26px; min-height: 26px; padding: 0;
  border-radius: 100px; border: none; box-shadow: none;
  background: rgba(255, 255, 255, 0.11); font-size: 15px;
}
.cal-nav:hover { background: rgba(255, 255, 255, 0.16); }
.cal-today-btn {
  min-height: 26px; padding: 0 10px;
  border-radius: 100px; border: none; box-shadow: none;
  background: rgba(255, 255, 255, 0.11); font-size: 12px; font-weight: 600;
}
.cal-today-btn:hover { background: rgba(255, 255, 255, 0.16); }
.cal-today-btn.away { background: #0a84ff; }
.cal-wd { font-size: 11px; font-weight: 600; color: rgba(235, 235, 245, 0.62); min-height: 24px; }
.cal-wd.weekend { color: rgba(235, 235, 245, 0.38); }
.cal-day {
  min-width: 34px; min-height: 34px; padding: 0; margin: 1px;
  border-radius: 100px; border: none; box-shadow: none; background: transparent;
  font-size: 13px; font-weight: 500;
}
.cal-day:hover { background: rgba(255, 255, 255, 0.10); }
.cal-day.weekend label { color: rgba(235, 235, 245, 0.62); }
.cal-day.other label { color: rgba(235, 235, 245, 0.26); }
.cal-day.selected { box-shadow: inset 0 0 0 1.5px #0a84ff; }
.cal-day.today { background: #0a84ff; }
.cal-day.today label { color: #ffffff; font-weight: 700; }
.cal-day.today:hover { background: #3399ff; }
"""

WEEKDAYS = ["M", "T", "W", "T", "F", "S", "S"]  # Monday first, like the desktop widget


class CalendarPopover(Gtk.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app)
        self.add_css_class("cal-window")
        self.set_decorated(False)
        self.set_resizable(False)

        LS.init_for_window(self)
        LS.set_namespace(self, "macos-calendar")
        LS.set_layer(self, LS.Layer.OVERLAY)
        LS.set_anchor(self, LS.Edge.TOP, True)
        LS.set_anchor(self, LS.Edge.RIGHT, True)
        LS.set_margin(self, LS.Edge.TOP, BAR_SPACE - SHADOW_ROOM)
        LS.set_margin(self, LS.Edge.RIGHT, EDGE - SHADOW_ROOM)
        LS.set_keyboard_mode(self, LS.KeyboardMode.ON_DEMAND)
        LS.set_exclusive_zone(self, -1)

        self.view = dt.date.today().replace(day=1)
        self.selected = None
        self._was_active = False
        self.focus_hidden_at = 0.0

        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        card.add_css_class("cal")
        self.set_child(card)

        # header: "November 2026"        ‹  Today  ›
        header = Gtk.Box(spacing=6)
        title = Gtk.Box(spacing=6, hexpand=True)
        self.month_lbl = Gtk.Label(xalign=0)
        self.month_lbl.add_css_class("cal-month")
        self.year_lbl = Gtk.Label(xalign=0)
        self.year_lbl.add_css_class("cal-year")
        title.append(self.month_lbl)
        title.append(self.year_lbl)
        header.append(title)
        prev_btn = self._btn("‹", "cal-nav", lambda *_: self.shift(-1))
        self.today_btn = self._btn("Today", "cal-today-btn", lambda *_: self.go_today())
        next_btn = self._btn("›", "cal-nav", lambda *_: self.shift(1))
        for b in (prev_btn, self.today_btn, next_btn):
            b.set_valign(Gtk.Align.CENTER)
            header.append(b)
        card.append(header)

        self.sub_lbl = Gtk.Label(xalign=0)
        self.sub_lbl.add_css_class("cal-sub")
        card.append(self.sub_lbl)

        wd = Gtk.Grid(column_homogeneous=True)
        for i, name in enumerate(WEEKDAYS):
            lbl = Gtk.Label(label=name)
            lbl.add_css_class("cal-wd")
            if i >= 5:
                lbl.add_css_class("weekend")
            wd.attach(lbl, i, 0, 1, 1)
        card.append(wd)

        # month grids live in a stack so month changes slide sideways
        self.stack = Gtk.Stack(transition_duration=220, vhomogeneous=False, interpolate_size=True)
        self.stack.connect("notify::transition-running", self._prune)
        card.append(self.stack)

        scroll = Gtk.EventControllerScroll(flags=Gtk.EventControllerScrollFlags.VERTICAL
                                           | Gtk.EventControllerScrollFlags.DISCRETE)
        scroll.connect("scroll", lambda _c, _dx, dy: (self.shift(1 if dy > 0 else -1), True)[1])
        self.stack.add_controller(scroll)

        keys = Gtk.EventControllerKey()
        keys.connect("key-pressed", self._on_key)
        self.add_controller(keys)
        self.connect("notify::is-active", self._on_active)

        self.render(None)

    # ---------- helpers ----------
    @staticmethod
    def _btn(text, css, cb):
        b = Gtk.Button(label=text)
        b.add_css_class(css)
        b.set_focus_on_click(False)
        b.connect("clicked", cb)
        return b

    def _prune(self, stack, _pspec):
        if stack.get_transition_running():
            return
        visible = stack.get_visible_child()
        child = stack.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            if child is not visible:
                stack.remove(child)
            child = nxt

    # ---------- state ----------
    def shift(self, months):
        y, m = self.view.year, self.view.month + months
        while m < 1:
            m += 12
            y -= 1
        while m > 12:
            m -= 12
            y += 1
        self.view = dt.date(y, m, 1)
        self.render(Gtk.StackTransitionType.SLIDE_LEFT if months > 0 else Gtk.StackTransitionType.SLIDE_RIGHT)

    def go_today(self):
        today = dt.date.today().replace(day=1)
        if today == self.view:
            self.selected = None
            self.render(None)
            return
        direction = 1 if today > self.view else -1
        self.view = today
        self.selected = None
        self.render(Gtk.StackTransitionType.SLIDE_LEFT if direction > 0 else Gtk.StackTransitionType.SLIDE_RIGHT)

    def pick(self, day):
        if (day.year, day.month) != (self.view.year, self.view.month):
            self.selected = day
            direction = 1 if day > self.view else -1
            self.view = day.replace(day=1)
            self.render(Gtk.StackTransitionType.SLIDE_LEFT if direction > 0 else Gtk.StackTransitionType.SLIDE_RIGHT)
        else:
            self.selected = None if self.selected == day else day
            self.render(None)

    # ---------- drawing ----------
    def render(self, transition):
        today = dt.date.today()
        self.month_lbl.set_label(self.view.strftime("%B"))
        self.year_lbl.set_label(str(self.view.year))
        self.sub_lbl.set_label(today.strftime("%A, %-d %B %Y"))
        away = (self.view.year, self.view.month) != (today.year, today.month)
        (self.today_btn.add_css_class if away else self.today_btn.remove_css_class)("away")

        grid = Gtk.Grid(column_homogeneous=True, row_homogeneous=True)
        weeks = calendar.Calendar(firstweekday=0).monthdatescalendar(self.view.year, self.view.month)
        for r, week in enumerate(weeks):
            for c, day in enumerate(week):
                b = Gtk.Button(label=str(day.day))
                b.add_css_class("cal-day")
                b.set_focus_on_click(False)
                if c >= 5:
                    b.add_css_class("weekend")
                if day.month != self.view.month:
                    b.add_css_class("other")
                if day == today:
                    b.add_css_class("today")
                elif day == self.selected:
                    b.add_css_class("selected")
                b.set_tooltip_text(day.strftime("%A, %-d %B %Y"))
                b.connect("clicked", lambda _b, d=day: self.pick(d))
                grid.attach(b, c, r, 1, 1)

        self.stack.add_child(grid)
        if transition is None:
            self.stack.set_transition_type(Gtk.StackTransitionType.NONE)
        else:
            self.stack.set_transition_type(transition)
        self.stack.set_visible_child(grid)
        if transition is None:
            self._prune(self.stack, None)

    # ---------- open / close ----------
    def present_fresh(self):
        self.view = dt.date.today().replace(day=1)
        self.selected = None
        self._was_active = False
        self.render(None)
        self.present()

    def _on_active(self, *_):
        if self.is_active():
            self._was_active = True
        elif self._was_active and self.get_visible():
            self.focus_hidden_at = GLib.get_monotonic_time() / 1e6
            self.set_visible(False)

    def _on_key(self, _c, keyval, _code, _state):
        if keyval == Gdk.KEY_Escape:
            self.set_visible(False)
        elif keyval in (Gdk.KEY_Left, Gdk.KEY_Page_Up):
            self.shift(-1)
        elif keyval in (Gdk.KEY_Right, Gdk.KEY_Page_Down):
            self.shift(1)
        elif keyval in (Gdk.KEY_t, Gdk.KEY_T, Gdk.KEY_Home):
            self.go_today()
        else:
            return False
        return True


class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID)
        self.win = None
        self.preload = "--preload" in sys.argv  # login: start hidden so the first click is instant

    def do_startup(self):
        Gtk.Application.do_startup(self)
        self.hold()  # stay resident while hidden so the next click is instant
        provider = Gtk.CssProvider()
        provider.load_from_string(CSS)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_USER)

    def do_activate(self):
        if self.win is None:
            self.win = CalendarPopover(self)
        if self.preload:
            self.preload = False
            return
        if self.win.get_visible():
            self.win.set_visible(False)
        elif GLib.get_monotonic_time() / 1e6 - self.win.focus_hidden_at < 0.4:
            self.win.focus_hidden_at = 0.0   # the clock click itself closed it via focus loss
        else:
            self.win.present_fresh()


if __name__ == "__main__":
    GLib.set_prgname("macos-calendar")
    App().run([sys.argv[0]])
