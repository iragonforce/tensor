// Two physical SSDs with background 500ms I/O and ranked observed app scopes.
// Popup uses implicit sizing as required by Quickshell 0.3.2.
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

    property var drives: []
    property string attribution: "Background SSD monitor not started"
    property bool traceMode: false

    implicitWidth: contents.implicitWidth + (root.glassEmbedded ? 14 : 26)
    implicitHeight: 42
    radius: 16
    color: root.glassEmbedded ? "transparent" : "#33BEBEBE"
    border.width: root.glassEmbedded ? 0 : 1
    border.color: "#29FFFFFF"

    HoverHandler { id: diskHover }

    PopupWindow {
        id: diskPopup
        visible: diskHover.hovered
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: glassCard }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: 8

        implicitWidth: 680
        implicitHeight: tooltipContents.implicitHeight + 42

        GlassPopupSurface {
            id: glassCard
            anchors.fill: parent
            // Upstream glass: actual screen-sampled rim refraction, not only the edge glow.
            opticalName: "ssdindicator"
            opticalScreen: diskPopup.screen
            opticalCaptureEnabled: diskPopup.visible
            opticalLive: true
            opticalWindowX: {
                void diskPopup.visible; void diskPopup.width;
                const p = glassCard.mapToGlobal(0, 0);
                return p.x - (diskPopup.screen ? diskPopup.screen.x : 0);
            }
            opticalWindowY: {
                void diskPopup.visible; void diskPopup.height;
                const p = glassCard.mapToGlobal(0, 0);
                return p.y - (diskPopup.screen ? diskPopup.screen.y : 0);
            }

            Column {
                id: tooltipContents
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
                        text: "SSD ACTIVITY"
                        color: "#EAF4FF"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                        font.bold: true
                    }
                    Text {
                        text: root.drives.length + (root.drives.length === 1 ? " drive" : " drives")
                            + "  ·  500 ms"
                        color: "#AABACB"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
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
                        id: driveCard
                        required property var modelData
                        required property int index

                        width: tooltipContents.width
                        spacing: 6

                        Row {
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "SSD " + (driveCard.index + 1) + " · " + driveCard.modelData.device
                                color: "#EAF4FF"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                            }
                            Text {
                                width: Math.max(0, parent.width - x)
                                text: driveCard.modelData.model || "Solid-state drive"
                                elide: Text.ElideRight
                                color: "#AABACB"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 12
                            }
                        }

                        Row {
                            spacing: 24
                            Text {
                                text: "↓ Read  " + (driveCard.modelData.readMiBps == null
                                    ? "…" : driveCard.modelData.readMiBps.toFixed(2)) + " MiB/s"
                                color: "#B3DDFF"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 12
                            }
                            Text {
                                text: "↑ Write  " + (driveCard.modelData.writeMiBps == null
                                    ? "…" : driveCard.modelData.writeMiBps.toFixed(2)) + " MiB/s"
                                color: "#D4E5FF"
                                font.family: "JetBrainsMono Nerd Font"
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
                            color: "#AABACB"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }

                        Row {
                            id: processColumns
                            width: parent.width
                            spacing: 14

                            Column {
                                id: readColumn
                                width: (processColumns.width - processColumns.spacing) / 2
                                spacing: 4

                                Text {
                                    text: root.traceMode ? "TOP 5 VFS READERS" : "TOP 5 SESSION READERS"
                                    color: "#B3DDFF"
                                    font.family: "JetBrainsMono Nerd Font"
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
                                            width: readEntry.width - 74
                                            text: readEntry.entry ? readEntry.entry.name : "—"
                                            color: readEntry.entry ? "#EAF4FF" : "#6E8194"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: 74
                                            text: readEntry.entry
                                                ? readEntry.entry.rateMiBps.toFixed(2) + " MiB/s"
                                                : ""
                                            horizontalAlignment: Text.AlignRight
                                            color: "#B3DDFF"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }

                            Column {
                                id: writeColumn
                                width: readColumn.width
                                spacing: 4

                                Text {
                                    text: root.traceMode ? "TOP 5 VFS WRITERS" : "TOP 5 SESSION WRITERS"
                                    color: "#D4E5FF"
                                    font.family: "JetBrainsMono Nerd Font"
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
                                            width: writeEntry.width - 74
                                            text: writeEntry.entry ? writeEntry.entry.name : "—"
                                            color: writeEntry.entry ? "#EAF4FF" : "#6E8194"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: 74
                                            text: writeEntry.entry
                                                ? writeEntry.entry.rateMiBps.toFixed(2) + " MiB/s"
                                                : ""
                                            horizontalAlignment: Text.AlignRight
                                            color: "#D4E5FF"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: "#2CFFFFFF"
                        }
                    }
                }

                Text {
                    visible: root.drives.length === 0
                    text: "No physical SSDs detected"
                    color: "#AABACB"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                }

                Text {
                    width: parent.width
                    text: root.attribution
                    color: "#8EA2B8"
                    font.family: "JetBrainsMono Nerd Font"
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
        spacing: 10

        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: Icons.disk
            color: "#EAF4FF"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18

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
