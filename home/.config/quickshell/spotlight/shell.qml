import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// macOS-style Spotlight (Super+Space).
//   toggle:  qs -c spotlight ipc call spotlight toggle
// Apps (ranked by how often you open them), files (KDE baloo filename index),
// calculator, and "search the web" as the last row.
// ↑/↓ or Tab to move, Enter to open, Esc or a click outside to close.
// Glass: Hyprland blurs layer "spotlight" (layer rule in hyprland.lua, ignore_alpha 0.3),
// so the panel tint must stay above 0.3 alpha.
ShellRoot {
    id: root

    // ---- look -------------------------------------------------------------
    readonly property string uiFont: "Inter"
    readonly property int panelWidth: 680
    readonly property color tint: Qt.rgba(34/255, 34/255, 40/255, 0.70)
    readonly property color ring: Qt.rgba(1, 1, 1, 0.13)
    readonly property color fg: "#f2f2f5"
    readonly property color dim: Qt.rgba(242/255, 242/255, 245/255, 0.50)
    readonly property color accent: "#0a84ff"
    readonly property int maxApps: 6
    readonly property int maxFiles: 6
    // ----------------------------------------------------------------------

    property bool open: false
    property string query: ""
    property var rows: []          // {header} | {kind,title,subtitle,icon,run}
    property int sel: -1
    property var files: []
    property var usage: ({})
    property var lastMouse: null
    property var icons: ({})       // WhiteSur icon name -> file (Quickshell's own lookup ignores the theme)

    // Build the WhiteSur index once: dark before light, scalable before fixed sizes.
    Process {
        running: true
        command: ["sh", "-c", "for t in WhiteSur-dark WhiteSur; do for s in scalable 32 24 22 16; do find -L /usr/share/icons/$t/*/$s -maxdepth 1 -name '*.svg' 2>/dev/null; done; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {}
                for (const p of text.split("\n")) {
                    if (!p || p.includes("@2x")) continue
                    const n = p.substring(p.lastIndexOf("/") + 1, p.length - 4)
                    if (!(n in m)) m[n] = "file://" + p
                }
                root.icons = m
                root.rebuild()
            }
        }
    }
    function icon(name, fallback) {
        if (name && name.startsWith("/")) return "file://" + name
        return icons[name] || icons[fallback] || Quickshell.iconPath(name, fallback || "application-x-executable")
    }

    function toggle() { open ? hide() : show() }
    function show() { query = ""; files = []; lastMouse = null; rebuild(); open = true }
    function hide() { open = false }

    IpcHandler {
        target: "spotlight"
        function toggle(): void { root.toggle() }
        function show(): void { root.show() }
        function hide(): void { root.hide() }
        function search(q: string): void { root.show(); input.text = q; root.query = q }
    }

    // ---- usage counts (ranking) -------------------------------------------
    FileView {
        id: usageFile
        path: Quickshell.env("HOME") + "/.local/state/spotlight/usage.json"
        printErrors: false
        onLoaded: { try { root.usage = JSON.parse(text()) } catch (e) { root.usage = {} } }
    }
    function bump(id) {
        const u = Object.assign({}, usage); u[id] = (u[id] || 0) + 1; usage = u
        Quickshell.execDetached(["mkdir", "-p", Quickshell.env("HOME") + "/.local/state/spotlight"])
        usageFile.setText(JSON.stringify(u))
    }

    // ---- sources ------------------------------------------------------------
    function appMatches(q) {
        const out = []
        const ql = q.toLowerCase()
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay) continue
            const n = (e.name || "").toLowerCase()
            let s = 0
            if (n === ql) s = 100
            else if (n.startsWith(ql)) s = 80
            else if (n.split(/[\s\-_.]+/).some(w => w.startsWith(ql))) s = 60
            else if (n.includes(ql)) s = 40
            else if ((e.genericName || "").toLowerCase().includes(ql)) s = 25
            else if ((e.id || "").toLowerCase().includes(ql)) s = 20
            else if (ql.length > 2 && (e.comment || "").toLowerCase().includes(ql)) s = 10
            if (s === 0) continue
            s += Math.min(30, 6 * Math.log2(1 + (usage[e.id] || 0)))
            out.push({ e: e, s: s })
        }
        out.sort((a, b) => b.s - a.s || a.e.name.localeCompare(b.e.name))
        return out.slice(0, maxApps).map(o => ({
            kind: "app", title: o.e.name,
            subtitle: (o.e.genericName && o.e.genericName !== o.e.name) ? o.e.genericName : "Application",
            icon: root.icon(o.e.icon, "application-x-executable"),
            run: () => { bump(o.e.id); Quickshell.execDetached(["uwsm", "app", "--", o.e.id + ".desktop"]) }
        }))
    }

    function calc(q) {
        const t = q.replace(/×/g, "*").replace(/÷/g, "/").replace(/\^/g, "**").replace(/,/g, "")
        if (!/^[0-9+\-*/%().\s]+$/.test(t) || !/[0-9]/.test(t) || !/[+\-*/%]/.test(t.trim().slice(1))) return null
        try {
            const v = Function('"use strict"; return (' + t + ')')()
            if (typeof v !== "number" || !isFinite(v)) return null
            return Math.round(v * 1e10) / 1e10
        } catch (e) { return null }
    }

    function fileIcon(p) {
        const b = p.split("/").pop()
        const ext = b.includes(".") ? b.split(".").pop().toLowerCase() : ""
        const m = {
            pdf: "application-pdf", png: "image-png", jpg: "image-jpeg", jpeg: "image-jpeg",
            webp: "image-x-generic", gif: "image-gif", svg: "image-svg+xml",
            mp4: "video-mp4", mkv: "video-x-matroska", mov: "video-x-generic", webm: "video-webm",
            mp3: "audio-mpeg", flac: "audio-flac", wav: "audio-x-wav",
            zip: "application-zip", gz: "application-x-gzip", zst: "application-x-zstd", tar: "application-x-tar",
            md: "text-markdown", txt: "text-plain", html: "text-html", json: "application-json",
            js: "application-javascript", ts: "text-x-typescript", py: "text-x-python",
            sh: "application-x-shellscript", xlsx: "x-office-spreadsheet", csv: "text-csv",
            docx: "x-office-document", pptx: "x-office-presentation"
        }
        const name = ext === "" ? "folder" : (m[ext] || "text-x-generic")
        return root.icon(name, "text-x-generic")
    }

    function rebuild() {
        const q = query.trim()
        const r = []
        if (q.length > 0) {
            const c = calc(q)
            const apps = appMatches(q)
            if (c !== null) {
                r.push({ header: "Calculator" })
                r.push({ kind: "calc", title: String(c), subtitle: q + " =  ·  Enter to copy",
                         icon: root.icon("accessories-calculator", "calculator"),
                         run: () => Quickshell.execDetached(["wl-copy", String(c)]) })
            }
            if (apps.length) {
                r.push({ header: c === null ? "Top Hit" : "Applications" })
                r.push(apps[0])
                if (apps.length > 1) { if (c === null) r.push({ header: "Applications" }); r.push(...apps.slice(1)) }
            }
            if (files.length) {
                r.push({ header: "Files" })
                const home = Quickshell.env("HOME")
                for (const p of files.slice(0, maxFiles)) {
                    const dir = p.substring(0, p.lastIndexOf("/")).replace(home, "~")
                    r.push({ kind: "file", title: p.split("/").pop(), subtitle: dir, icon: fileIcon(p),
                             run: () => Quickshell.execDetached(["xdg-open", p]) })
                }
            }
            r.push({ header: "Web" })
            r.push({ kind: "web", title: "Search the web for “" + q + "”", subtitle: "",
                     icon: root.icon("brave-browser", "web-browser"),
                     run: () => Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(q)]) })
        }
        rows = r
        sel = r.findIndex(x => !x.header)
    }

    function move(d) {
        if (rows.length === 0) return
        let i = sel
        for (let n = 0; n < rows.length; n++) {
            i = (i + d + rows.length) % rows.length
            if (!rows[i].header) { sel = i; return }
        }
    }
    function activate(i) {
        const it = rows[i]
        if (!it || it.header) return
        hide()
        it.run()
    }

    // baloo filename search, debounced
    Timer { id: fileTimer; interval: 110; onTriggered: {
        const q = root.query.trim()
        if (q.length < 2) { root.files = []; root.rebuild(); return }
        baloo.running = false
        baloo.command = ["baloosearch6", "-l", "40", q]
        baloo.running = true
    } }
    Process {
        id: baloo
        stdout: StdioCollector {
            onStreamFinished: {
                const q = root.query.trim().toLowerCase()
                const seen = new Set()
                const hits = text.split("\n").filter(l => l.startsWith("/") && !seen.has(l) && seen.add(l))
                // filename matches first, hidden/build folders out
                const clean = hits.filter(p => !/\/(\.|node_modules\/|build\/|target\/|dist\/|__pycache__\/)/.test(p) && !/\.(d|o|rlib|rmeta|pyc)$/.test(p))
                clean.sort((a, b) => {
                    const an = a.split("/").pop().toLowerCase(), bn = b.split("/").pop().toLowerCase()
                    return (bn.startsWith(q) - an.startsWith(q)) || (an.length - bn.length)
                })
                root.files = clean
                root.rebuild()
            }
        }
    }

    onQueryChanged: { rebuild(); fileTimer.restart() }

    // ---- window -------------------------------------------------------------
    PanelWindow {
        id: win
        visible: root.open || fade.running
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "spotlight"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }

        MouseArea { anchors.fill: parent; onClicked: root.hide() }   // click outside closes

        Item {
            id: card
            width: root.panelWidth
            height: field.height + (list.count ? divider.height + list.height + 8 : 0)
            x: (parent.width - width) / 2
            y: Math.round(parent.height * 0.22)
            opacity: root.open ? 1 : 0
            scale: root.open ? 1 : 0.97
            Behavior on opacity { NumberAnimation { id: fade; duration: 140; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            MouseArea { anchors.fill: parent }   // swallow clicks on the panel

            // soft shadow under the glass (kept faint: blur ignores alpha < 0.3)
            RectangularShadow {
                anchors.fill: bg
                radius: bg.radius
                blur: 40
                spread: -6
                offset.y: 14
                color: Qt.rgba(0, 0, 0, 0.28)
            }

            Rectangle {
                id: bg
                anchors.fill: parent
                radius: 22
                color: root.tint
                border.color: root.ring
                border.width: 1
                clip: true

                // light from the top: faint sheen + highlight line
                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    height: Math.min(parent.height, 90)
                    radius: parent.radius
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.07) }
                        GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                    }
                }
                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 18; rightMargin: 18 }
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.22)
                }
            }

            // ---- search field ----
            Item {
                id: field
                width: parent.width
                height: 62

                Item {   // magnifier glyph
                    id: glass
                    width: 22; height: 22
                    anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                    Rectangle { width: 15; height: 15; radius: 7.5; color: "transparent"
                                border.color: root.dim; border.width: 2.2 }
                    Rectangle { width: 8; height: 2.6; radius: 1.3; color: root.dim
                                x: 12; y: 15; rotation: 45; transformOrigin: Item.Left }
                }

                TextInput {
                    id: input
                    anchors { left: glass.right; leftMargin: 14; right: parent.right; rightMargin: 22
                              verticalCenter: parent.verticalCenter }
                    font.family: root.uiFont
                    font.pixelSize: 24
                    font.weight: Font.Light
                    color: root.fg
                    selectionColor: Qt.rgba(10/255, 132/255, 255/255, 0.55)
                    selectByMouse: true
                    clip: true
                    focus: root.open
                    text: root.query
                    onTextEdited: root.query = text
                    Connections { target: root; function onOpenChanged() { if (root.open) { input.text = ""; input.forceActiveFocus() } } }

                    Text {
                        visible: input.text.length === 0
                        text: "Spotlight Search"
                        font: input.font
                        color: root.dim
                    }

                    Keys.onPressed: ev => {
                        if (ev.key === Qt.Key_Escape) { root.hide(); ev.accepted = true }
                        else if (ev.key === Qt.Key_Down || (ev.key === Qt.Key_Tab && !(ev.modifiers & Qt.ShiftModifier))
                                 || (ev.key === Qt.Key_N && ev.modifiers & Qt.ControlModifier)) { root.move(1); ev.accepted = true }
                        else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_Backtab
                                 || (ev.key === Qt.Key_P && ev.modifiers & Qt.ControlModifier)) { root.move(-1); ev.accepted = true }
                        else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { root.activate(root.sel); ev.accepted = true }
                    }
                }
            }

            Rectangle {
                id: divider
                anchors.top: field.bottom
                width: parent.width; height: list.count ? 1 : 0
                color: Qt.rgba(1, 1, 1, 0.09)
            }

            // ---- results ----
            ListView {
                id: list
                anchors { top: divider.bottom; topMargin: 4; left: parent.left; right: parent.right
                          leftMargin: 8; rightMargin: 8 }
                height: Math.min(contentHeight, 440)
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                model: root.rows
                currentIndex: root.sel
                highlightFollowsCurrentItem: false
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool isHeader: !!modelData.header
                    readonly property bool active: index === root.sel
                    width: ListView.view.width
                    height: isHeader ? 28 : 42

                    Text {
                        visible: row.isHeader
                        text: row.modelData.header || ""
                        anchors { left: parent.left; leftMargin: 14; bottom: parent.bottom; bottomMargin: 5 }
                        font.family: root.uiFont; font.pixelSize: 12; font.weight: Font.DemiBold
                        color: root.dim
                    }

                    Rectangle {
                        visible: !row.isHeader
                        anchors.fill: parent
                        radius: 9
                        color: row.active ? root.accent : "transparent"
                    }

                    IconImage {
                        visible: !row.isHeader
                        source: row.modelData.icon || ""
                        implicitSize: 28
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    }

                    Row {
                        visible: !row.isHeader
                        spacing: 8
                        anchors { left: parent.left; leftMargin: 48; right: parent.right; rightMargin: 14
                                  verticalCenter: parent.verticalCenter }
                        Text {
                            id: title
                            text: row.modelData.title || ""
                            font.family: root.uiFont
                            font.pixelSize: row.modelData.kind === "calc" ? 18 : 15
                            font.weight: Font.Medium
                            color: root.fg
                            elide: Text.ElideMiddle
                            width: Math.min(implicitWidth, parent.width * 0.62)
                        }
                        Text {
                            text: row.modelData.subtitle ? "—  " + row.modelData.subtitle : ""
                            font.family: root.uiFont; font.pixelSize: 13
                            color: row.active ? Qt.rgba(1, 1, 1, 0.78) : root.dim
                            elide: Text.ElideLeft
                            width: parent.width - title.width - 8
                            anchors.baseline: title.baseline
                        }
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        enabled: !row.isHeader
                        hoverEnabled: true
                        onClicked: root.activate(row.index)
                        // only a real pointer move selects (not rows sliding under a still cursor)
                        onPositionChanged: mouse => {
                            const g = mapToGlobal(mouse.x, mouse.y)
                            const l = root.lastMouse
                            if (l && (Math.abs(g.x - l.x) > 1 || Math.abs(g.y - l.y) > 1)) root.sel = row.index
                            root.lastMouse = Qt.point(g.x, g.y)
                        }
                    }
                }
            }
        }
    }
}
