// Show all physical SSDs in one SSD pill; styled per-drive I/O popup on hover.
// A single lightweight Python process samples sysfs every 2 seconds.
import QtQuick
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

    // A real popup window, not the platform's unstyled yellow Qt ToolTip.
    // Anchor its top-right corner below the SSD pill's bottom-right corner,
    // expanding leftward so it stays within the screen near the right edge.
    PopupWindow {
        id: diskPopup
        visible: diskHover.hovered
        grabFocus: false
        color: "transparent"
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: 8
        width: 396
        height: tooltipContents.implicitHeight + 30

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: "#EF222C38"
            border.width: 1
            border.color: "#59FFFFFF"

            Column {
                id: tooltipContents
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 15
                }
                spacing: 12

                Row {
                    width: parent.width
                    spacing: 10

                    Text {
                        text: "SSD ACTIVITY"
                        color: "#EAF4FF"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 13
                        font.bold: true
                    }

                    Text {
                        text: root.drives.length + (root.drives.length === 1 ? " drive" : " drives")
                        color: "#AABACB"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#3FFFFFFF"
                }

                Repeater {
                    model: root.drives

                    delegate: Column {
                        required property var modelData
                        required property int index

                        width: tooltipContents.width
                        spacing: 5

                        Text {
                            width: parent.width
                            text: "SSD " + (index + 1) + "  •  " + modelData.device
                            color: "#EAF4FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: modelData.model || "Solid-state drive"
                            color: "#AABACB"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        Row {
                            spacing: 24

                            Text {
                                text: "↓ Read  " + (modelData.readMiBps == null
                                    ? "…" : modelData.readMiBps.toFixed(1)) + " MiB/s"
                                color: "#B3DDFF"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                            }

                            Text {
                                text: "↑ Write  " + (modelData.writeMiBps == null
                                    ? "…" : modelData.writeMiBps.toFixed(1)) + " MiB/s"
                                color: "#D4E5FF"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                            }
                        }

                        Text {
                            width: parent.width
                            text: (modelData.mount || "Unmounted")
                                + "  •  " + (modelData.usedPercent == null
                                    ? "Usage unavailable"
                                    : "Used " + modelData.usedPercent + "%"
                                      + " (" + modelData.used + " / " + modelData.size + ")")
                            color: "#AABACB"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                }

                Text {
                    visible: root.drives.length === 0
                    width: parent.width
                    text: "No SSDs detected"
                    color: "#AABACB"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#3FFFFFFF"
                }

                Text {
                    text: "Live I/O · refreshes every 2s"
                    color: "#8EA2B8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                }
            }
        }
    }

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
