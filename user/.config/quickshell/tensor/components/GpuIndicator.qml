// Separate RTX 5070 telemetry pill, populated by standby-aware user collector.
// If Hyprland's DPMS state cannot be verified, never wake GPU to query it.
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
    property var gpu: ({})
    property bool pinDetails: false

    implicitWidth: labelRow.implicitWidth + (root.glassEmbedded ? 14 : 26)
    implicitHeight: 42
    radius: 16
    color: root.glassEmbedded ? "transparent" : "#33BEBEBE"
    border.width: root.glassEmbedded ? 0 : 1
    border.color: "#29FFFFFF"

    HoverHandler { id: hover }

    Row {
        id: labelRow
        anchors.centerIn: parent
        spacing: 8
        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: Icons.gpu
            color: "#EAF4FF"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18
            opacity: root.gpu.available ? 1 : 0.5
        }
        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.gpu.temperatureC == null ? "—°" :
                  Math.round(root.gpu.temperatureC) + "°"
            color: "#EAF4FF"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            font.bold: true
        }
        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.gpu.utilizationPercent == null ? "—%" :
                  Math.round(root.gpu.utilizationPercent) + "%"
            color: "#A8C8DC"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 11
        }
    }

    PopupWindow {
        id: detail
        visible: hover.hovered || root.pinDetails
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: glassCard }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: 8
        implicitWidth: 430
        implicitHeight: info.implicitHeight + 42

        GlassPopupSurface {
            id: glassCard
            anchors.fill: parent
            // Upstream glass: actual screen-sampled rim refraction, not only the edge glow.
            opticalName: "gpuindicator"
            opticalScreen: detail.screen
            opticalCaptureEnabled: detail.visible
            opticalLive: true
            opticalWindowX: {
                void detail.visible; void detail.width;
                const p = glassCard.mapToGlobal(0, 0);
                return p.x - (detail.screen ? detail.screen.x : 0);
            }
            opticalWindowY: {
                void detail.visible; void detail.height;
                const p = glassCard.mapToGlobal(0, 0);
                return p.y - (detail.screen ? detail.screen.y : 0);
            }
            Column {
                id: info
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 15 }
                spacing: 9
                Text {
                    text: "NVIDIA RTX 5070"
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 15
                    font.bold: true
                }
                Rectangle { width: parent.width; height: 1; color: "#28FFFFFF" }
                Text {
                    text: "Die temperature    " + (root.gpu.temperatureC == null
                        ? "—" : root.gpu.temperatureC + "°C")
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                }
                Text {
                    text: "GPU utilization    " + (root.gpu.utilizationPercent == null
                        ? "—" : root.gpu.utilizationPercent + "%")
                    color: "#EAF4FF"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                }
                Text {
                    text: "VRAM                " + (
                        root.gpu.usedMiB == null || root.gpu.totalMiB == null
                        ? "—" : Math.round(root.gpu.usedMiB) + " / " +
                          Math.round(root.gpu.totalMiB) + " MiB")
                    color: "#B5CBDC"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.gpu.available ? "Sampled every 5s while displays are awake"
                        : (root.gpu.reason || "NVIDIA telemetry unavailable")
                    color: "#8198AD"
                    font.family: "JetBrainsMono Nerd Font"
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
