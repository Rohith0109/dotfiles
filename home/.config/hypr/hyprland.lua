-- ~/.config/hypr/hyprland.lua  (lives in ~/dotfiles/home/.config/hypr, symlinked by install.sh)
-- Hyprland 0.57+ reads ONLY this Lua file. Port of the old hyprland.conf stack
-- (hyprland/*.conf + macos.conf + variables.conf + scheme/current.conf +
-- ~/.config/caelestia/hypr-user.conf), ported 2026-11-26. The .conf files are
-- kept untouched for reference; editing them no longer has any effect.

local home    = os.getenv("HOME")
local scripts = home .. "/.config/hypr/scripts"

----------------------------------------------------------------- variables --
local terminal, browser, editor, fileExplorer = "foot", "brave", "code", "dolphin"
local cursorTheme, cursorSize = "sweet-cursors", 24

-- colours from scheme/current.conf (alpha suffix as the old $primarye6 etc.)
local c = {
    primary          = "bfc1ff",
    onPrimary        = "282b60",
    secondary        = "c5c4e0",
    outline          = "918f9a",
    onSurfaceVariant = "c7c5d1",
    surface          = "131317",
    surfaceContainer = "1f1f23",
}
local activeBorder   = "rgba(" .. c.primary .. "e6)"
local inactiveBorder = "rgba(" .. c.onSurfaceVariant .. "11)"

-- macOS layout: space reserved for the menu bar (top) and the dock (bottom)
local barSpace, dockSpace, sideGap = 38, 74, 8
local macGaps = { top = barSpace, right = sideGap, bottom = dockSpace, left = sideGap }

------------------------------------------------------------------ monitors --
hl.monitor({ output = "eDP-1",    mode = "1920x1080@60", position = "0x0",    scale = 1 })
hl.monitor({ output = "HDMI-A-2", mode = "1920x1080@60", position = "1920x0", scale = 1 })
hl.monitor({ output = "",         mode = "preferred",    position = "auto",   scale = 1 })

-- odd workspaces → laptop, even → external (was hypr-user.conf)
for i = 1, 10 do
    hl.workspace_rule({
        workspace = tostring(i),
        monitor   = (i % 2 == 1) and "eDP-1" or "HDMI-A-2",
        default   = (i <= 2) or nil,
    })
end
-- single window / fullscreen workspaces keep the bar + dock clearance
hl.workspace_rule({ workspace = "w[tv1]s[false]", gaps_out = macGaps })
hl.workspace_rule({ workspace = "f[1]",           gaps_out = sideGap })   -- incl. scratchpads (Super+R/M/S)

----------------------------------------------------------------------- env --
hl.env("QT_QPA_PLATFORMTHEME", "qtengine")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("XCURSOR_THEME", cursorTheme)
hl.env("XCURSOR_SIZE", tostring(cursorSize))
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("SDL_VIDEODRIVER", "wayland,x11,windows")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("_JAVA_AWT_WM_NONREPARENTING", "1")

------------------------------------------------------------------- options --
hl.config({
    general = {
        layout          = "dwindle",
        allow_tearing   = false,
        gaps_workspaces = 20,
        gaps_in         = 4,
        gaps_out        = macGaps,
        border_size     = 1,
        col = {
            active_border   = activeBorder,
            inactive_border = inactiveBorder,
        },
    },
    dwindle = {
        preserve_split = true,
        smart_split    = false,
        smart_resizing = true,
    },
    input = {
        kb_layout          = "us",
        kb_options         = "ctrl:swap_lalt_lctl",   -- macOS-style: left Alt ⇄ left Ctrl
        numlock_by_default = false,
        repeat_delay       = 250,
        repeat_rate        = 35,
        focus_on_close     = 1,
        touchpad = {
            natural_scroll       = true,
            disable_while_typing = true,
            scroll_factor        = 0.3,
        },
    },
    binds  = { scroll_event_delay = 0 },
    cursor = { hotspot_padding = 1 },
    misc = {
        vrr                          = 1,
        animate_manual_resizes       = false,
        animate_mouse_windowdragging = false,
        disable_hyprland_logo        = true,
        force_default_wallpaper      = 0,
        on_focus_under_fullscreen    = 2,
        allow_session_lock_restore   = true,
        middle_click_paste           = false,
        focus_on_activate            = true,
        session_lock_xray            = true,
        mouse_move_enables_dpms      = true,
        key_press_enables_dpms       = true,
        background_color             = "rgb(" .. c.surfaceContainer .. ")",
    },
    debug = { error_position = 1 },
    decoration = {
        rounding = 15,
        blur = {   -- macOS glass recipe (was macos.conf overrides)
            enabled           = true,
            xray              = false,
            special           = false,
            ignore_opacity    = true,
            new_optimizations = true,
            popups            = true,
            input_methods     = true,
            size              = 9,
            passes            = 4,
            vibrancy          = 0.85,
            vibrancy_darkness = 0.6,
            brightness        = 0.9,
            contrast          = 0.95,
            noise             = 0.035,
        },
        shadow = {   -- macOS-style depth: soft, deep, cast downward (2026-11-26)
            enabled        = true,
            range          = 38,
            render_power   = 3,
            offset         = "0 10",
            color          = "rgba(000000a6)",
            color_inactive = "rgba(00000059)",
        },
    },
    group = {
        col = {
            border_active          = activeBorder,
            border_inactive        = inactiveBorder,
            border_locked_active   = activeBorder,
            border_locked_inactive = inactiveBorder,
        },
        groupbar = {
            font_family               = "JetBrains Mono NF",
            font_size                 = 15,
            gradients                 = true,
            gradient_round_only_edges = false,
            gradient_rounding         = 5,
            height                    = 25,
            indicator_height          = 0,
            gaps_in                   = 3,
            gaps_out                  = 3,
            text_color                = "rgb(" .. c.onPrimary .. ")",
            col = {
                active          = "rgba(" .. c.primary .. "d4)",
                inactive        = "rgba(" .. c.outline .. "d4)",
                locked_active   = "rgba(" .. c.primary .. "d4)",
                locked_inactive = "rgba(" .. c.secondary .. "d4)",
            },
        },
    },
    gestures = {
        workspace_swipe_distance                 = 700,
        workspace_swipe_cancel_ratio             = 0.15,
        workspace_swipe_min_speed_to_force       = 5,
        workspace_swipe_direction_lock           = true,
        workspace_swipe_direction_lock_threshold = 10,
        workspace_swipe_create_new               = true,
    },
    scrolling = {
        fullscreen_on_one_column = true,
        focus_fit_method         = 1,
        column_width             = 0.5,
        follow_focus             = true,
        follow_min_visible       = 0.0,
        explicit_column_widths   = "0.35, 0.5, 0.65, 1.0",
    },
    animations = { enabled = true },
})

---------------------------------------------------------------- animations --
hl.curve("specialWorkSwitch", { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } })
hl.curve("emphasizedAccel",   { type = "bezier", points = { {0.3, 0},    {0.8, 0.15} } })
hl.curve("emphasizedDecel",   { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } })
hl.curve("standard",          { type = "bezier", points = { {0.2, 0},    {0, 1} } })

hl.animation({ leaf = "layersIn",         enabled = true, speed = 5, bezier = "emphasizedDecel", style = "slide" })
hl.animation({ leaf = "layersOut",        enabled = true, speed = 4, bezier = "emphasizedAccel", style = "slide" })
hl.animation({ leaf = "fadeLayers",       enabled = true, speed = 5, bezier = "standard" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 5, bezier = "emphasizedDecel" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 3, bezier = "emphasizedAccel" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 6, bezier = "standard" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 5, bezier = "standard" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4, bezier = "specialWorkSwitch", style = "slidefadevert 15%" })
hl.animation({ leaf = "fade",             enabled = true, speed = 6, bezier = "standard" })
hl.animation({ leaf = "fadeDim",          enabled = true, speed = 6, bezier = "standard" })
hl.animation({ leaf = "border",           enabled = true, speed = 6, bezier = "standard" })

----------------------------------------------------------------- autostart --
local function startup()
    local run = hl.exec_cmd
    -- system (was execs.conf)
    run("gnome-keyring-daemon --start --components=secrets")
    run("/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1")
    run("wl-paste --type text --watch cliphist store")
    run("wl-paste --type image --watch cliphist store")
    run("trash-empty 30")
    run("hyprctl setcursor " .. cursorTheme .. " " .. cursorSize)
    run("gsettings set org.gnome.desktop.interface cursor-theme '" .. cursorTheme .. "'")
    run("gsettings set org.gnome.desktop.interface cursor-size " .. cursorSize)
    run("/usr/lib/geoclue-2.0/demos/agent")
    run("sleep 1 && gammastep")
    run("mpris-proxy")
    -- macOS desktop (was macos.conf)
    run("gsettings set org.gnome.desktop.interface icon-theme 'WhiteSur-dark'")
    run("uwsm app -- swaync")
    run("uwsm app -- waybar")
    run("uwsm app -- python3 -I " .. scripts .. "/bar-dock-visibility.py")
    run([[uwsm app -- sh -c 'swaybg -m fill -i "$(cat ~/.local/state/caelestia/wallpaper/path.txt)"']])
    run("uwsm app -- nwg-dock-hyprland -r -i 48 -mb 6 -lp start -ico " .. home ..
        "/.config/nwg-dock-hyprland/launchpad.svg -c nwg-drawer")
    run("uwsm app -- nwg-drawer -r -wm uwsm -fm dolphin -term foot -ovl -nofs -nocats -c 7 -is 80 -spacing 36")
    run("uwsm app -- qs -c deskclock")
    run("uwsm app -- qs -c spotlight")   -- Spotlight (Super+Space), resident so it opens instantly
    run("uwsm app -- hypridle")
    run("uwsm app -- swayosd-server")
    run("uwsm app -- " .. scripts .. "/battery-alert.sh")
    run(scripts .. "/notifications-check.sh")
    run(scripts .. "/menu-popover.sh --preload")
end
hl.on("hyprland.start", startup)

---------------------------------------------------------------------- binds --
local dsp, win = hl.dsp, hl.dsp.window
local function exec(cmd) return dsp.exec_cmd(cmd) end
local function app(cmd)  return dsp.exec_cmd("app2unit -- " .. cmd) end

-- Tapping Super alone opens Launchpad; any Super+key / Super+mouse use cancels it.
local superUsed = false
local function bind(keys, action, opts)
    if keys:find("SUPER") and not (opts and opts.mouse) then
        local a = action
        action = function()
            superUsed = true
            if type(a) == "function" then a() else hl.dispatch(a) end
        end
    end
    return hl.bind(keys, action, opts)
end
hl.bind("SUPER + Super_L", function() superUsed = false end, { ignore_mods = true, non_consuming = true })
hl.bind("SUPER + Super_L", function()
    if not superUsed then hl.exec_cmd("nwg-drawer") end
end, { release = true, ignore_mods = true })
for _, m in ipairs({ "mouse:272", "mouse:273", "mouse_up", "mouse_down" }) do
    hl.bind("SUPER + " .. m, function() superUsed = true end, { non_consuming = true })
end

local R  = { repeating = true }
local L  = { locked = true }
local LR = { locked = true, repeating = true }

-- workspaces: groups of 10 (was wsaction.fish)
local function wsTarget(n, group)
    local ws = hl.get_active_workspace()
    local cur = (ws and ws.id and ws.id > 0) and ws.id or 1
    if group then return (n - 1) * 10 + cur % 10 end
    return math.floor((cur - 1) / 10) * 10 + n
end
for n = 1, 10 do
    local key = tostring(n % 10)
    bind("SUPER + " .. key,               function() hl.dispatch(dsp.focus({ workspace = tostring(wsTarget(n)) })) end)
    bind("CTRL + SUPER + " .. key,        function() hl.dispatch(dsp.focus({ workspace = tostring(wsTarget(n, true)) })) end)
    bind("SUPER + ALT + " .. key,         function() hl.dispatch(win.move({ workspace = tostring(wsTarget(n)) })) end)
    bind("CTRL + SUPER + ALT + " .. key,  function() hl.dispatch(win.move({ workspace = tostring(wsTarget(n, true)) })) end)
end
bind("SUPER + mouse_down",        dsp.focus({ workspace = "-1" }))
bind("SUPER + mouse_up",          dsp.focus({ workspace = "+1" }))
bind("CTRL + SUPER + left",       dsp.focus({ workspace = "-1" }), R)
bind("CTRL + SUPER + right",      dsp.focus({ workspace = "+1" }), R)
bind("SUPER + Page_Up",           dsp.focus({ workspace = "-1" }), R)
bind("SUPER + Page_Down",         dsp.focus({ workspace = "+1" }), R)
bind("CTRL + SUPER + mouse_down", dsp.focus({ workspace = "-10" }))
bind("CTRL + SUPER + mouse_up",   dsp.focus({ workspace = "+10" }))
bind("SUPER + S",                 exec("caelestia toggle specialws"))

bind("SUPER + ALT + Page_Up",           win.move({ workspace = "-1" }), R)
bind("SUPER + ALT + Page_Down",         win.move({ workspace = "+1" }), R)
bind("SUPER + ALT + mouse_down",        win.move({ workspace = "-1" }))
bind("SUPER + ALT + mouse_up",          win.move({ workspace = "+1" }))
bind("CTRL + SUPER + SHIFT + right",    win.move({ workspace = "+1" }), R)
bind("CTRL + SUPER + SHIFT + left",     win.move({ workspace = "-1" }), R)
bind("CTRL + SUPER + SHIFT + up",       win.move({ workspace = "special:special" }))
bind("CTRL + SUPER + SHIFT + down",     win.move({ workspace = "e+0" }))
bind("SUPER + ALT + S",                 win.move({ workspace = "special:special" }))

-- window groups / cycling
hl.bind("ALT + Tab",               win.cycle_next(), R)
hl.bind("SHIFT + ALT + Tab",       win.cycle_next({ next = false }), R)
hl.bind("CTRL + ALT + Tab",        dsp.group.next(), R)
hl.bind("CTRL + SHIFT + ALT + Tab", dsp.group.prev(), R)
bind("SUPER + comma",              dsp.group.toggle())
bind("SUPER + U",                  win.move({ out_of_group = true }))
bind("SUPER + SHIFT + comma",      dsp.group.lock({ action = "toggle" }))

-- focus / move / resize
-- resize by a fraction of the monitor (the Lua API takes pixels only)
local function resizeBy(fx, fy)
    return function()
        local m = hl.get_active_monitor()
        local w, h = m and m.width or 1920, m and m.height or 1080
        hl.dispatch(win.resize({ x = math.floor(w * fx), y = math.floor(h * fy), relative = true }))
    end
end
for _, d in ipairs({ "left", "right", "up", "down" }) do
    bind("SUPER + " .. d,         dsp.focus({ direction = d }))
    bind("SUPER + SHIFT + " .. d, win.move({ direction = d }))
end
bind("SUPER + minus",         resizeBy(-0.1, 0), R)
bind("SUPER + equal",         resizeBy(0.1, 0), R)
bind("SUPER + SHIFT + minus", resizeBy(0, -0.1), R)
bind("SUPER + SHIFT + equal", resizeBy(0, 0.1), R)
bind("SUPER + ALT + left",    resizeBy(-0.1, 0), R)
bind("SUPER + ALT + right",   resizeBy(0.1, 0), R)
bind("SUPER + ALT + up",      resizeBy(0, -0.1), R)
bind("SUPER + ALT + down",    resizeBy(0, 0.1), R)
hl.bind("SUPER + mouse:272",  win.drag(),   { mouse = true })
hl.bind("SUPER + mouse:273",  win.resize(), { mouse = true })
hl.bind("SUPER + Z",          win.drag(),   { mouse = true })
hl.bind("SUPER + X",          win.resize(), { mouse = true })
bind("CTRL + SUPER + backslash", win.center())
bind("CTRL + SUPER + ALT + backslash", function()
    local m = hl.get_active_monitor()
    if m then hl.dispatch(win.resize({ x = math.floor(m.width * 0.55), y = math.floor(m.height * 0.7) })) end
    hl.dispatch(win.center())
end)
bind("SUPER + ALT + backslash", exec("caelestia resizer pip"))
bind("SUPER + P",               win.pin({ action = "toggle" }))
bind("SUPER + F",               win.fullscreen({ mode = "fullscreen", action = "toggle" }))
bind("SUPER + D",               win.fullscreen({ mode = "maximized",  action = "toggle" }))
bind("SUPER + ALT + space",     win.float({ action = "toggle" }))
bind("SUPER + Q",               win.close())

-- special workspaces
hl.bind("CTRL + SHIFT + Escape", exec("caelestia toggle sysmon"))
bind("SUPER + M",               exec("caelestia toggle music"))
bind("SUPER + ALT + D",         exec("caelestia toggle communication"))
bind("SUPER + R",               exec("caelestia toggle todo"))

-- apps
local vault = home .. "/obsidian/obsidian-vault/Desktop Widgets"
bind("SUPER + T",       app(terminal))
bind("SUPER + W",       app(browser))
bind("SUPER + C",       app(editor))
bind("SUPER + N",       app("foot -T sticky-notes nvim '" .. vault .. "/todo.md'"))
bind("SUPER + SHIFT + E", app("foot -T calendar-events nvim '" .. vault .. "/Events'"))
bind("SUPER + G",       app("github-desktop"))
bind("SUPER + E",       app(fileExplorer))
bind("SUPER + ALT + E", app("nemo"))
hl.bind("CTRL + ALT + Escape", app("qps"))
hl.bind("CTRL + ALT + V",      app("pavucontrol"))

-- recording / tools
bind("SUPER + ALT + R",          exec("caelestia record -s"))
hl.bind("CTRL + ALT + R",        exec("caelestia record"))
bind("SUPER + SHIFT + ALT + R",  exec("caelestia record -r"))
bind("SUPER + SHIFT + C",        exec("hyprpicker -a"))
bind("SUPER + SHIFT + M",        exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), L)
bind("SUPER + SHIFT + F12",      exec(scripts .. "/toggle-laptop-screen.fish"))
bind("SUPER + SHIFT + F11",      exec(scripts .. "/screen-mirror.sh toggle"))
bind("SUPER + SHIFT + L",        exec("systemctl suspend-then-hibernate"), L)
bind("SUPER + V",                exec("pkill fuzzel || caelestia clipboard"))
bind("SUPER + ALT + V",          exec("pkill fuzzel || caelestia clipboard -d"))
bind("SUPER + period",           exec("pkill fuzzel || caelestia emoji -p"))
hl.bind("CTRL + SHIFT + ALT + V", exec([[sleep 0.5s && ydotool type -d 1 "$(cliphist list | head -1 | cliphist decode)"]]), L)

-- macOS desktop (was macos.conf)
bind("SUPER + space",        exec("qs -c spotlight ipc call spotlight toggle"))  -- Spotlight (Launchpad = tap Super)
bind("SUPER + A",            exec("nwg-drawer"))
hl.bind("CTRL + ALT + Delete", exec(scripts .. "/power-menu.sh"))
hl.bind("CTRL + ALT + C",    exec("swaync-client -C"), L)                -- clear notifications
bind("SUPER + K",            exec(scripts .. "/menu-popover.sh cc right")) -- Control Centre
bind("SUPER + L",            exec("loginctl lock-session"))
bind("SUPER + ALT + L",      exec("pidof hyprlock || hyprlock"), L)      -- recover crashed lock
bind("SUPER + SHIFT + A",    exec(scripts .. "/keep-awake.sh toggle"))
bind("CTRL + SUPER + ALT + R", exec(scripts .. "/shell-restart.sh"), { release = true })

-- media / brightness (swayosd)
hl.bind("XF86MonBrightnessUp",   exec("swayosd-client --brightness raise"),         LR)
hl.bind("XF86MonBrightnessDown", exec("swayosd-client --brightness lower"),         LR)
hl.bind("XF86AudioRaiseVolume",  exec("swayosd-client --output-volume raise"),      LR)
hl.bind("XF86AudioLowerVolume",  exec("swayosd-client --output-volume lower"),      LR)
hl.bind("XF86AudioMute",         exec("swayosd-client --output-volume mute-toggle"), L)
hl.bind("XF86AudioMicMute",      exec("swayosd-client --input-volume mute-toggle"),  L)
bind("CTRL + SUPER + space",     exec("playerctl play-pause"), L)
bind("CTRL + SUPER + equal",     exec("playerctl next"),       L)
bind("CTRL + SUPER + minus",     exec("playerctl previous"),   L)
hl.bind("XF86AudioPlay",  exec("playerctl play-pause"), L)
hl.bind("XF86AudioPause", exec("playerctl play-pause"), L)
hl.bind("XF86AudioNext",  exec("playerctl next"),       L)
hl.bind("XF86AudioPrev",  exec("playerctl previous"),   L)
hl.bind("XF86AudioStop",  exec("playerctl stop"),       L)

-- screenshots
hl.bind("Print",               exec(scripts .. "/screenshot.sh full"), L)
bind("SUPER + SHIFT + S",       exec(scripts .. "/screenshot.sh region"))
bind("SUPER + SHIFT + ALT + S", exec(scripts .. "/screenshot.sh region"))

------------------------------------------------------------------ gestures --
hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "up",   action = "special", workspace_name = "special" })
hl.gesture({ fingers = 3, direction = "down", action = function() hl.exec_cmd("caelestia toggle specialws") end })
hl.gesture({ fingers = 4, direction = "down", action = function() hl.exec_cmd("systemctl suspend-then-hibernate") end })

-------------------------------------------------------------- window rules --
local function wr(match, effects)
    effects.match = match
    hl.window_rule(effects)
end
local function floatSized(match, w, h)
    wr(match, { float = true, size = "monitor_w*" .. w .. " monitor_h*" .. h, center = true })
end

wr({ fullscreen = false }, { opacity = "0.95 override" })
wr({ class = "foot|equibop|org\\.quickshell|imv|swappy" }, { opaque = true })
wr({ float = true, xwayland = false }, { center = true })
for _, cls in ipairs({ "guifetch", "yad", "zenity", "wev", "org\\.gnome\\.FileRoller", "file-roller",
                       "com\\.github\\.GradienceTeam\\.Gradience", "feh", "imv",
                       "system-config-printer", "org\\.quickshell" }) do
    wr({ class = cls }, { float = true })
end
floatSized({ class = "foot", title = "nmtui" },              0.6, 0.7)
floatSized({ class = "foot", title = "sticky-notes" },       0.5, 0.6)
floatSized({ class = "org\\.gnome\\.Settings" },             0.7, 0.8)
floatSized({ class = "org\\.pulseaudio\\.pavucontrol|yad-icon-browser" }, 0.6, 0.7)
floatSized({ class = "nwg-look" },                           0.5, 0.6)
floatSized({ class = "blueman-manager" },                    0.4, 0.5)
floatSized({ class = "foot", title = "about|btop" },         0.5, 0.6)

wr({ class = "btop" }, { workspace = "special:sysmon" })
wr({ class = "feishin|Spotify|Supersonic|Cider|com.github.th_ch.youtube_music|Plexamp" }, { workspace = "special:music" })
wr({ initial_title = "Spotify( Free)?" }, { workspace = "special:music" })
wr({ class = "discord|equibop|vesktop|whatsapp" }, { workspace = "special:communication" })
wr({ class = "Todoist" }, { workspace = "special:todo" })

for _, t in ipairs({ "(Select|Open)( a)? (File|Folder)(s)?", "File (Operation|Upload)( Progress)?",
                     ".* Properties", "Export Image as PNG", "GIMP Crash Debug", "Save As", "Library" }) do
    wr({ title = t }, { float = true })
end
local pip = "Picture(-| )in(-| )[Pp]icture"
wr({ title = pip }, {
    float = true, pin = true, keep_aspect_ratio = true,
    move = "monitor_w*0.98-window_w monitor_h*0.97-window_w",
})
wr({ class = "krita|gimp|inkscape|darktable|resolve|kdenlive|shotcut|blender|godot" }, { opaque = true })
wr({ class = "^(ueberzugpp_.*)$" }, { float = true, no_initial_focus = true })
wr({ class = "steam" }, { rounding = 10 })
wr({ class = "steam", title = "Friends List" }, { float = true })
local game = "(steam_app_(default|[0-9]+))|gamescope"
wr({ class = game }, { opaque = true, immediate = true, idle_inhibit = "always" })
wr({ class = "com-atlauncher-App", title = "ATLauncher Console" }, { float = true })
wr({ class = "PandoraLauncher", title = "Minecraft Game Output" }, { float = true })
wr({ class = "fusion360\\.exe", title = "Fusion360|(Marking Menu)" }, { no_blur = true })
wr({ xwayland = true, title = "win[0-9]+" }, { no_dim = true, no_shadow = true, rounding = 10 })

--------------------------------------------------------------- layer rules --
local function lr(ns, effects)
    effects.match = { namespace = ns }
    hl.layer_rule(effects)
end
lr("hyprpicker",     { animation = "fade" })
lr("logout_dialog",  { animation = "fade" })
lr("selection",      { animation = "fade" })
lr("wayfreeze",      { animation = "fade" })
lr("launcher",       { animation = "popin 80%", blur = true })
lr("caelestia-(border-exclusion|area-picker)", { no_anim = true })
lr("caelestia-(drawers|background)", { animation = "fade" })
lr("caelestia-drawers", { blur = true, ignore_alpha = 0.57 })
-- macOS glass on bar, menus, notifications, dock, Launchpad, OSD
lr("waybar",                     { blur = true, ignore_alpha = 0.05 })
lr("spotlight",                  { blur = true, ignore_alpha = 0.3, no_anim = true })   -- Spotlight (animates itself)
lr("swaync-control-center",      { blur = true, ignore_alpha = 0.3, animation = "slide right" })
lr("swaync-notification-window", { blur = true, ignore_alpha = 0.3 })
lr("macos-calendar",             { blur = true, ignore_alpha = 0.3, animation = "popin 94%" })
lr("dashboard",                  { blur = true, ignore_alpha = 0.3 })
lr("macos-menu",                 { blur = true, ignore_alpha = 0.3, animation = "popin 94%" })
lr("nwg-dock",                   { blur = true, ignore_alpha = 0.05 })
lr("nwg-drawer",                 { blur = true, animation = "fade" })
lr("swayosd",                    { blur = true, ignore_alpha = 0.05 })
lr("gtk-layer-shell",            { blur = true, ignore_alpha = 0.05 })
