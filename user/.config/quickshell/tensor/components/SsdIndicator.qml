// Show all physical SSDs in one SSD pill, with live read/write speeds on hover.
// A single lightweight Python process samples sysfs every 2 seconds.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io

Rectangle {
    id: root

    property var drives: []
    property string details: "Detecting SSDs…"

    implicitWidth: contents.implicitWidth + 26
    implicitHeight: 42
    radius: 16
    color: "#33BEBEBE"
    border.width: 1
    border.color: "#29FFFFFF"

    HoverHandler { id: diskHover }

    ToolTip.visible: diskHover.hovered
    ToolTip.delay: 600
    ToolTip.text: root.details

    Process {
        id: diskStatus
        command: [
            "python3", "-u",
            Quickshell.env("HOME") + "/.config/quickshell/tensor/scripts/ssd-status.py"
        ]
        running: true

        stdout: SplitParser {
            onRead: function(line) {
                try {
                    const snapshot = JSON.parse(line);
                    root.drives = snapshot.drives || [];
                    root.details = snapshot.tooltip || "SSD status unavailable";
                } catch (error) {
                    console.warn("SSD status: invalid JSON:", error);
                }
            }
        }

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
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached([
                    "ghostty", "--class", "btop-widget", "-e", "btop"
                ])
            }
        }

        Repeater {
            model: root.drives
            delegate: Text {
                required property var modelData
                required property int index

                height: 26
                verticalAlignment: Text.AlignVCenter
                text: (index + 1) + ":" +
                      (modelData.usedPercent == null ? "—" : modelData.usedPercent + "%")
                color: "#EAF4FF"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                font.bold: true
            }
        }

        Text {
            visible: root.drives.length === 0
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: "—"
            color: "#EAF4FF"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: true
        }
    }
}
