import Quickshell
import Quickshell.Wayland
import QtQuick

// Desktop clock (macOS lock-screen style, tuned to the Allocraft wallpaper):
// spaced-caps date above a large light time, cream text, orange accent dash.
// Sits on the wallpaper (bottom layer, behind windows) and is click-through.
ShellRoot {
    id: root

    // ---- Tweakables -------------------------------------------------------
    readonly property int marginLeft: 110     // lines up with "Build Without Limits."
    readonly property int marginBottom: 210   // sits above the ALLOCRAFT footer
    readonly property color cream: "#f2ede4"
    readonly property color muted: Qt.rgba(242/255, 237/255, 228/255, 0.55)
    readonly property color accent: "#e07a35"
    readonly property string uiFont: "Inter"
    // ----------------------------------------------------------------------

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // Quote card, bottom-right (QuoteCard.qml, quotes in quotes.js)
    Variants {
        model: Quickshell.screens
        QuoteCard {
            required property var modelData
            screenModel: modelData
            now: clock.date
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "deskclock"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusiveZone: 0
            color: "transparent"

            anchors.left: true
            anchors.bottom: true
            margins.left: root.marginLeft
            margins.bottom: root.marginBottom
            implicitWidth: col.implicitWidth + 8
            implicitHeight: col.implicitHeight + 8

            mask: Region {}          // click-through

            Column {
                id: col
                spacing: 2

                Text {
                    text: Qt.formatDate(clock.date, "dddd, d MMMM").toUpperCase()
                    color: root.muted
                    font.family: root.uiFont
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    font.letterSpacing: 3
                }
                Row {
                    spacing: 14
                    Text {
                        id: timeText
                        // Qt only uses 12-hour "h" when AP is in the same format string
                        text: Qt.formatTime(clock.date, "h:mm AP").split(" ")[0]
                        color: root.cream
                        font.family: root.uiFont
                        font.pixelSize: 104
                        font.weight: Font.Light
                        font.letterSpacing: -2
                    }
                    Column {
                        anchors.bottom: timeText.baseline
                        anchors.bottomMargin: 0
                        spacing: 8
                        Text {
                            text: Qt.formatTime(clock.date, "AP")
                            color: root.muted
                            font.family: root.uiFont
                            font.pixelSize: 18
                            font.weight: Font.Medium
                            font.letterSpacing: 2
                        }
                        Rectangle { width: 34; height: 3; radius: 1.5; color: root.accent }
                    }
                }
            }
        }
    }
}
