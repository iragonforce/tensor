// Separate RTX 5070 telemetry pill, populated by standby-aware user collector.
// If Hyprland's DPMS state cannot be verified, never wake GPU to query it.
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
    readonly property bool pinnedHere: dashboard.pinned === detail
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false
    property var gpu: ({})

    // Optical padding accounts for the trailing glyph and next icon bearings.
    implicitWidth: labelRow.implicitWidth + (root.glassEmbedded ? 14 : 26)
    implicitHeight: 42
    radius: Theme.indicatorRadius
    color: (hover.hovered || root.pinnedHere) ? Theme.control
        : (root.glassEmbedded ? "transparent" : Theme.clear)
    Behavior on color { ColorAnimation { duration: Motion.quick } }
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.indicatorRim

    DetailHover { id: hover }

    Row {
        id: labelRow
        anchors.centerIn: parent
        spacing: Theme.gapLine
        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: Icons.gpu
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 18
            opacity: root.gpu.available ? 1 : 0.5
        }
        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.gpu.temperatureC == null ? "—°" :
                  Math.round(root.gpu.temperatureC) + "°"
            width: 24
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 9
            horizontalAlignment: Text.AlignLeft
            color: Theme.metricColor(root.gpu.temperatureC, "gpuTemp", Theme.text)
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: true
        }
        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.gpu.utilizationPercent == null ? "—%" :
                  Math.round(root.gpu.utilizationPercent) + "%"
            width: 24
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 9
            horizontalAlignment: Text.AlignRight
            color: Theme.metricColor(root.gpu.utilizationPercent, "load", Theme.metricValue)
            font.family: Theme.font
            font.pixelSize: 11
        }
    }

    PopupWindow {
        id: detail
        visible: root.pinnedHere || (!root.dashboard.pinned && hover.settled)
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: glassCard }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: Theme.popupGap
        implicitWidth: 548
        implicitHeight: info.implicitHeight + 42

        GlassPopupSurface {
            id: glassCard
            anchors.fill: parent
            Column {
                id: info
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.cardInset }
                spacing: Theme.gapRow
                Text {
                    text: "NVIDIA RTX 5070"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.bold: true
                }
                Rectangle { width: parent.width; height: 1; color: Theme.fineLine }
                Text {
                    text: "Die temperature    " + (root.gpu.temperatureC == null
                        ? "—" : root.gpu.temperatureC + "°C")
                    color: Theme.metricColor(root.gpu.temperatureC, "gpuTemp", Theme.text)
                    font.family: Theme.font
                    font.pixelSize: 12
                }
                Text {
                    text: "GPU utilization    " + (root.gpu.utilizationPercent == null
                        ? "—" : root.gpu.utilizationPercent + "%")
                    color: Theme.metricColor(root.gpu.utilizationPercent, "load", Theme.text)
                    font.family: Theme.font
                    font.pixelSize: 12
                }
                Text {
                    text: "VRAM                " + (
                        root.gpu.usedMiB == null || root.gpu.totalMiB == null
                        ? "—" : Math.round(root.gpu.usedMiB) + " / " +
                          Math.round(root.gpu.totalMiB) + " MiB")
                    color: Theme.metricHeading
                    font.family: Theme.font
                    font.pixelSize: 12
                }
                Rectangle { width: parent.width; height: 1; color: Theme.fineLine }
                Row {
                    spacing: Theme.gapColumn
                    Repeater {
                        model: ["sm", "vram"]
                        delegate: Column {
                            id: rank
                            required property string modelData
                            readonly property var rows: (root.gpu.leaders || {})[modelData] || []
                            width: (info.width - Theme.gapColumn) / 2
                            spacing: Theme.gapCompact
                            Text {
                                text: rank.modelData === "sm" ? "GPU · SM USE" : "VRAM"
                                color: Theme.accent
                                font.family: Theme.font
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                visible: !rank.rows.length
                                text: "No process samples"
                                color: Theme.metricMuted
                                font.family: Theme.font
                                font.pixelSize: 11
                            }
                            Repeater {
                                model: rank.rows
                                delegate: Row {
                                    required property var modelData
                                    width: rank.width
                                    Text {
                                        width: rank.width - 80
                                        text: parent.modelData.name + " · " + parent.modelData.pid
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.family: Theme.font
                                        font.pixelSize: 11
                                        color: Theme.text
                                    }
                                    Text {
                                        width: 80
                                        horizontalAlignment: Text.AlignRight
                                        text: rank.modelData === "sm" ? parent.modelData.sm + "%" : parent.modelData.vram + " MiB"
                                        font.family: Theme.font
                                        font.pixelSize: 11
                                        color: Theme.highlight
                                    }
                                }
                            }
                        }
                    }
                }
                Text {
                    visible: !root.gpu.available
                    text: root.gpu.reason || "NVIDIA telemetry unavailable"
                    color: Theme.metricMuted
                    font.family: Theme.font
                    font.pixelSize: 11
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        onClicked: root.dashboard.toggle(detail)
    }

    FileView {
        id: statusFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/tensor-system-status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.acceptSnapshot()
        onTextChanged: root.acceptSnapshot()
    }

    function acceptSnapshot() {
        try {
            const payload = JSON.parse(statusFile.text());
            root.gpu = payload.gpu || ({});
        } catch (error) {
            // Retain last valid information.
        }
    }
}
