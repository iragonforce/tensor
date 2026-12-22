// Preview-only network pill with 500ms background interface metrics.
// Reads atomic snapshots from a systemd --user service, not a QML poller.
import QtQuick
import "Motion.js" as Motion
import "Stillwater.js" as Theme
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
    // Optical padding accounts for the trailing glyph and next icon bearings.
    implicitWidth: labels.implicitWidth + (root.glassEmbedded ? 12 : 14)
    implicitHeight: 42

    function rateParts(text) {
        const parsed = String(text || "").match(/^([0-9]+(?:\.[0-9]+)?)\s+([KMG]b\/s)$/);
        return parsed ? { amount: parsed[1], unit: parsed[2] }
                      : { amount: "—", unit: "" };
    }

    readonly property var uploadParts: rateParts(online ? upText : "")
    readonly property var downloadParts: rateParts(online ? downText : "")
    radius: Theme.indicatorRadius
    color: (networkHover.hovered) ? Theme.control
        : (root.glassEmbedded ? "transparent" : Theme.clear)
    Behavior on color { ColorAnimation { duration: Motion.quick } }
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.indicatorRim

    DetailHover { id: networkHover }

    PopupWindow {
        id: networkPopup
        visible: networkHover.settled
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: glassCard }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: Theme.popupGap

        implicitWidth: 540
        implicitHeight: popupContents.implicitHeight + 42

        GlassPopupSurface {
            id: glassCard
            anchors.fill: parent

            Column {
                id: popupContents
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: Theme.cardInset
                }
                spacing: Theme.gapRow

                Row {
                    spacing: Theme.gapGroup
                    Text {
                        text: "NETWORK ACTIVITY"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.bold: true
                    }
                    Text {
                        text: "500 ms · 30s history"
                        color: Theme.secondary
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.divider }

                Text {
                    text: (root.metrics.interface || "No default interface") +
                        " · " + (root.metrics.link || "monitor unavailable")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.bold: true
                }

                Row {
                    spacing: Theme.gapSplit
                    Column {
                        spacing: Theme.gapCompact
                        Text {
                            text: "↓ DOWNLOAD"
                            color: Theme.accent
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.bold: true
                        }
                        Text {
                            text: root.downText
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 16
                            font.bold: true
                        }
                    }
                    Column {
                        spacing: Theme.gapCompact
                        Text {
                            text: "↑ UPLOAD"
                            color: Theme.highlight
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.bold: true
                        }
                        Text {
                            text: root.upText
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 16
                            font.bold: true
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.subDivider }

                Row {
                    spacing: Theme.gapColumn

                    Column {
                        width: (popupContents.width - 14) / 2
                        spacing: Theme.gapStack
                        Text {
                            text: "DOWNLOAD"
                            color: Theme.accent
                            font.family: Theme.font
                            font.pixelSize: 11
                            font.bold: true
                        }
                        Text {
                            text: "30s avg: " + (root.metrics.avgDownText || "…")
                            color: Theme.secondary
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Text {
                            text: "30s peak: " + (root.metrics.peakDownText || "…")
                            color: Theme.secondary
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Text {
                            text: "Received: " + (root.metrics.totalDownText || "—")
                            color: Theme.secondary
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                    Column {
                        width: (popupContents.width - 14) / 2
                        spacing: Theme.gapStack
                        Text {
                            text: "UPLOAD"
                            color: Theme.highlight
                            font.family: Theme.font
                            font.pixelSize: 11
                            font.bold: true
                        }
                        Text {
                            text: "30s avg: " + (root.metrics.avgUpText || "…")
                            color: Theme.secondary
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Text {
                            text: "30s peak: " + (root.metrics.peakUpText || "…")
                            color: Theme.secondary
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Text {
                            text: "Sent: " + (root.metrics.totalUpText || "—")
                            color: Theme.secondary
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.subDivider }

                Text {
                    width: parent.width
                    color: Theme.metricMuted
                    font.family: Theme.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    text: "Packets RX/TX: " +
                        (root.metrics.rxPackets == null ? "—" : root.metrics.rxPackets) +
                        " / " + (root.metrics.txPackets == null ? "—" : root.metrics.txPackets)
                }
                Text {
                    width: parent.width
                    color: Theme.metricMuted
                    font.family: Theme.font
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
                    color: Theme.metricMuted
                    font.family: Theme.font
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
        spacing: Theme.gapCompact

        Text {
            height: rates.implicitHeight
            width: 16
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            topPadding: 2
            text: root.online ? Icons.globe : Icons.ethernetOff
            color: Theme.text
            opacity: root.online ? 1.0 : 0.45
            font.family: Theme.font
            font.pixelSize: 18
        }

        Column {
            id: rates
            spacing: 1

            Row {
                spacing: Theme.gapMicro
                Text {
                    width: 10
                    text: "↑"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    width: 28
                    text: root.uploadParts.amount
                    horizontalAlignment: Text.AlignRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    width: 27
                    text: root.uploadParts.unit
                    horizontalAlignment: Text.AlignLeft
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            Row {
                spacing: Theme.gapMicro
                Text {
                    width: 10
                    text: "↓"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    width: 28
                    text: root.downloadParts.amount
                    horizontalAlignment: Text.AlignRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    width: 27
                    text: root.downloadParts.unit
                    horizontalAlignment: Text.AlignLeft
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.bold: true
                }
            }
        }
    }
}
