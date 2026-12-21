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
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false
    property var gpu: ({})
    property bool pinDetails: false

    implicitWidth: labelRow.implicitWidth + (root.glassEmbedded ? 14 : 26)
    implicitHeight: 42
    radius: Theme.indicatorRadius
    color: (hover.hovered || root.pinDetails) ? Theme.control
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
            id: temperatureLabel
            width: Math.ceil(temperatureSlot.advanceWidth)
            horizontalAlignment: Text.AlignLeft
            TextMetrics { id: temperatureSlot; font: temperatureLabel.font; text: "100°" }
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
            id: percentLabel
            width: Math.ceil(percentSlot.advanceWidth)
            horizontalAlignment: Text.AlignLeft
            TextMetrics { id: percentSlot; font: percentLabel.font; text: "100%" }
            color: Theme.metricColor(root.gpu.utilizationPercent, "load", Theme.metricValue)
            font.family: Theme.font
            font.pixelSize: 11
        }
    }

    PopupWindow {
        id: detail
        visible: hover.settled || root.pinDetails
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: glassCard }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: Theme.popupGap
        implicitWidth: 430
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
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.gpu.available ? "Sampled every 5s while displays are awake"
                        : (root.gpu.reason || "NVIDIA telemetry unavailable")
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
        onClicked: root.pinDetails = !root.pinDetails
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
