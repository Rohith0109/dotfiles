#!/usr/bin/env python3
"""Menu bar (Waybar) + dock (nwg-dock-hyprland) visibility, macOS style.

Normal workspace  -> bar and dock always shown; windows tile around them.
Fullscreen / maximised window on the focused workspace (Super+F, Super+D)
                  -> both hidden; they slide in OVER the app when the pointer
                     touches the top / bottom edge, and hide again on leave.

Bar and dock reserve NO space (Waybar "exclusive": false, dock without -x), so
they can float over a fullscreen/maximised app without resizing it. Normal
windows keep clear of them via top/bottom gaps in macos.conf ($barSpace,
$dockSpace). (Hyprland `addreserved` was tried: Waybar 0.15 then draws itself
below the reserved strip, at y=30.)

Waybar: layer overlay, on-sigusr1=show, on-sigusr2=hide, start_hidden.
Dock:   -r (resident), layer overlay (default); SIGRTMIN+2 show / +3 hide.
Hover-only alternative for every workspace: edge-reveal.py.
"""
import json, os, re, select, signal, socket, time

EDGE = 2                      # px from an edge that triggers a reveal
BAR_ZONE, DOCK_ZONE = 34, 84  # pointer inside these keeps it shown
MENU_W, MENU_H, MENU_HOLD = 340, 460, 6.0   # keep bar while in an open menu
HIDE_DELAY = 0.6
IDLE_POLL, HOVER_POLL = 1.0, 0.06

RUN = os.path.join(os.environ["XDG_RUNTIME_DIR"], "hypr",
                   os.environ["HYPRLAND_INSTANCE_SIGNATURE"])
REQ, EVENTS = os.path.join(RUN, ".socket.sock"), os.path.join(RUN, ".socket2.sock")
DOCK_RE = re.compile("^(/usr/bin/)?nwg-dock-hyprland")


def hypr(cmd, raw=False):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.connect(REQ)
        s.sendall(cmd.encode())
        data = b""
        while chunk := s.recv(8192):
            data += chunk
    return data if raw else json.loads(data)


# ---------------------------------------------------------------- signals --
def _pids(match):
    for d in os.listdir("/proc"):
        if d.isdigit():
            try:
                with open(f"/proc/{d}/cmdline", "rb") as f:
                    cmd = f.read().replace(b"\0", b" ").decode(errors="replace").strip()
            except OSError:
                continue
            if cmd and match(cmd):
                yield int(d)


_HZ = os.sysconf("SC_CLK_TCK")
MIN_AGE = 3.0  # s; nwg-dock installs its signal handler BEFORE creating its
               # window, and a show/hide in between nil-derefs and crashes it
               # (panic at main.go:453). Leave new processes alone briefly.


def _age(pid):
    try:
        with open(f"/proc/{pid}/stat") as f:
            start = int(f.read().rsplit(")", 1)[1].split()[19]) / _HZ
        with open("/proc/uptime") as f:
            return float(f.read().split()[0]) - start
    except (OSError, ValueError, IndexError):
        return 0.0


def _catches(pid, signum):
    # USR1/USR2/RTMIN+n default to "terminate": never signal a bar/dock that
    # has not installed its handler yet (it would die during startup).
    try:
        with open(f"/proc/{pid}/status") as f:
            for line in f:
                if line.startswith("SigCgt:"):
                    return bool(int(line.split()[1], 16) >> (signum - 1) & 1)
    except OSError:
        pass
    return False


TARGETS = {
    "bar":  (lambda c: c.split(" ", 1)[0].rsplit("/", 1)[-1] == "waybar",
             signal.SIGUSR1, signal.SIGUSR2),
    "dock": (lambda c: bool(DOCK_RE.match(c)),
             signal.SIGRTMIN + 2, signal.SIGRTMIN + 3),
}
delivered = {}  # (name, pid) -> last show-state delivered
_last_gc = [0.0]


PID_TTL = 2.0      # s; scanning all of /proc on every 60 ms hover poll cost ~25 % CPU
_pid_cache = {}    # name -> (timestamp, [pids])


def _cached_pids(name, match):
    now = time.monotonic()
    t, pids = _pid_cache.get(name, (0.0, []))
    if now - t > PID_TTL or any(not os.path.exists(f"/proc/{p}") for p in pids):
        pids = list(_pids(match))
        _pid_cache[name] = (now, pids)
    return pids


def show(name, on):
    match, s_on, s_off = TARGETS[name]
    signum = s_on if on else s_off
    for pid in _cached_pids(name, match):
        if (delivered.get((name, pid)) == on or _age(pid) < MIN_AGE
                or not _catches(pid, signum)):
            continue
        try:
            os.kill(pid, signum)
            delivered[(name, pid)] = on
        except OSError:
            pass


# ------------------------------------------------------------------ state --
def covered_workspaces():
    """Workspace names that have a fullscreen or maximised window."""
    # By name: Hyprland 0.57 JSON has no "id" for special workspaces.
    ids = {w.get("name") for w in hypr("j/workspaces") if w.get("hasfullscreen")}
    ids |= {c["workspace"].get("name") for c in hypr("j/clients")
            if (c.get("fullscreen") or 0) > 0}
    return ids - {None, ""}


def active_ws(mon):
    """The workspace actually in front on a monitor: an open special workspace
    (Super+M / R / S scratchpads) sits over the normal one, so judge by it."""
    sp = (mon.get("specialWorkspace") or {}).get("name") or ""
    return sp or mon["activeWorkspace"]["name"]


def main():
    def bye(*_):
        delivered.clear()
        show("bar", True); show("dock", True)
        os._exit(0)
    signal.signal(signal.SIGTERM, bye)

    ev, buf = None, b""
    bar_on = dock_on = None          # hover state while covered
    bar_left = dock_left = leave_pt = None
    mons, cov, state_t, dirty = [], set(), 0.0, True
    while True:
        try:
            if ev is None:
                ev, buf = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM), b""
                ev.connect(EVENTS)

            if dirty or time.time() - state_t > IDLE_POLL:
                mons, cov = hypr("j/monitors"), covered_workspaces()
                state_t, dirty = time.time(), False
            focused = next((m for m in mons if m.get("focused")), mons[0])
            if active_ws(focused) not in cov:
                show("bar", True); show("dock", True)
                bar_on = dock_on = None
                poll = IDLE_POLL
            else:
                # fullscreen / maximised: hover reveal over the app
                now = time.time()
                p = hypr("j/cursorpos")
                x, y = p["x"], p["y"]
                m = next((m for m in mons
                          if m["x"] <= x < m["x"] + m["width"] / m["scale"]
                          and m["y"] <= y < m["y"] + m["height"] / m["scale"]),
                         focused)
                ry, h = y - m["y"], m["height"] / m["scale"]

                if not bar_on:
                    if ry <= EDGE:
                        bar_on, bar_left, leave_pt = True, None, None
                    else:
                        bar_on = False
                elif ry <= BAR_ZONE:
                    bar_left, leave_pt = None, None
                else:
                    if leave_pt is None:
                        leave_pt = (x, now)
                    if (abs(x - leave_pt[0]) <= MENU_W and ry <= MENU_H
                            and now - leave_pt[1] < MENU_HOLD):
                        bar_left = None
                    elif bar_left is None:
                        bar_left = now
                    elif now - bar_left >= HIDE_DELAY:
                        bar_on, bar_left, leave_pt = False, None, None

                if not dock_on:
                    dock_on = ry >= h - 1 - EDGE
                    dock_left = None
                elif ry >= h - DOCK_ZONE:
                    dock_left = None
                elif dock_left is None:
                    dock_left = now
                elif now - dock_left >= HIDE_DELAY:
                    dock_on, dock_left = False, None

                show("bar", bar_on); show("dock", dock_on)
                poll = HOVER_POLL

            r, _, _ = select.select([ev], [], [], poll)
            if r:
                chunk = ev.recv(4096)
                if not chunk:
                    raise OSError("event socket closed")
                buf += chunk
                lines = buf.split(b"\n")
                buf = lines.pop()
                if lines:
                    dirty = True
                    time.sleep(0.03)   # let Hyprland settle the new state
            if time.monotonic() - _last_gc[0] > PID_TTL:
                _last_gc[0] = time.monotonic()
                for key in [k for k in delivered if not os.path.exists(f"/proc/{k[1]}")]:
                    del delivered[key]
        except (OSError, ValueError, KeyError, StopIteration):
            dirty = True
            if ev is not None:
                ev.close()
            ev = None
            time.sleep(1)


if __name__ == "__main__":
    main()
