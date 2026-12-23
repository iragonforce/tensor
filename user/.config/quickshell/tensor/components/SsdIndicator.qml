// Two physical SSDs with background 500ms I/O and ranked observed app scopes.
// Popup uses implicit sizing as required by Quickshell 0.3.2.
import QtQuick
import "Motion.js" as Motion
import "Stillwater.js" as Theme
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "Icons.js" as Icons

Rectangle {
    id: root
    required property var dashboard
    readonly property bool pinnedHere: dashboard.pinned === diskPopup
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false

    property var drives: []
    property string attribution: "Background SSD monitor not started"
    property bool traceMode: false
    property var userIO: []
    property real ioAge: 0

    implicitWidth: contents.implicitWidth + (root.glassEmbedded ? 14 : 26)
    implicitHeight: 42
    radius: Theme.indicatorRadius
    color: (diskHover.hovered || root.pinnedHere) ? Theme.control
        : (root.glassEmbedded ? "transparent" : Theme.clear)
    Behavior on color { ColorAnimation { duration: Motion.quick } }
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.indicatorRim

    DetailHover { id: diskHover }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.dashboard.toggle(diskPopup)
    }

    PopupWindow {
        id: diskPopup
        visible: root.pinnedHere || (!root.dashboard.pinned && diskHover.settled)
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: glassCard }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: Theme.popupGap

        implicitWidth: 680
        implicitHeight: tooltipContents.implicitHeight + 42

        GlassPopupSurface {
            id: glassCard
            anchors.fill: parent

            Column {
                id: tooltipContents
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
                        text: "SSD ACTIVITY"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.bold: true
                    }
                    Text {
                        text: root.drives.length + (root.drives.length === 1 ? " drive" : " drives")
                        color: Theme.secondary
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.divider
                }

                Repeater {
                    model: root.drives

                    delegate: Column {
                        id: driveCard
                        required property var modelData
                        required property int index

                        width: tooltipContents.width
                        spacing: Theme.gapCompact

                        Row {
                            width: parent.width
                            spacing: Theme.gapRow

                            Text {
                                text: "SSD " + (driveCard.index + 1) + " · " + driveCard.modelData.device
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 13
                                font.bold: true
                            }
                            Text {
                                width: Math.max(0, parent.width - x)
                                text: driveCard.modelData.model || "Solid-state drive"
                                elide: Text.ElideRight
                                color: Theme.secondary
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                        }

                        Text {
                            text: "Lifetime writes  " + (driveCard.modelData.writtenBytes == null ? "—"
                                : (driveCard.modelData.writtenBytes / 1e12).toFixed(2) + " TB")
                                + "     Temperature  " + (driveCard.modelData.temperatureC == null
                                ? "—" : driveCard.modelData.temperatureC + "°C")
                            color: Theme.metricValue
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Row {
                            spacing: Theme.gapWide
                            Text {
                                text: "↓ Read  " + (driveCard.modelData.readMiBps == null
                                    ? "…" : driveCard.modelData.readMiBps.toFixed(2)) + " MiB/s"
                                color: Theme.accent
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                            Text {
                                text: "↑ Write  " + (driveCard.modelData.writeMiBps == null
                                    ? "…" : driveCard.modelData.writeMiBps.toFixed(2)) + " MiB/s"
                                color: Theme.highlight
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                        }

                        Text {
                            width: parent.width
                            text: (driveCard.modelData.mount || "Unmounted") + " · "
                                + (driveCard.modelData.usedPercent == null
                                    ? "Usage unavailable"
                                    : "Used " + driveCard.modelData.usedPercent + "%"
                                        + " (" + driveCard.modelData.used + " / "
                                        + driveCard.modelData.size + ")")
                            color: Theme.secondary
                            font.family: Theme.font
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }

                        Row {
                            id: processColumns
                            visible: (driveCard.modelData.topReads || []).length + (driveCard.modelData.topWrites || []).length > 0
                            width: parent.width
                            spacing: Theme.gapColumn

                            Column {
                                id: readColumn
                                width: (processColumns.width - processColumns.spacing) / 2
                                spacing: Theme.gapLine

                                Text {
                                    text: root.traceMode ? "ACTIVE / SESSION VFS READERS" : "TOP 5 SESSION READERS"
                                    color: Theme.accent
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    font.bold: true
                                }

                                Repeater {
                                    model: 5
                                    delegate: Row {
                                        id: readEntry
                                        required property int index
                                        width: readColumn.width
                                        height: 17
                                        readonly property var entry: {
                                            var items = driveCard.modelData.topReads || [];
                                            return index < items.length ? items[index] : null;
                                        }
                                        Text {
                                            width: readEntry.width - 98
                                            textFormat: Text.PlainText
                                            text: readEntry.entry ? readEntry.entry.name : "—"
                                            color: readEntry.entry ? Theme.text : Theme.metricEmpty
                                            font.family: Theme.font
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: 98
                                            text: readEntry.entry
                                                ? readEntry.entry.rateMiBps.toFixed(2) + " MiB/s"
                                                : ""
                                            horizontalAlignment: Text.AlignRight
                                            color: Theme.accent
                                            font.family: Theme.font
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }

                            Column {
                                id: writeColumn
                                width: readColumn.width
                                spacing: Theme.gapLine

                                Text {
                                    text: root.traceMode ? "ACTIVE / SESSION VFS WRITERS" : "TOP 5 SESSION WRITERS"
                                    color: Theme.highlight
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    font.bold: true
                                }

                                Repeater {
                                    model: 5
                                    delegate: Row {
                                        id: writeEntry
                                        required property int index
                                        width: writeColumn.width
                                        height: 17
                                        readonly property var entry: {
                                            var items = driveCard.modelData.topWrites || [];
                                            return index < items.length ? items[index] : null;
                                        }
                                        Text {
                                            width: writeEntry.width - 98
                                            textFormat: Text.PlainText
                                            text: writeEntry.entry ? writeEntry.entry.name : "—"
                                            color: writeEntry.entry ? Theme.text : Theme.metricEmpty
                                            font.family: Theme.font
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: 98
                                            text: writeEntry.entry
                                                ? writeEntry.entry.rateMiBps.toFixed(2) + " MiB/s"
                                                : ""
                                            horizontalAlignment: Text.AlignRight
                                            color: Theme.highlight
                                            font.family: Theme.font
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.subDivider
                        }
                    }
                }

                Text {
                    text: "USER APPS · ALL FILESYSTEMS" + (root.userIO.length
                        ? (root.ioAge > 0 ? " · " + root.ioAge.toFixed(1) + "s ago" : "") : " · idle")
                    font.family: Theme.font
                    font.bold: true
                    font.pixelSize: 12
                    color: Theme.text
                }
                Repeater {
                    model: root.userIO
                    delegate: Row {
                        required property var modelData
                        width: tooltipContents.width
                        Text {
                            width: parent.width - 340
                            text: parent.modelData.name
                            textFormat: Text.PlainText
                            font.family: Theme.font
                            font.pixelSize: 11
                            color: Theme.text
                            elide: Text.ElideRight
                        }
                        Text {
                            width: 170
                            text: "Read  " + parent.modelData.read.toFixed(3) + " MiB/s"
                            font.family: Theme.font
                            font.pixelSize: 11
                            color: Theme.accent
                        }
                        Text {
                            text: "Write  " + parent.modelData.write.toFixed(3) + " MiB/s"
                            font.family: Theme.font
                            font.pixelSize: 11
                            color: Theme.highlight
                        }
                    }
                }
                Text {
                    visible: root.drives.length === 0
                    text: "No physical SSDs detected"
                    color: Theme.secondary
                    font.family: Theme.font
                    font.pixelSize: 13
                }

                Text {
                    width: parent.width
                    text: root.attribution
                    color: Theme.metricMuted
                    font.family: Theme.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }
    }

    // User systemd service owns the 500 ms collector, even when bar is closed.
    // FileView reads atomic snapshots from tmpfs without spawning a process.
    function acceptSnapshot() {
        const data = statusFile.text();
        if (!data)
            return;
        try {
            const snapshot = JSON.parse(data);
            root.drives = snapshot.drives || [];
            root.attribution = snapshot.attribution || "Application I/O unavailable";
            root.traceMode = snapshot.traceMode === true;
            root.userIO = snapshot.userIO || [];
            root.ioAge = snapshot.ioAge || 0;
        } catch (error) {
            // A transient unreadable snapshot should not blank the last
            // valid display. The collector writes JSON atomically.
        }
    }

    FileView {
        id: statusFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/tensor-ssd-status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.acceptSnapshot()
        onTextChanged: root.acceptSnapshot()
    }

    Row {
        id: contents
        anchors.centerIn: parent
        spacing: Theme.gapRow

        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: Icons.disk
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 18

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
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 12
                font.bold: true
            }
        }

        Text {
            visible: root.drives.length === 0
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: "—"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: true
        }
    }
}
