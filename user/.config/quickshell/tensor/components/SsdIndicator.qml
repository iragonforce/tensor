// SSD usage: reuses the existing Waybar JSON source without changing it.
// Streams one sample every 15 seconds and preserves the icon's btop shortcut.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io

Rectangle {
    id: root

    property string usage: "—"
    property string details: "Reading SSD usage…"

    implicitWidth: contents.implicitWidth + 26
    implicitHeight: 42
    radius: 16
    color: "#33BEBEBE"
    border.width: 1
    border.color: "#29FFFFFF"

    ToolTip.visible: iconHover.containsMouse || valueHover.containsMouse
    ToolTip.delay: 600
    ToolTip.text: details

    Process {
        id: diskStatus
        command: [
            "bash",
            Quickshell.env("HOME") + "/.config/hypr/scripts/waybar/ssd-io.sh"
        ]
        running: true

        stdout: SplitParser {
            onRead: function(line) {
                try {
                    const sample = JSON.parse(line);
                    if (typeof sample.text === "string")
                        root.usage = sample.text;
                    if (typeof sample.tooltip === "string")
                        root.details = sample.tooltip;
                } catch (error) {
                    console.warn("SSD status: invalid JSON:", error);
                }
            }
        }

        // Match Waybar's restart-interval: 5 if its streaming script exits.
        onExited: restartTimer.start()
    }

    Timer {
        id: restartTimer
        interval: 5000
        repeat: false
        onTriggered: if (!diskStatus.running) diskStatus.running = true
    }

    Row {
        id: contents
        anchors.centerIn: parent
        spacing: 10

        Text {
            id: iconLabel
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: "󱂵"
            color: "#EAF4FF"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 19

            MouseArea {
                id: iconHover
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached([
                    "ghostty", "--class", "btop-widget", "-e", "btop"
                ])
            }
        }

        Text {
            id: valueLabel
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.usage
            color: "#EAF4FF"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: true

            MouseArea {
                id: valueHover
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
            }
        }
    }
}
