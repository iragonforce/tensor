// Production date/time capsule with SwayNC time-click action.
import QtQuick
import "Stillwater.js" as Theme
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "glass"

Rectangle {
    id: root
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false

    implicitWidth: labels.implicitWidth + (root.glassEmbedded ? 18 : 28)
    implicitHeight: 42
    radius: Theme.panelRadius
    color: root.glassEmbedded ? "transparent" : Theme.clear
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.rim

    SystemClock {
        id: systemClock
        precision: SystemClock.Minutes
    }

    Process {
        id: toggleNotifications
        command: ["swaync-client", "-t", "-sw"]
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
        spacing: Theme.gapGroup

        Text {
            id: dateLabel
            text: Qt.formatDateTime(systemClock.date, "ddd MMM dd")
            color: Theme.text
            font.family: Theme.font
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
            color: Theme.text
            font.family: Theme.font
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
