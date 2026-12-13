// Recreates Waybar's date and time formatting and SwayNC time-click action.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "glass"

Rectangle {
    id: root
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false
    property var glassScreen: null
    property real glassWindowX: 0
    property real glassWindowY: 69

    implicitWidth: labels.implicitWidth + (root.glassEmbedded ? 18 : 28)
    implicitHeight: 42
    radius: 16
    color: root.glassEmbedded ? "transparent" : "#130D151E"
    border.width: root.glassEmbedded ? 0 : 1
    border.color: "#62FFFFFF"    // rgba(255,255,255,0.16)

    SystemClock {
        id: systemClock
        precision: SystemClock.Minutes
    }

    Process {
        id: toggleNotifications
        command: ["swaync-client", "-t", "-sw"]
    }

    Refraction {
        surfaceName: "clock"
        enableSurface: !root.glassEmbedded
        target: root
        screen: root.glassScreen
        windowX: root.glassWindowX
        windowY: root.glassWindowY
        radius: root.radius
        captureEnabled: glassEdge.hovered
    }

    GlassSheen { radius: root.radius; visible: !root.glassEmbedded }

    ChromeEdge {
        visible: !root.glassEmbedded
        id: glassEdge
        radius: root.radius
        restIntensity: 0.82
        hoverIntensity: 1.0
    }

    Row {
        id: labels
        anchors.centerIn: parent
        spacing: 12

        Text {
            id: dateLabel
            text: Qt.formatDateTime(systemClock.date, "ddd MMM dd")
            color: "#EAF4FF"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: true

            ToolTip.visible: dateHover.containsMouse
            ToolTip.delay: 600
            ToolTip.text: Qt.formatDateTime(systemClock.date, "dddd, MMMM d, yyyy")

            MouseArea {
                id: dateHover
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
            }
        }

        Text {
            id: timeLabel
            text: Qt.formatDateTime(systemClock.date, "hh:mm AP")
            color: "#EAF4FF"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: true

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!toggleNotifications.running)
                        toggleNotifications.running = true;
                }
            }
        }
    }
}
