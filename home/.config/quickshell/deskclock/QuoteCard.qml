import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "quotes.js" as Q

// Glass quote card on the desktop (bottom layer, behind windows).
// A new quote each day; click = next quote, right-click = copy it.
PanelWindow {
    id: win
    required property var screenModel
    required property date now
    property color cream: "#f2ede4"
    property color muted: Qt.rgba(242/255, 237/255, 228/255, 0.55)
    property color accent: "#e07a35"
    property string uiFont: "Inter"

    screen: screenModel
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "deskquote"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusiveZone: 0
    color: "transparent"

    anchors.right: true
    anchors.bottom: true
    margins.right: 72
    margins.bottom: 118          // clears the dock
    implicitWidth: 420
    implicitHeight: card.height

    mask: Region { item: card }  // only the card takes clicks

    property int shift: 0
    readonly property int dayIndex: Math.floor((now.getTime() - now.getTimezoneOffset() * 60000) / 86400000)
    readonly property var quote: Q.list[((dayIndex + shift) % Q.list.length + Q.list.length) % Q.list.length]

    Process { id: copier }

    SequentialAnimation {
        id: swap
        NumberAnimation { target: body; property: "opacity"; to: 0; duration: 160; easing.type: Easing.InQuad }
        ScriptAction { script: win.shift += 1 }
        NumberAnimation { target: body; property: "opacity"; to: 1; duration: 240; easing.type: Easing.OutQuad }
    }

    Rectangle {
        id: card
        width: parent.width
        height: body.implicitHeight + 44
        radius: 18
        color: Qt.rgba(30/255, 30/255, 36/255, hover.hovered ? 0.42 : 0.34)
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.35)
        Behavior on color { ColorAnimation { duration: 180 } }

        // white sheen + top highlight (same glass recipe as menus/swaync)
        Rectangle {
            anchors.fill: parent; anchors.margins: 1; radius: parent.radius - 1
            rotation: 0
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.12) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.02) }
            }
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
        }

        Column {
            id: body
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
            spacing: 12

            Text {
                text: "“"
                color: win.accent
                font.family: "Georgia"
                font.pixelSize: 44
                height: 22
                verticalAlignment: Text.AlignTop
                topPadding: -6
            }
            Text {
                width: parent.width
                text: win.quote.t
                wrapMode: Text.WordWrap
                color: win.cream
                font.family: win.uiFont
                font.pixelSize: 17
                font.weight: Font.Light
                lineHeight: 1.25
            }
            Row {
                spacing: 10
                Rectangle { width: 18; height: 2; radius: 1; color: win.accent; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: win.quote.a.toUpperCase()
                    color: win.muted
                    font.family: win.uiFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.letterSpacing: 2.5
                }
            }
        }

        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    copier.command = ["wl-copy", win.quote.t + " — " + win.quote.a];
                    copier.running = true;
                } else if (!swap.running) {
                    swap.start();
                }
            }
        }
    }
}
