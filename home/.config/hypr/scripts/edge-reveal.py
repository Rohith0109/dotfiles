#!/usr/bin/env python3
"""macOS-style auto-hide for the menu bar (Waybar) and the dock (nwg-dock-hyprland).

- Pointer touches the TOP edge of a monitor    -> menu bar slides in.
- Pointer touches the BOTTOM edge of a monitor -> dock appears.
- Each hides again shortly after the pointer leaves it.

Reads the pointer from Hyprland's IPC socket (no process spawning while polling).
Waybar: on-sigusr1=show, on-sigusr2=hide, start_hidden=true.
Dock:   started with -r (resident); SIGRTMIN+2 = show, SIGRTMIN+3 = hide.
"""
import json, os, re, signal, socket, time

POLL = 0.06            # seconds between pointer checks
EDGE = 2               # px from a screen edge that triggers a reveal
BAR_H = 34             # menu bar height + slack
DOCK_H = 84            # dock height + margin + slack
MENU_W, MENU_H = 340, 460   # area under the bar treated as "a menu is open" ...
MENU_HOLD = 6.0             # ... for at most this many seconds
HIDE_DELAY = 0.6       # seconds outside a zone before hiding it

SOCK = os.path.join(os.environ["XDG_RUNTIME_DIR"], "hypr",
                    os.environ["HYPRLAND_INSTANCE_SIGNATURE"], ".socket.sock")
DOCK = "^(/usr/bin/)?nwg-dock-hyprland"


def hypr(cmd):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.connect(SOCK)
        s.sendall(cmd.encode())
        data = b""
        while chunk := s.recv(8192):
            data += chunk
    return json.loads(data)


def _pids(match):
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        try:
            with open(f"/proc/{d}/cmdline", "rb") as f:
                cmd = f.read().replace(b"\0", b" ").decode(errors="replace").strip()
        except OSError:
            continue
        if match(cmd):
            yield int(d)


def _age(pid):
    # nwg-dock crashes (nil deref) if signalled before its window exists
    try:
        with open(f"/proc/{pid}/stat") as f:
            start = int(f.read().rsplit(")", 1)[1].split()[19]) / os.sysconf("SC_CLK_TCK")
        with open("/proc/uptime") as f:
            return float(f.read().split()[0]) - start
    except (OSError, ValueError, IndexError):
        return 0.0


def _catches(pid, signum):
    # Only signal a process once it has installed a handler for this signal.
    # USR1/USR2/RTMIN+n default to "terminate": signalling a bar/dock that is
    # still starting up kills it (this is what made the dock vanish at login).
    try:
        with open(f"/proc/{pid}/status") as f:
            for line in f:
                if line.startswith("SigCgt:"):
                    return bool(int(line.split()[1], 16) >> (signum - 1) & 1)
    except OSError:
        pass
    return False


def sig(signum, match):
    for pid in _pids(match):
        if _age(pid) >= 3.0 and _catches(pid, signum):
            try:
                os.kill(pid, signum)
            except OSError:
                pass


_DOCK_RE = re.compile(DOCK)
_is_bar = lambda c: c.split(" ", 1)[0].rsplit("/", 1)[-1] == "waybar"
_is_dock = lambda c: bool(_DOCK_RE.match(c))


def bar(show):  sig(signal.SIGUSR1 if show else signal.SIGUSR2, _is_bar)
def dock(show): sig(signal.SIGRTMIN + 2 if show else signal.SIGRTMIN + 3, _is_dock)


def monitor_at(x, y, mons):
    for m in mons:
        w, h = m["width"] / m["scale"], m["height"] / m["scale"]
        if m["x"] <= x < m["x"] + w and m["y"] <= y < m["y"] + h:
            return m["y"], h
    return 0, 1080


def main():
    signal.signal(signal.SIGTERM, lambda *_: (bar(True), dock(True), os._exit(0)))
    bar_on, bar_left, leave_pt = False, None, None
    dock_on, dock_left = False, None
    mons, mons_t = [], 0.0
    while True:
        try:
            now = time.time()
            if now - mons_t > 5:
                mons, mons_t = hypr("j/monitors"), now
                # re-assert hidden state (covers bar/dock starting after us, restarts)
                if not bar_on: bar(False)
                if not dock_on: dock(False)
            p = hypr("j/cursorpos")
            x, y = p["x"], p["y"]
            top, height = monitor_at(x, y, mons)
            ry = y - top

            # ---- menu bar (top) ----
            if not bar_on:
                if ry <= EDGE:
                    bar(True); bar_on, bar_left, leave_pt = True, None, None
            elif ry <= BAR_H:
                bar_left, leave_pt = None, None
            else:
                if leave_pt is None:
                    leave_pt = (x, now)
                in_menu = (abs(x - leave_pt[0]) <= MENU_W and ry <= MENU_H
                           and now - leave_pt[1] < MENU_HOLD)
                if in_menu:
                    bar_left = None
                elif bar_left is None:
                    bar_left = now
                elif now - bar_left >= HIDE_DELAY:
                    bar(False); bar_on, bar_left, leave_pt = False, None, None

            # ---- dock (bottom) ----
            if not dock_on:
                if ry >= height - 1 - EDGE:
                    dock(True); dock_on, dock_left = True, None
            elif ry >= height - DOCK_H:
                dock_left = None
            elif dock_left is None:
                dock_left = now
            elif now - dock_left >= HIDE_DELAY:
                dock(False); dock_on, dock_left = False, None
        except (OSError, ValueError, KeyError):
            time.sleep(1)  # Hyprland reloading / socket busy
        time.sleep(POLL)


if __name__ == "__main__":
    main()
