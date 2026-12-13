// Preview-only network pill with 500ms background interface metrics.
// Reads atomic snapshots from a systemd --user service, not a QML poller.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "Icons.js" as Icons

Rectangle {
    id: root
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false

    property var metrics: ({})
    readonly property bool online: metrics.online === true
    readonly property string upText: metrics.uploadText || (online ? "0 Kb/s" : "offline")
    readonly property string downText: metrics.downloadText || (online ? "0 Kb/s" : "offline")

    // Auto-size once from fixed column widths, never from changing transfer
    // text. This matches the compact Waybar pill without rate-induced jitter.
    implicitWidth: labels.implicitWidth + (root.glassEmbedded ? 10 : 14)
    implicitHeight: 42

    function rateParts(text) {
        const parsed = String(text || "").match(/^([0-9]+(?:\.[0-9]+)?)\s+([KMG]b\/s)$/);
        return parsed ? { amount: parsed[1], unit: parsed[2] }
                      : { amount: "—", unit: "" };
    }

    readonly property var uploadParts: rateParts(online ? upText : "")
    readonly property var downloadParts: rateParts(online ? downText : "")
    radius: 16
    color: root.glassEmbedded ? "transparent" : "#33BEBEBE"
    border.width: root.glassEmbedded ? 0 : 1
    border.color: "#29FFFFFF"

    HoverHandler { id: networkHover }

    PopupWindow {
        id: networkPopup
        visible: networkHover.hovered
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: glassCard }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: 8

        implicitWidth: 540
        implicitHeight: popupContents.implicitHeight + 42

        GlassPopupSurface {
            id: glassCard
            anchors.fill: parent
            // Upstream glass: actual screen-sampled rim refraction, not only the edge glow.
            opticalName: "networkindicator"
            opticalScreen: networkPopup.screen
            opticalCaptureEnabled: networkPopup.visible
            opticalLive: true
            opticalWindowX: {
                void networkPopup.visible; void networkPopup.width;
                const p = glassCard.mapToGlobal(0, 0);
                return p.x - (networkPopup.screen ? networkPopup.screen.x : 0);
            }
            opticalWindowY: {
                void networkPopup.visible; void networkPopup.height;
                const p = glassCard.mapToGlobal(0, 0);
                return p.y - (networkPopup.screen ? networkPopup.screen.y : 0);
            }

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
                        font.pixelSize: 15
                        font.bold: true
                    }
                    Text {
                        text: "500 ms · 30s history"
                        color: "#AABACB"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                    }
                }

                Rectangle { width: parent.width; height: 1; color: "#3FFFFFFF" }

                Text {
                    text: (root.metrics.interface || "No default interface") +
                        " · " + (root.metrics.link || "monitor unavailable")
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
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
                            font.pixelSize: 12
                            font.bold: true
                        }
                        Text {
                            text: root.downText
                            color: "#EAF4FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 16
                            font.bold: true
                        }
                    }
                    Column {
                        spacing: 6
                        Text {
                            text: "↑ UPLOAD"
                            color: "#D4E5FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                            font.bold: true
                        }
                        Text {
                            text: root.upText
                            color: "#EAF4FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 16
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
                            font.pixelSize: 11
                            font.bold: true
                        }
                        Text {
                            text: "30s avg: " + (root.metrics.avgDownText || "…")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                        Text {
                            text: "30s peak: " + (root.metrics.peakDownText || "…")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                        Text {
                            text: "Received: " + (root.metrics.totalDownText || "—")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                    }
                    Column {
                        width: (popupContents.width - 14) / 2
                        spacing: 5
                        Text {
                            text: "UPLOAD"
                            color: "#D4E5FF"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            font.bold: true
                        }
                        Text {
                            text: "30s avg: " + (root.metrics.avgUpText || "…")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                        Text {
                            text: "30s peak: " + (root.metrics.peakUpText || "…")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                        Text {
                            text: "Sent: " + (root.metrics.totalUpText || "—")
                            color: "#D8E5F2"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: "#2CFFFFFF" }

                Text {
                    width: parent.width
                    color: "#8EA2B8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    text: "Packets RX/TX: " +
                        (root.metrics.rxPackets == null ? "—" : root.metrics.rxPackets) +
                        " / " + (root.metrics.txPackets == null ? "—" : root.metrics.txPackets)
                }
                Text {
                    width: parent.width
                    color: "#8EA2B8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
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
                    font.pixelSize: 11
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
        spacing: 6

        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.online ? Icons.ethernet : Icons.ethernetOff
            color: "#EAF4FF"
            opacity: root.online ? 1.0 : 0.45
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18
        }

        Column {
            spacing: 1

            Row {
                spacing: 2
                Text {
                    width: 10
                    text: "↑"
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    width: 28
                    text: root.uploadParts.amount
                    horizontalAlignment: Text.AlignRight
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    width: 27
                    text: root.uploadParts.unit
                    horizontalAlignment: Text.AlignLeft
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            Row {
                spacing: 2
                Text {
                    width: 10
                    text: "↓"
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    width: 28
                    text: root.downloadParts.amount
                    horizontalAlignment: Text.AlignRight
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    width: 27
                    text: root.downloadParts.unit
                    horizontalAlignment: Text.AlignLeft
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                }
            }
        }
    }
}
