// Preview-only network pill with 500ms background interface metrics.
// Reads atomic snapshots from a systemd --user service, not a QML poller.
import QtQuick
import Quickshell
import Quickshell.Io

Rectangle {
    id: root

    property var metrics: ({})
    readonly property bool online: metrics.online === true
    readonly property string upText: metrics.uploadText || (online ? "0 Kb/s" : "offline")
    readonly property string downText: metrics.downloadText || (online ? "0 Kb/s" : "offline")

    // Reserve enough width for a high-throughput value before it occurs.
    // The parent bar is right-anchored: allowing this width to follow text
    // shifts every neighbouring indicator whenever Kb/s becomes Mb/s.
    readonly property int rateColumnWidth: 122
    implicitWidth: 184
    implicitHeight: 42
    radius: 16
    color: "#33BEBEBE"
    border.width: 1
    border.color: "#29FFFFFF"

    HoverHandler { id: networkHover }

    PopupWindow {
        id: networkPopup
        visible: networkHover.hovered
        grabFocus: false
        color: "transparent"
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: 8

        implicitWidth: 418
        implicitHeight: popupContents.implicitHeight + 30

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: "#EF222C38"
            border.width: 1
            border.color: "#59FFFFFF"

            Column {
                id: popupContents
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: 15
                }
                spacing: 10

                Row {
                    spacing: 12
                    Text {
                        text: "NETWORK ACTIVITY"
                        color: "#EAF4FF"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 13
                        font.bold: true
                    }
                    Text {
                        text: "500 ms · 30s history"
                        color: "#AABACB"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                    }
                }

                Rectangle { width: parent.width; height: 1; color: "#3FFFFFFF" }

                Text {
                    text: (root.metrics.interface || "No default interface") +
                        " · " + (root.metrics.link || "monitor unavailable")
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    font.bold: true
                }

                Row {
                    spacing: 22
                    Column {
                        spacing: 6
                        Text {
                            text: "↓ DOWNLOAD"
                            color: "#B3DDFF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            font.bold: true
                        }
                        Text {
                            text: root.downText
                            color: "#EAF4FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
                            font.bold: true
                        }
                    }
                    Column {
                        spacing: 6
                        Text {
                            text: "↑ UPLOAD"
                            color: "#D4E5FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            font.bold: true
                        }
                        Text {
                            text: root.upText
                            color: "#EAF4FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
                            font.bold: true
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: "#2CFFFFFF" }

                Row {
                    spacing: 14

                    Column {
                        width: (popupContents.width - 14) / 2
                        spacing: 5
                        Text {
                            text: "DOWNLOAD"
                            color: "#B3DDFF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 10
                            font.bold: true
                        }
                        Text {
                            text: "30s avg: " + (root.metrics.avgDownText || "…")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }
                        Text {
                            text: "30s peak: " + (root.metrics.peakDownText || "…")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }
                        Text {
                            text: "Received: " + (root.metrics.totalDownText || "—")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }
                    }
                    Column {
                        width: (popupContents.width - 14) / 2
                        spacing: 5
                        Text {
                            text: "UPLOAD"
                            color: "#D4E5FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 10
                            font.bold: true
                        }
                        Text {
                            text: "30s avg: " + (root.metrics.avgUpText || "…")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }
                        Text {
                            text: "30s peak: " + (root.metrics.peakUpText || "…")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }
                        Text {
                            text: "Sent: " + (root.metrics.totalUpText || "—")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: "#2CFFFFFF" }

                Text {
                    width: parent.width
                    color: "#8EA2B8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    text: "Packets RX/TX: " +
                        (root.metrics.rxPackets == null ? "—" : root.metrics.rxPackets) +
                        " / " + (root.metrics.txPackets == null ? "—" : root.metrics.txPackets)
                }
                Text {
                    width: parent.width
                    color: "#8EA2B8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    text: "Errors RX/TX: " +
                        (root.metrics.rxErrors == null ? "—" : root.metrics.rxErrors) +
                        " / " + (root.metrics.txErrors == null ? "—" : root.metrics.txErrors) +
                        " · Drops RX/TX: " +
                        (root.metrics.rxDrops == null ? "—" : root.metrics.rxDrops) +
                        " / " + (root.metrics.txDrops == null ? "—" : root.metrics.txDrops)
                }
                Text {
                    width: parent.width
                    color: "#8EA2B8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    text: "Interface totals since selection; speeds in bits/sec"
                }
            }
        }
    }

    function acceptSnapshot() {
        const raw = networkFile.text();
        if (!raw)
            return;
        try {
            root.metrics = JSON.parse(raw);
        } catch (error) {
            // Preserve last valid snapshot across a transient file event.
        }
    }

    FileView {
        id: networkFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/tensor-network-status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.acceptSnapshot()
        onTextChanged: root.acceptSnapshot()
    }

    Row {
        id: labels
        anchors.centerIn: parent
        spacing: 10

        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: "󰀂"
            color: "#EAF4FF"
            opacity: root.online ? 1.0 : 0.45
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 19
        }

        Column {
            // Stable numerical alignment even across Kb/s, Mb/s, Gb/s,
            // interface disconnects and rapid transfer-rate changes.
            width: root.rateColumnWidth
            spacing: 0
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                text: "↑ " + (root.online ? root.upText : "offline")
                color: "#EAF4FF"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 10
                font.bold: true
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                text: "↓ " + (root.online ? root.downText : "offline")
                color: "#EAF4FF"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 10
                font.bold: true
            }
        }
    }
}
